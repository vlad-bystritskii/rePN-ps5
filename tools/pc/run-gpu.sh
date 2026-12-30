#!/bin/bash
# Прогон на видеокарте WSL в отдельной папке, со звуком в файл: run-gpu.sh ИМЯ КАДРЫ ВВОД [КАДР:УРОВЕНЬ,...] [ПАПКА_СОХРАНЕНИЙ]
# Разрешение — RES=3840x2160 (по умолчанию 1280x720), папка модов — MODS=/путь. Итог: ~/psy/runs/ИМЯ/{run.log,sound.wav,frame_*.bmp,save/}. Можно запускать несколько сразу (на каждый около 1 ГБ памяти).
name=$1; frames=$2; r=$HOME/psy/runs/$name; [[ $name =~ ^[A-Za-z0-9_-]+$ ]] || exit 2
rm -rf "$r"; mkdir -p "$r/game"; for f in "$HOME"/psy/game/*; do ln -s "$f" "$r/game/"; done
rm "$r"/game/*.ini; cp "$HOME"/psy/game/*.ini "$r/game/"
[ -z "${5:-}" ] || cp -r "$5" "$r/game/.local"
[ -z "${MODS:-}" ] || ln -sfn "$MODS" "$r/game/mods"
printf '[general]\ndrivers=wave\n[wave]\nfile=%s\n' "$r/sound.wav" > "$r/al.conf"
so=$HOME/psy/crash.so; [ -f "$so" ] || gcc -shared -fPIC -o "$so" "$(dirname -- "${BASH_SOURCE[0]}")/crash.c" || exit 2
cd "$HOME/ps5/PsychoSW" || exit 2; unset WAYLAND_DISPLAY
export RECOMP_GAME_DIR=$r/game RECOMP_SKIP_LAUNCHER=1 RECOMP_DUMP_DIR=$r RECOMP_DUMP_AT=$frames RECOMP_MAX_FRAMES=$(( ${frames##*,} + 5 )) RECOMP_RES=${RES:-1280x720}
export RECOMP_SIM_GAMEPAD=1 RECOMP_INPUT_SCRIPT=$3 RECOMP_TEST_LEVELS=${4:-} SDL_AUDIODRIVER=${AUDIO:-dummy} SDL_DISKAUDIOFILE=$r/sdl.raw ALSOFT_CONF=$r/al.conf
export GALLIUM_DRIVER=d3d12 MESA_D3D12_DEFAULT_ADAPTER_NAME=NVIDIA
timeout "${TIMEOUT:-60}" xvfb-run -a -s "-screen 0 ${RES:-1280x720}x24" env LD_PRELOAD="$so" ./build-linux/psychonauts_recomp > "$r/run.log" 2>&1; echo "$name rc=$?"
[ -d "$r/game/.local" ] && ln -sfn "$r/game/.local" "$r/save"; true
