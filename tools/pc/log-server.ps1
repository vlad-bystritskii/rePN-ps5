# Receives rePN-ps5 logs from the console over the local network and stores one file per launch.
#   powershell -ExecutionPolicy Bypass -File tools\pc\log-server.ps1 [-Folder D:\ps5dev\logs] [-Port 18194] [-Seconds 0]
# The console sends only if data\log-server.txt next to the game holds this PC's address.
# Windows must let the port in, once, from an administrator PowerShell:
#   New-NetFirewallRule -DisplayName "rePN-ps5 logs" -Direction Inbound -Protocol TCP -LocalPort 18194 -RemoteAddress LocalSubnet -Action Allow
param([string]$Folder = 'D:\ps5dev\logs', [int]$Port = 18194, [int]$Seconds = 0, [string]$Listen = "0.0.0.0")
$ErrorActionPreference = 'Stop'
New-Item -ItemType Directory -Force $Folder | Out-Null
$limit = 200MB
$latin = [Text.Encoding]::GetEncoding(28591)
$notable = '\[fatal\]|\[crash\]|int3|FATAL|BUG|BROKEN|exit\(|exit status|\[pad\]|\[log\]|\[file\] (write|rename).*Saved'
$listener = New-Object Net.Sockets.TcpListener ([Net.IPAddress]::Parse($Listen)), $Port
$listener.Start()
$addresses = [Net.Dns]::GetHostAddresses([Net.Dns]::GetHostName()) | Where-Object { $_.AddressFamily -eq 'InterNetwork' }
Write-Host "Waiting on port $Port, logs go to $Folder. Addresses of this PC: $($addresses -join ', ')"
$clients = New-Object Collections.ArrayList
$buffer = New-Object byte[] 65536
$until = if ($Seconds) { (Get-Date).AddSeconds($Seconds) } else { [DateTime]::MaxValue }

function Close-Client($c, $why) {
    if ($c.File) { $c.File.Dispose(); Write-Host "$(Get-Date -Format HH:mm:ss) $($c.Name): $why, $($c.Got) bytes" }
    $c.Tcp.Close(); $clients.Remove($c)
}

try {
    while ((Get-Date) -lt $until) {
        while ($listener.Pending()) {
            $tcp = $listener.AcceptTcpClient()
            [void]$clients.Add(@{ Tcp = $tcp; Head = ''; File = $null; Name = ''; Size = -1; Got = 0; Tail = ''; Seen = Get-Date })
        }
        $busy = $false
        foreach ($c in @($clients)) {
            try {
                $s = $c.Tcp.Client
                if (-not $s.Poll(0, 'SelectRead')) {
                    # an unfinished header, or a console that was switched off
                    if (((Get-Date) - $c.Seen).TotalSeconds -gt $(if ($c.File) { 600 } else { 10 })) { Close-Client $c 'silent' }
                    continue
                }
                $n = $s.Receive($buffer)
                if ($n -eq 0) { Close-Client $c 'closed'; continue }
                $busy = $true; $c.Seen = Get-Date; $from = 0
                if (-not $c.File) {
                    while ($from -lt $n -and $buffer[$from] -ne 10 -and $c.Head.Length -lt 128) { $c.Head += [char]$buffer[$from]; $from++ }
                    if ($from -eq $n) { continue }
                    if ($c.Head -notmatch '^rePN-log 1 ([0-9]{8}-[0-9]{6}\.log) (-?[0-9]{1,10})$') { Close-Client $c 'not a log'; continue }
                    $c.Name = $Matches[1]; $c.Size = [long]$Matches[2]; $from++
                    $c.File = New-Object IO.FileStream (Join-Path $Folder $c.Name), 'Create', 'Write', 'ReadWrite'
                    Write-Host "$(Get-Date -Format HH:mm:ss) $($c.Name): receiving from $($s.RemoteEndPoint)"
                }
                if ($n -gt $from) {
                    $c.File.Write($buffer, $from, $n - $from); $c.File.Flush(); $c.Got += $n - $from
                    $lines = ($c.Tail + $latin.GetString($buffer, $from, $n - $from)) -split "`n"
                    $c.Tail = $lines[-1]
                    if ($c.Size -lt 0) { foreach ($l in $lines[0..($lines.Count - 2)]) { if ($lines.Count -gt 1 -and $l -match $notable) { Write-Host "  $l" } } }
                }
                if ($c.Got -gt $limit) { Close-Client $c 'too large'; continue }
                if ($c.Size -ge 0 -and $c.Got -ge $c.Size) { [void]$s.Send([Text.Encoding]::ASCII.GetBytes('OK')); Close-Client $c 'complete' }
            } catch { Close-Client $c "lost ($($_.Exception.Message))" }
        }
        if (-not $busy) { Start-Sleep -Milliseconds 50 }
    }
} finally {
    foreach ($c in @($clients)) { Close-Client $c 'stopped' }
    $listener.Stop()
}
