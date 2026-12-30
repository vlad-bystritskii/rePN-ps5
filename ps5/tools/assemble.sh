#!/usr/bin/env bash
# Сложить готовую папку для консоли: приложение + файлы игры + иконка. assemble.sh [ИГРА] [КУДА]
# Игра - рабочая копия Linux-версии (~/psy/game): в ней уже есть значки PlayStation. Сохранения и журналы с ПК не копируются.
set -euo pipefail
root=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/../.." && pwd); dist=${PS5_PARENT:-$HOME/ps5}/build/psychonauts/dist/PPSA98128
game=${1:-$HOME/psy/game}; to=${2:-/mnt/d/ps5dev/console/PPSA98128}
echo "ec674eed6dac7045b4877dd22f36aa9088e43e58d81268c3a423273f1502d445  $game/Psychonauts" | sha256sum -c --quiet
py=${PSY_VENV:-$HOME/psyvenv}/bin/python
"$py" - "$game/psychonauts.png" "$dist/sce_sys/icon0.png" <<'PY'
import sys
from PIL import Image
i = Image.open(sys.argv[1]).convert('RGBA'); i.thumbnail((512, 512), Image.LANCZOS)
if max(i.size) < 512: i = i.resize([round(x * 512 / max(i.size)) for x in i.size], Image.LANCZOS)
o = Image.new('RGBA', (512, 512), (24, 34, 22, 255)); o.alpha_composite(i, ((512 - i.width) // 2, (512 - i.height) // 2)); o.convert('RGB').save(sys.argv[2])
PY
mkdir -p "$to/game" "$to/data"
rsync -rt --inplace "$dist/" "$to/"
rsync -rt --inplace --exclude '/.local' --exclude '/Documents' --exclude '/steamapps' --exclude '/WorkResource/SAVEDGAMES' --exclude '/*.so*' --exclude '/*.pdf' --exclude '/*.vdf' "$game/" "$to/game/"
rsync -rtnc --out-format='differs: %n' --exclude '/.local' --exclude '/Documents' --exclude '/steamapps' --exclude '/WorkResource/SAVEDGAMES' --exclude '/*.so*' --exclude '/*.pdf' --exclude '/*.vdf' "$game/" "$to/game/" | grep '[^/]$' || true
[[ -f $game/WorkResource/Textures/Icons/UI_Icons/IconPrefsPS.ini ]] || "$py" "$root/tools/make_ps_icons.py" "$to/game"
cmp "$dist/eboot.bin" "$to/eboot.bin"; du -sh "$to"; ls "$to" "$to/game"
