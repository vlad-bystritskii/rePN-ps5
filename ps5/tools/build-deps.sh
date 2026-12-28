#!/usr/bin/env bash
# SDL2, OpenAL Soft и FFmpeg (только ролики Bink и озвучка) под PS5, статические. Запускать в WSL от dev. Три сборки идут одновременно.
set -euo pipefail
root=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/../.." && pwd); parent=${PS5_PARENT:-$HOME/ps5}; jobs=${JOBS:-6}
sdk=$parent/PS5_Vulkan/.deps/native/ps5-payload-sdk; deps=$parent/deps; out=$parent/build/deps; init=$root/ps5/tools/cc-init-array.sh
export PS5_CLANG=${PS5_CLANG:-$(command -v clang)}; mkdir -p "$deps" "$out"
fetch() { [[ -d $deps/$1/.git ]] || { git init -q "$deps/$1"; git -C "$deps/$1" fetch -q --depth 1 "$2" "$3"; git -C "$deps/$1" checkout -q FETCH_HEAD; }; }
conf() { local src=$1 bld=$2; shift 2; cmake -S "$src" -B "$bld" -G Ninja -DCMAKE_TOOLCHAIN_FILE="$sdk/toolchain/prospero.cmake" -DCMAKE_BUILD_TYPE=Release \
  -DCMAKE_C_COMPILER_LAUNCHER="sh;$init" -DCMAKE_CXX_COMPILER_LAUNCHER="sh;$init" -DCMAKE_C_FLAGS="-ffunction-sections -fdata-sections" \
  -DCMAKE_CXX_FLAGS="-ffunction-sections -fdata-sections" "$@"; }

sdl2() {
  fetch SDL2-ps5 https://github.com/ps5-payload-dev/SDL.git 8c56053f13ca13a0c050de613706ff69eb615836
  local src=$out/SDL2-src; rm -rf "$src"; mkdir -p "$src"
  git -C "$deps/SDL2-ps5" archive HEAD | tar -x -C "$src"
  (cd "$src" && patch -p1 -s < "$root/ps5/patches/sdl2.patch")
  cp "$root/ps5/sdl2/SDL_ps5video.c" "$src/src/video/ps5/"; rm -f "$src"/src/video/ps5/SDL_ps5{osmesa,keyboard}.[ch] # клавиатуры нет: её модули игре не нужны
  conf "$src" "$out/SDL2" -DSDL_STATIC=ON -DSDL_SHARED=OFF -DSDL_TEST=OFF -DSDL_OPENGL=ON -DSDL_LOADSO=OFF -DSDL_LIBSAMPLERATE=OFF -DSDL_VULKAN=OFF
  ninja -j "$jobs" -C "$out/SDL2" SDL2-static
  mkdir -p "$out/include/SDL2" "$out/lib"; cp "$src"/include/*.h "$out/include/SDL2/"
  cp "$(find "$out/SDL2" -name SDL_config.h -path '*include*' | head -1)" "$out/include/SDL2/SDL_config.h"; cp "$out/SDL2/libSDL2.a" "$out/lib/"
  mkdir -p "$out/sdl2-cmake"; cat > "$out/sdl2-cmake/SDL2Config.cmake" <<CFG
add_library(SDL2::SDL2 STATIC IMPORTED)
set_target_properties(SDL2::SDL2 PROPERTIES IMPORTED_LOCATION "$out/lib/libSDL2.a" INTERFACE_INCLUDE_DIRECTORIES "$out/include/SDL2")
set(SDL2_FOUND TRUE)
CFG
}
openal() {
  fetch openal-soft https://github.com/kcat/openal-soft.git 1.23.1
  conf "$deps/openal-soft" "$out/openal" -DLIBTYPE=STATIC -DALSOFT_DLOPEN=OFF -DALSOFT_UTILS=OFF -DALSOFT_NO_CONFIG_UTIL=ON -DALSOFT_EXAMPLES=OFF -DALSOFT_INSTALL=OFF \
    -DALSOFT_BACKEND_OSS=OFF -DALSOFT_BACKEND_SNDIO=OFF -DALSOFT_BACKEND_WAVE=OFF -DALSOFT_BACKEND_SDL2=ON -DALSOFT_REQUIRE_SDL2=ON -DALSOFT_RTKIT=OFF \
    -DSDL2_DIR="$out/sdl2-cmake"
  ninja -j "$jobs" -C "$out/openal" OpenAL
  mkdir -p "$out/include" "$out/lib"; cp -r "$deps/openal-soft/include/AL" "$out/include/"; find "$out/openal" -maxdepth 1 -name '*.a' -exec cp {} "$out/lib/" \;
}
ffmpeg() {
  fetch FFmpeg https://github.com/FFmpeg/FFmpeg.git n6.1.2
  mkdir -p "$out/ffmpeg"; cd "$out/ffmpeg"
  [[ -f config.h ]] || "$deps/FFmpeg/configure" --prefix="$out" --enable-cross-compile --arch=x86_64 --target-os=freebsd \
    --cc="$sdk/bin/prospero-clang" --cxx="$sdk/bin/prospero-clang++" --ar="$sdk/bin/prospero-ar" --nm="$sdk/bin/prospero-nm" --ranlib="$sdk/bin/prospero-ranlib" \
    --strip="$sdk/bin/prospero-strip" --host-cc=clang --enable-pic --enable-static --disable-shared --disable-programs --disable-doc --disable-autodetect --disable-network \
    --disable-everything --disable-x86asm --disable-inline-asm --disable-debug --disable-avdevice --disable-avfilter --disable-postproc \
    --enable-protocol=file --enable-demuxer=bink,binka,ogg,wav,mp3,avi --enable-parser=vorbis,mpegaudio \
    --enable-decoder=bink,binkaudio_dct,binkaudio_rdft,vorbis,mp3float,pcm_s16le,pcm_u8,adpcm_ima_wav,adpcm_ms
  make -j "$jobs" && make install
}
# OpenAL берёт заголовки SDL2, поэтому ждёт его; FFmpeg ни от кого не зависит.
(set -e; sdl2 > "$out/sdl2.log" 2>&1; openal > "$out/openal.log" 2>&1) & a=$!
(set -e; ffmpeg > "$out/ffmpeg.log" 2>&1) & b=$!
rc=0; wait $a || rc=1; wait $b || rc=1
[[ $rc == 0 ]] || { for l in sdl2 openal ffmpeg; do echo "== $l"; grep -hE 'error|Error|ERROR|FAILED' "$out/$l.log" 2>/dev/null | head -12 || true; tail -4 "$out/$l.log" 2>/dev/null || true; done; exit 1; }
ls -la "$out/lib"/*.a
