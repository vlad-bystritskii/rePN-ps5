cd ~/psy; find game/.local game/profiles game/WorkResource/SAVEDGAMES -maxdepth 5 -newer lift.log -type f 2>/dev/null | head; [ -d clean-user ] || { mkdir clean-user; }; 
[ -d game/.local ] && { rm -rf last-user; mv game/.local last-user; }
rm -rf dump; mkdir -p dump; cd ~/ps5/PsychoSW
export RECOMP_GAME_DIR=$HOME/psy/game RECOMP_SKIP_LAUNCHER=1 RECOMP_DUMP_DIR=$HOME/psy/dump RECOMP_DUMP_AT=420,560,700,900 RECOMP_MAX_FRAMES=905 RECOMP_RES=1280x720 SDL_AUDIODRIVER=dummy ALSOFT_DRIVERS=null LIBGL_ALWAYS_SOFTWARE=1
export RECOMP_SIM_GAMEPAD=1 RECOMP_INPUT_SCRIPT="200-206:a,360-366:a,480-486:a"
unset WAYLAND_DISPLAY; timeout 75 xvfb-run -a -s "-screen 0 1280x720x24" ./build-linux/psychonauts_recomp > ~/psy/run6.log 2>&1; echo "rc=$?"
cd ~/psy/dump && for f in *.bmp; do ffmpeg -loglevel error -y -i "$f" -vf scale=800:-1 "${f%.*}.png"; done; ffmpeg -loglevel error -y -pattern_type glob -i '*.png' -filter_complex "tile=2x2" -frames:v 1 /mnt/d/ps5dev/_setup/psy6.png && echo sheet
