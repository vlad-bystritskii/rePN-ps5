#!/usr/bin/env bash
# Собрать Psychonauts под PS5 в WSL от dev: build.sh. Папка приложения - ~/ps5/build/psychonauts/dist/PPSA98128, без файлов игры.
# SDK - из PS5_VulkanTemplate: в нём есть ps5_localeconv и strcasestr, без которых игра на консоли упадёт или прочтёт дроби нулём.
# До этого нужны: tools/pc/setup-and-build.sh (переведённый код), build-zink.sh, build-deps.sh.
set -euo pipefail
root=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/../.." && pwd); parent=${PS5_PARENT:-$HOME/ps5}; out=$parent/build/psychonauts; src=$out/src
vulkan=$parent/PS5_Vulkan; sdk=$parent/PS5_VulkanTemplate/.deps/native/ps5-payload-sdk; gen=$parent/PsychoSW/src
[[ -f $gen/gen/recomp_00.c ]] || { echo "нет переведённого кода - сначала tools/pc/setup-and-build.sh" >&2; exit 2; }
mkdir -p "$src"
rsync -rlt --delete --exclude .git --exclude src/gen --exclude launcher_font_atlas.h "$root/" "$src/"
rsync -rlt --delete "$gen/gen/" "$src/src/gen/"; cp -p "$gen/runtime/launcher_font_atlas.h" "$src/src/runtime/"
export PS5_CLANG=${PS5_CLANG:-$(command -v clang)}
[[ -f $out/build/build.ninja ]] || cmake -S "$src/ps5" -B "$out/build" -G Ninja -DCMAKE_TOOLCHAIN_FILE="$sdk/toolchain/prospero.cmake" -DCMAKE_BUILD_TYPE=None -DCMAKE_ASM_COMPILER="$sdk/bin/prospero-clang" \
  -DDEPS_DIR="$parent/build/deps" -DMESA_BUILD_DIR="$parent/build/zink/build" -DPS5_VULKAN_DIR="$vulkan" > "$out/configure.log" 2>&1 || { tail -30 "$out/configure.log" >&2; exit 1; }
ninja -k 0 -j "${JOBS:-16}" -C "$out/build" > "$out/build.log" 2>&1 || { grep -E 'error|undefined|link-title|>>> ref' "$out/build.log" | grep -v "^FAILED\|link-title.sh /" | cut -c1-240 | sort | uniq -c | sort -rn | head -60 >&2; exit 1; }
tail -2 "$out/build.log"; ls -la "$out/dist/PPSA98128"
