#!/bin/bash
# Собрать рекомп в Ubuntu 24.04 (WSL) из папки репозитория: setup-and-build.sh ПАПКА_LINUX_ВЕРСИИ
# Один раз от root: apt-get install clang-18 cmake ninja-build ccache libsdl2-dev libopenal-dev libgl-dev libavformat-dev libavcodec-dev
#   libswscale-dev libswresample-dev libavutil-dev python3-venv fonts-dejavu-core libgl1-mesa-dri xvfb ffmpeg
set -e
[ -d ~/psyvenv ] || python3 -m venv ~/psyvenv
~/psyvenv/bin/pip install -q capstone==4.0.2 pyelftools==0.30 Pillow "setuptools<80"
~/psyvenv/bin/python tools/gen_launcher_font.py
[ -f src/gen/recomp_00.c ] || ~/psyvenv/bin/python tools/recomp/lift.py --elf "$1/Psychonauts" --output src/gen
~/psyvenv/bin/python tools/make_ps_icons.py "$1"
cmake -S . -B build-linux -G Ninja -DCMAKE_BUILD_TYPE=Release -DCMAKE_C_COMPILER=clang
ninja -C build-linux
