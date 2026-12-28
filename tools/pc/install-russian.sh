#!/bin/bash
# Поставить русский текст «Буки» рядом с английским: install-russian.sh [АРХИВ] [ПАПКА_ИГРЫ]. Порт включает его сам, если папки есть.
# Архив «Только текст» (Trup, text_only.zip) - из руководства https://steamcommunity.com/sharedfiles/filedetails/?id=1563292349
set -euo pipefail
zip=${1:-/mnt/d/ps5dev/psychonauts-ru/text_only.zip}; wr=${2:-$HOME/psy/game}/WorkResource
echo "af118cc5da1378049b05c0a0a825d3cb59c925388adf6a7b56af3e6ee3a50635  $zip" | sha256sum -c --quiet
[ -d "$wr" ] || { echo "нет игры: $wr" >&2; exit 2; }
python3 -I - "$zip" "$wr" <<'PY'
import os, sys, zipfile
z, wr = zipfile.ZipFile(sys.argv[1]), sys.argv[2]
n = 0
for name in z.namelist():
    folder, base = os.path.split(name)
    to = {'WorkResource/Fonts': 'Fonts_Russian_Buka', 'WorkResource/Localization/English': 'Localization/Russian_Buka'}.get(folder)
    if not to or not base: continue
    os.makedirs(os.path.join(wr, to), exist_ok=True)
    with open(os.path.join(wr, to, base), 'wb') as f: f.write(z.read(name))
    n += 1
print('русский текст: файлов', n)
PY
