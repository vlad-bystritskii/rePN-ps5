#!/usr/bin/env bash
# Слинковать игру и собрать папку приложения: link-title.sh BUILD_DIR PS5_VULKAN_DIR SDK MESA_BUILD_DIR OBJECT...
# По link-title.sh из PS5_VulkanTemplate (Copyright (C) 2026 Mihawk, MIT) и link_xash_zink.py из xash3d-ps5.
# SPDX-License-Identifier: GPL-3.0-or-later
set -euo pipefail
work=$1 vulkan=$2 sdk=$3 mesa=$4; shift 4
objects=(); for a in "$@"; do case $a in -Xlinker | --start-group | --end-group | */libz.a) ;; *) objects+=("$a") ;; esac; done
ps5=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd); param=$ps5/sce_sys/param.json
archive=$mesa/src/amd/vulkan/libvulkan_radeon.a; tool=$vulkan/build/host/ps5-native-tool; native=$vulkan/tooling/native
export PS5_CLANG=${PS5_CLANG:-$(command -v clang)}
gl=(); for f in gallium/frontends/ps5egl/libps5zinkegl.a mesa/libmesa.a gallium/drivers/zink/libzink_ps5.a gallium/winsys/zink/drm/libzinkwinsys.a \
  gallium/auxiliary/libgallium.a mesa/glapi/glapi/libglapi_bridge.a mesa/glapi/shared-glapi/libglapi.a compiler/glsl/libglsl.a compiler/glsl/glcpp/libglcpp.a \
  compiler/glsl/libglsl_util.a mesa/libmesa_sse41.a gallium/auxiliary/libgalliumvl_stub.a; do gl+=("$mesa/src/$f"); done
for f in "$archive" "$tool" "$param" "${gl[@]}" "$vulkan/runtime/libc.prx"; do [[ -e $f ]] || { echo "link-title.sh: missing $f" >&2; exit 2; }; done
mkdir -p "$work/link/obj" "$work/link/stubs"
cc() { PS5_PAYLOAD_SDK="$sdk" sh "$vulkan/tooling/prospero-clang18" "$@"; }
cc -std=c++20 -O2 -fno-exceptions -fno-rtti -c "$native/app_crt.cpp" -o "$work/link/obj/app_crt.o"
stub() { cc -std=c11 -O2 -fPIC -c "$vulkan/vendor/ps5/sdk/stubs/$2" -o "$work/link/obj/$1_stub.o"
  "$sdk/bin/prospero-lld" --shared -soname "$1.prx" -o "$work/link/stubs/$1.so" "$work/link/obj/$1_stub.o"; }
stub libSceAgc agc_canary_link_stub.c; stub libSceAgcDriver agc_driver_canary_link_stub.c
source "$vulkan/tools/radv-link.sh"
radv_link_recipe "$vulkan" "$sdk" "$archive" || exit 2
# Имена libc, которых нет ни в одном модуле приложения: отвечает ps5/src/shims.c
shims=(isatty getresuid getresgid dl_iterate_phdr fchown fork vfork setsid pathconf getnameinfo gai_strerror lstat)
{ printf '{\n    local:\n'; printf '        %s;\n' "${shims[@]}" '__wrap_*' getargv; printf '};\n'; } > "$work/link/shims-local.map"
for name in "${shims[@]}"; do radv_link_flags+=("--defsym=$name=ps5dl_$name"); done
# --no-dynamic-linker: слабые имена Mesa становятся нулём, а не импортом
"$sdk/bin/prospero-lld" "${radv_linker_script[@]}" --eh-frame-hdr --gc-sections "${radv_link_flags[@]}" --wrap=fn_082dfca9 --wrap=fn_083fd216 --wrap=fn_08485136 --no-dynamic-linker \
  --version-script "$work/link/shims-local.map" --version-script "$native/app-symbols.map" --exclude-libs=ALL -u _ZTH23_mesa_glapi_tls_Context \
  -e _start -o "$work/link/llvm-pie.elf" "$work/link/obj/app_crt.o" --start-group "${objects[@]}" "${gl[@]}" --end-group \
  "$work/link/stubs/libSceAgc.so" "$work/link/stubs/libSceAgcDriver.so" "${radv_link_inputs[@]}" --as-needed "$sdk"/target/lib/*.so
if grep -q " U localeconv$" <<<"$("$sdk/bin/llvm-nm" "$work/link/llvm-pie.elf" 2>/dev/null)"; then echo "link-title.sh: localeconv is not bound" >&2; exit 1; fi
# Импорт, который даёт только libkernel_sys или libScePosixForWebKit, на консоли равен нулю: первый вызов - вылет. Не пропускать.
null_imports=$(comm -23 \
  <("$sdk/bin/llvm-nm" -D --undefined-only "$work/link/llvm-pie.elf" | awk '$1 == "U" { sub(/@.*/, "", $2); print $2 }' | sort -u) \
  <(for l in "$sdk"/target/lib/*.so "$work/link/stubs/libSceAgc.so" "$work/link/stubs/libSceAgcDriver.so"; do
      case ${l##*/} in libkernel_sys.so | libScePosixForWebKit.so) continue ;; esac
      "$sdk/bin/llvm-nm" -D --defined-only "$l" 2>/dev/null | awk '{ print $NF }'; done | sort -u))
[[ -z $null_imports ]] || { echo "link-title.sh: imports without a module: ${null_imports//$'\n'/ }" >&2; exit 1; }
"$tool" link --in "$work/link/llvm-pie.elf" --out "$work/eboot.elf" --stub-dir "$sdk/target/lib" --stub "$work/link/stubs/libSceAgc.so" \
  --stub "$work/link/stubs/libSceAgcDriver.so" --module-sdk 0x02000009 --companion-sdk 0x08050001 --file-name eboot.elf
app=$work/../dist/$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1]))["titleId"])' "$param")
mkdir -p "$app/sce_sys" "$app/sce_module"
"$tool" self --sign --in "$work/eboot.elf" --out "$app/eboot.bin" --magic 0x1D3D154F
"$tool" self --inspect --file "$app/eboot.bin" > /dev/null
cp "$param" "$app/sce_sys/"
(cd "$vulkan/runtime" && sha256sum --check --strict --quiet libc.prx.sha256); cp "$vulkan/runtime/libc.prx" "$app/sce_module/"
echo "done: $app (symbols - $work/link/llvm-pie.elf)"
