#!/usr/bin/env bash
# Собрать OpenGL для PS5: Mesa Zink + RADV одним деревом. Запускать в WSL от dev, после сборки pt-ps5 (она готовит SDK и инструменты Mesa).
# Рецепт и патч - из xash3d-ps5 (vulkan/build_vulkan.sh); из патча убран блок про 120 Гц: он не ложится на новую Mesa, а игре нужно 60.
# SPDX-License-Identifier: GPL-3.0-or-later
# Исходники Mesa - той же ревизии, что RADV в PS5_Vulkan.
set -euo pipefail
root=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/../.." && pwd); parent=${PS5_PARENT:-$HOME/ps5}; jobs=${JOBS:-16}
vulkan=$parent/PS5_Vulkan; work=$vulkan/.deps/work; sdk=$vulkan/.deps/native/ps5-payload-sdk
out=$parent/build/zink; src=$out/src; bld=$out/build; patch=$root/ps5/patches/ps5-mesa-zink.patch
for f in "$work/radv-src/.revision" "$work/radv-clc-bin/mesa_clc" "$work/radv-clc-bin/vtn_bindgen2" "$sdk/.ps5-sdk-revision"; do
  [[ -e $f ]] || { echo "missing $f - run ps5/tools/setup-vulkan.sh first" >&2; exit 2; }
done
rev=$(<"$work/radv-src/.revision"); stamp="$rev $(sha256sum < "$patch" | cut -d' ' -f1)"
mkdir -p "$out"
if [[ ! -f $src/.stamp || $(<"$src/.stamp") != "$stamp" ]]; then
  new=$out/src.new; rm -rf "$new"; mkdir -p "$new" "$src"
  rsync -a "$work/radv-src/" "$new/"
  (cd "$new" && patch -p1 --no-backup-if-mismatch < "$patch")
  rsync -rlp --checksum --delete --exclude /.stamp "$new/" "$src/"; rm -rf "$new"; echo "$stamp" > "$src/.stamp"
fi
export PATH="$work/radv-clc-bin:$PATH:$HOME/.local/bin" PS5_CLANG=${PS5_CLANG:-$(command -v clang)}
if [[ ! -f $bld/build.ninja ]]; then
  printf "[constants]\nsdk = '%s'\n" "$sdk" > "$out/constants.ini"
  meson setup "$bld" "$src" --cross-file "$out/constants.ini" --cross-file "$vulkan/tooling/radv/ps5-cross.ini" \
    -Dvulkan-drivers=amd -Dgallium-drivers=zink -Dplatforms= -Dradv-winsys=ps5 -Dllvm=disabled -Damd-use-llvm=false -Dvideo-codecs= \
    -Dbuildtype=release -Db_ndebug=true -Dglx=disabled -Degl=disabled -Dgbm=disabled -Dopengl=true -Dgles1=disabled -Dgles2=disabled \
    -Dvalgrind=disabled -Dlibunwind=disabled -Dzstd=disabled -Dzlib=enabled --force-fallback-for=zlib -Dexpat=disabled -Dxmlconfig=disabled \
    -Dshader-cache=enabled -Dbuild-tests=false -Dvulkan-layers= -Dtools= -Dmesa-clc=system -Dgallium-va=disabled -Dgallium-rusticl=false \
    -Dradv-build-id="$rev" > "$out/setup.log" 2>&1 || { tail -30 "$out/setup.log" >&2; rm -f "$bld/build.ninja"; exit 1; }
fi
ninja -j "$jobs" -C "$bld" src/amd/vulkan/libvulkan_radeon.a src/gallium/drivers/zink/libzink.a src/gallium/frontends/ps5egl/libps5zinkegl.a \
  src/mesa/libmesa.a src/mesa/libmesa_sse41.a src/gallium/auxiliary/libgallium.a src/gallium/auxiliary/libgalliumvl_stub.a \
  src/mesa/glapi/shared-glapi/libglapi.a src/mesa/glapi/glapi/libglapi_bridge.a src/compiler/glsl/libglsl.a src/compiler/glsl/glcpp/libglcpp.a \
  src/compiler/glsl/libglsl_util.a src/gallium/winsys/zink/drm/libzinkwinsys.a > "$out/build.log" 2>&1 ||
  { grep -E 'error|FAILED' "$out/build.log" | head -30 >&2; exit 1; }
# vk_dispatch_table.c есть и в Zink, и в RADV: из Zink убрать, иначе имена двоятся.
cd "$bld/src/gallium/drivers/zink"; rm -f libzink_ps5.a
mapfile -t members < <("$sdk/bin/llvm-ar" t libzink.a | grep -v 'vk_dispatch_table.c.o')
"$sdk/bin/llvm-ar" qcs libzink_ps5.a "${members[@]}"
echo "done: $bld (Mesa ${rev:0:12})"; ls -la libzink_ps5.a "$bld/src/gallium/frontends/ps5egl/libps5zinkegl.a" "$bld/src/amd/vulkan/libvulkan_radeon.a"
