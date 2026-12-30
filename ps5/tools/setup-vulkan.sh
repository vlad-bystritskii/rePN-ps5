#!/usr/bin/env bash
# PS5_Vulkan (RADV, packaging tools) and the payload SDKs, at the revisions this port was built with. build-ps5.sh runs it.
# Only the needed commits are fetched. Folders that already exist must be at the same revisions; they are not touched otherwise.
set -euo pipefail
parent=${PS5_PARENT:-$HOME/ps5}; base=${PS5_GIT_BASE:-https://github.com/mihawk-99}
vulkan_rev=7f492b4c6f67a4e8c8c67a4272cfeef22abea9cc
template_rev=91179df760df1e6c6f2d4d172bc435319d79ff3c
export PATH=/usr/lib/llvm-18/bin:$PATH
mkdir -p "$parent"
# fetch NAME REVISION: the commit is in the repository afterwards
fetch() {
  [[ -d $parent/$1/.git ]] || git init -q "$parent/$1"
  git -C "$parent/$1" cat-file -e "$2^{commit}" 2>/dev/null || { echo "fetching $1 ${2:0:12}"; git -C "$parent/$1" fetch -q --depth 1 "$base/$1.git" "$2"; }
}
# checkout NAME REVISION: for the two repositories whose scripts are used
checkout() {
  fetch "$1" "$2"
  local now; now=$(git -C "$parent/$1" rev-parse -q --verify HEAD || true)
  [[ $now == "$2" ]] || { [[ -z $now ]] || { echo "$parent/$1 is at ${now:0:12}, this port needs ${2:0:12}: move it away or set PS5_PARENT" >&2; exit 2; }
    git -C "$parent/$1" -c advice.detachedHead=false checkout -q "$2"; }
}
checkout PS5_Vulkan $vulkan_rev; checkout PS5_VulkanTemplate $template_rev
vulkan=$parent/PS5_Vulkan; template=$parent/PS5_VulkanTemplate
pin() { sed -n "s/^$2=.*\([0-9a-f]\{40\}\).*/\1/p" "$1"; }
fetch PS5_PayloadSDK "$(pin "$vulkan/tools/setup-native-dependencies.sh" sdk_revision)"
fetch PS5_PayloadSDK "$(pin "$template/ps5/tools/setup-sdk.sh" sdk_revision)"
[[ -f $vulkan/.deps/work/radv-src/.revision ]] || fetch PS5_Mesa "$(pin "$vulkan/tools/build-radv.sh" mesa_revision)"
bash "$vulkan/tools/setup-native-dependencies.sh" > /dev/null
bash "$template/ps5/tools/setup-sdk.sh" > /dev/null
if [[ ! -x $vulkan/build/host/ps5-native-tool || ! -f $vulkan/runtime/libc.prx ]]; then
  # make goes on to build a sample app, which may fail: only these two files matter
  make -C "$vulkan" > "$vulkan/build-bootstrap-make.log" 2>&1 || true
  [[ -x $vulkan/build/host/ps5-native-tool && -f $vulkan/runtime/libc.prx ]] || { tail -20 "$vulkan/build-bootstrap-make.log" >&2; exit 1; }
fi
[[ -f $vulkan/.deps/native/radv-release/PROVENANCE.txt ]] || echo "building RADV, this takes a few minutes"
bash "$vulkan/tools/build-radv.sh" release
