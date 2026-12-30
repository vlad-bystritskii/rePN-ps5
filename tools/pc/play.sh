#!/bin/bash
# Поиграть на ПК руками: окно WSLg, звук в колонки, видеокарта. play.sh [720p|1080p|1440p|4k] [nomods]
# Моды берутся из ~/psy/mods (textures/, cutscenes/), если папка есть; nomods — сыграть без них.
# Сохранения остаются в ~/psy/play/.local, журналы 30 последних запусков — ~/psy/logs (~/psy/play.log — свежий). DualSense подключается к WSL сам, если по нему сделан usbipd bind;
# без него — клавиатура и мышь.
set -u
case ${1:-1080p} in 720p) res=1280x720 ;; 1080p) res=1920x1080 ;; 1440p) res=2560x1440 ;; 4k|4K|2160p) res=3840x2160 ;; *) echo "720p, 1080p, 1440p или 4k" >&2; exit 2 ;; esac
p=$HOME/psy/play; mkdir -p "$p"
for f in "$HOME"/psy/game/*; do
  n=$p/$(basename -- "$f")
  case $f in *.ini) [ -f "$n" ] || cp "$f" "$n" ;; *) ln -sfn "$f" "$n" ;; esac
done
rm -f "$p/mods"; [ "${2:-}" = nomods ] || [ ! -d "$HOME/psy/mods" ] || ln -s "$HOME/psy/mods" "$p/mods"
so=$HOME/psy/crash.so; [ -f "$so" ] || gcc -shared -fPIC -o "$so" "$(dirname -- "${BASH_SOURCE[0]}")/crash.c" || exit 2
logs=$HOME/psy/logs; mkdir -p "$logs"; log=$logs/$(date +%Y%m%d-%H%M%S).log
ls -1 "$logs"/*.log 2>/dev/null | head -n -30 | while read -r old; do rm -- "$old"; done
[ -L "$HOME/psy/play.log" ] || { [ -f "$HOME/psy/play.log" ] && mv "$HOME/psy/play.log" "$logs/$(date -r "$HOME/psy/play.log" +%Y%m%d-%H%M%S).log"; }
ln -sfn "$log" "$HOME/psy/play.log"
cd "$HOME/ps5/PsychoSW" || exit 2
# WSL засыпает без дела и теряет геймпад: подключить заново до запуска
u="/mnt/c/Program Files/usbipd-win/usbipd.exe"
if ! ls /dev/hidraw* >/dev/null 2>&1 && [ -x "$u" ]; then
  for id in 054c:0df2 054c:0ce6; do
    timeout 10 "$u" attach --wsl --hardware-id $id >/dev/null 2>&1 || continue
    for _ in $(seq 25); do ls /dev/input/js* >/dev/null 2>&1 && break; sleep 0.2; done; break
  done
fi
ls /dev/input/js* >/dev/null 2>&1 && echo "геймпад подключён" || echo "геймпада нет: клавиатура и мышь"
# запас звука побольше: через WSL он иначе может хрипеть
printf '[general]\nperiod_size=1024\nperiods=4\n' > "$HOME/psy/play-al.conf"
export ALSOFT_CONF=$HOME/psy/play-al.conf
export RECOMP_GAME_DIR=$p RECOMP_SKIP_LAUNCHER=1 RECOMP_RES=$res SDL_VIDEODRIVER=x11
[ ! -e /dev/dxg ] || export GALLIUM_DRIVER=d3d12 MESA_D3D12_DEFAULT_ADAPTER_NAME=NVIDIA # только WSL; в обычном Linux драйвер выберется сам
LD_PRELOAD=$so ./build-linux/psychonauts_recomp > "$log" 2>&1; rc=$?
echo "rc=$rc, журнал $log"; exit $rc
