#!/usr/bin/env bash
# Build rePN-ps5 from your own copy of Psychonauts, start to finish.
#
#   ./build-ps5.sh GAME_DIR [OUTPUT_DIR]      OUTPUT_DIR defaults to ./PPSA98128
#
# GAME_DIR is the Linux version of the game from Steam; it is only read, never changed.
# Everything else is downloaded at pinned revisions into ~/ps5 (set PS5_PARENT to move it, about 4 GB).
# Run it again after an error: finished steps are skipped. JOBS=N limits parallel jobs.
# Needs x86-64 Ubuntu 24.04 (WSL2 is fine). Do not run it as root.
set -euo pipefail
export LC_ALL=C.UTF-8
root=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
die() { echo "error: $*" >&2; exit 2; }
step() { printf '\n==> %s\n' "$*"; }
[[ $# == 1 || $# == 2 ]] || { sed -n '2,10s/^# \{0,1\}//p' "$0"; exit 2; }
game=$(realpath -- "$1"); out=$(realpath -m -- "${2:-$PWD/PPSA98128}")
export PS5_PARENT; PS5_PARENT=$(realpath -m -- "${PS5_PARENT:-$HOME/ps5}")
if [[ -z ${JOBS:-} ]]; then # about 1.5 GB of memory per compiler
  JOBS=$(nproc); mem=$(awk '/MemAvailable/ { print int($2 / 1572864) }' /proc/meminfo); (( mem >= 1 )) || mem=1; (( JOBS <= mem )) || JOBS=$mem
fi
export JOBS PSY_VENV=$PS5_PARENT/venv

step "Checking the game and this computer"
[[ $(id -u) != 0 ]] || die "do not run this as root"
[[ $(uname -m) == x86_64 ]] || die "an x86-64 computer is needed"
[[ $root != *" "* && $PS5_PARENT != *" "* ]] || die "paths with spaces do not work here: move the project or set PS5_PARENT"
case $PS5_PARENT in /mnt/[a-z]/*) die "PS5_PARENT must be on the Linux disk, not on a Windows drive" ;; esac
[[ $out != "$game" && $out != "$game"/* ]] || die "OUTPUT_DIR must be outside GAME_DIR"
[[ -f $game/Psychonauts && -d $game/WorkResource ]] || die "$game is not the Linux version of Psychonauts (no Psychonauts file or WorkResource folder). See \"Get the game\" in README.md"
echo "ec674eed6dac7045b4877dd22f36aa9088e43e58d81268c3a423273f1502d445  $game/Psychonauts" | sha256sum -c --status ||
  die "$game/Psychonauts is a different version of the game; only the current Steam build for Linux works"
packages=(git rsync wget unzip patch build-essential clang-18 lld-18 llvm-18-dev libclang-18-dev libclang-cpp18-dev libclang-rt-18-dev libclc-18-dev
  libllvmspirvlib-18-dev spirv-tools glslang-tools cmake ninja-build ccache pkg-config bison flex zlib1g-dev libelf-dev python3-venv fonts-dejavu-core)
missing=(); for p in "${packages[@]}"; do [[ $(dpkg-query -W -f '${db:Status-Status}' "$p" 2>/dev/null) == installed ]] || missing+=("$p"); done
[[ ${#missing[@]} == 0 ]] || die "packages are missing. Install them and run this again:

  sudo apt-get install ${missing[*]}"
export PATH=$PSY_VENV/bin:/usr/lib/llvm-18/bin:$PATH PS5_CLANG=/usr/lib/llvm-18/bin/clang
mkdir -p "$PS5_PARENT"
if [[ ! -f $PSY_VENV/.ready ]]; then
  python3 -m venv "$PSY_VENV"
  "$PSY_VENV/bin/pip" install -q capstone==4.0.2 pyelftools==0.30 Pillow==13.0.0 "setuptools<80" meson==1.13.1 mako==1.3.2 PyYAML==6.0.1 packaging==24.0
  touch "$PSY_VENV/.ready"
fi
echo "ok, $JOBS jobs, working folder $PS5_PARENT"

step "Translating the game to C"
TRANSLATE_ONLY=1 bash "$root/tools/pc/setup-and-build.sh" "$game"

step "PS5 SDK and Vulkan driver"
bash "$root/ps5/tools/setup-vulkan.sh"

step "OpenGL (Mesa Zink)"
[[ -f $PS5_PARENT/build/zink/.done && $(<"$PS5_PARENT/build/zink/.done") == "$(sha256sum "$root"/ps5/tools/build-zink.sh "$root"/ps5/patches/ps5-mesa-zink.patch "$PS5_PARENT/PS5_Vulkan/.deps/work/radv-src/.revision" | cut -c1-64)" ]] && echo "already built" || {
  bash "$root/ps5/tools/build-zink.sh"
  sha256sum "$root"/ps5/tools/build-zink.sh "$root"/ps5/patches/ps5-mesa-zink.patch "$PS5_PARENT/PS5_Vulkan/.deps/work/radv-src/.revision" | cut -c1-64 > "$PS5_PARENT/build/zink/.done"; }

step "SDL2, OpenAL Soft, FFmpeg"
stamp=$(sha256sum "$root"/ps5/tools/{build-deps,cc-init-array}.sh "$root"/ps5/patches/sdl2.patch "$root"/ps5/sdl2/* | cut -c1-64)
if [[ -f $PS5_PARENT/build/deps/.done && $(<"$PS5_PARENT/build/deps/.done") == "$stamp" ]]; then echo "already built"
else JOBS=$(( JOBS / 2 > 0 ? JOBS / 2 : 1 )) bash "$root/ps5/tools/build-deps.sh"; echo "$stamp" > "$PS5_PARENT/build/deps/.done"; fi

step "The PS5 app"
bash "$root/ps5/tools/build.sh"

step "Putting the app and the game together"
bash "$root/ps5/tools/assemble.sh" "$game" "$out"

cat <<DONE

Done: $out
Copy the whole folder to /data/homebrew/ on the console. Do not share it: it contains the game.
DONE
