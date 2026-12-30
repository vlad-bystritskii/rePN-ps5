#!/bin/bash
# Собрать рекомп в WSL Ubuntu 24.04. Запускать от dev; репозиторий может лежать на D:, сборка идёт в ~/ps5/PsychoSW.
#   setup-and-build.sh [ПАПКА_LINUX_ВЕРСИИ]     (по умолчанию ~/psy/game)
# Пакеты, один раз от root: apt-get install build-essential clang-18 lld-18 cmake ninja-build ccache rsync libsdl2-dev libopenal-dev libgl-dev libavformat-dev
#   libavcodec-dev libswscale-dev libswresample-dev libavutil-dev python3-venv pkg-config fonts-dejavu-core libgl1-mesa-dri xvfb xauth ffmpeg
set -euo pipefail
export PATH=/usr/lib/llvm-18/bin:$PATH
repo=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/../.." && pwd); work=${PS5_PARENT:-$HOME/ps5}/PsychoSW; game=${1:-$HOME/psy/game}
[ -f "$game/Psychonauts" ] || { echo "no game here: $game/Psychonauts" >&2; exit 2; }
echo "ec674eed6dac7045b4877dd22f36aa9088e43e58d81268c3a423273f1502d445  $game/Psychonauts" | sha256sum -c --quiet
mkdir -p "$work"
[ "$repo" = "$work" ] || rsync -rlt --exclude .git --exclude src/gen --exclude launcher_font_atlas.h --exclude 'build-*' "$repo/" "$work/"
cd "$work"; venv=${PSY_VENV:-$HOME/psyvenv}; py=$venv/bin/python
[ -x "$py" ] || { python3 -m venv "$venv"; "$venv/bin/pip" install -q capstone==4.0.2 pyelftools==0.30 Pillow "setuptools<80"; }
[ -f src/runtime/launcher_font_atlas.h ] || "$py" tools/gen_launcher_font.py
[ -f src/gen/recomp_00.c ] || "$py" tools/recomp/lift.py --elf "$game/Psychonauts" --output src/gen
[ -z "${TRANSLATE_ONLY:-}" ] || { echo "translated: $(ls src/gen/recomp_*.c | wc -l) files"; exit 0; } # сборке под PS5 (build-ps5.sh) остальное не нужно
"$py" tools/make_ps_icons.py "$game"
cmake -S . -B build-linux -G Ninja -DCMAKE_BUILD_TYPE=Release -DCMAKE_C_COMPILER=clang > /dev/null
ninja -C build-linux | tail -1
echo "done: $work/build-linux/psychonauts_recomp"
