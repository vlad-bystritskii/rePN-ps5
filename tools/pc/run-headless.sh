#!/bin/bash
# Запустить собранный рекомп без экрана и снять кадры: run-headless.sh [КАДРЫ] [ВВОД]
# По умолчанию доходит до экрана создания профиля, где виден значок креста.
frames=${1:-560,640}; input=${2:-"200-206:a,360-366:a,480-486:a"}; last=$(( ${frames##*,} + 5 ))
out=$HOME/psy/dump; shots=/mnt/d/ps5dev/shots; [ -d /mnt/d/ps5dev ] && mkdir -p "$shots" || shots=$out
rm -rf "$out"; mkdir -p "$out"; cd "$HOME/ps5/PsychoSW" || exit 2
unset WAYLAND_DISPLAY
export RECOMP_GAME_DIR=$HOME/psy/game RECOMP_SKIP_LAUNCHER=1 RECOMP_DUMP_DIR=$out RECOMP_DUMP_AT=$frames RECOMP_MAX_FRAMES=$last RECOMP_RES=1280x720
export RECOMP_SIM_GAMEPAD=1 RECOMP_INPUT_SCRIPT=$input SDL_AUDIODRIVER=dummy ALSOFT_DRIVERS=null LIBGL_ALWAYS_SOFTWARE=1
timeout "${TIMEOUT:-90}" xvfb-run -a -s "-screen 0 1280x720x24" ./build-linux/psychonauts_recomp > "$HOME/psy/run.log" 2>&1; echo "rc=$?"
for f in "$out"/*.bmp; do [ -f "$f" ] && ffmpeg -loglevel error -y -i "$f" "$shots/$(basename "${f%.bmp}").png"; done
ls "$shots"
