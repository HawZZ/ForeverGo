#!/usr/bin/env bash
# Builds the Turnip that Dev builds offer next to the released drivers, to measure tools/turnip/sched-adaptive.patch.
# It is Turnip V32 (turnip-gen8-kgsl.zip) from the same sources, with that one patch.
# Usage: tools/turnip/build.sh [output directory]
# Needs Docker; everything else is installed in the container.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
OUT="${1:-$SCRIPT_DIR/../../app/src/dev/assets/bundled_components}"
mkdir -p "$OUT"
OUT="$(cd "$OUT" && pwd)"

# amd64, because the Linux NDK is an x86_64 build.
docker run --rm -i --platform linux/amd64 -v "$SCRIPT_DIR:/patches:ro" -v "$OUT:/out" \
    ubuntu@sha256:168a88cc61bdd95c8f871e3903d4e0a525e340c2b28a70dadd6d1503ecc7c391 bash -s <<'CONTAINER'
set -euo pipefail
JOBS=$(($(awk '/MemAvailable/ { print $2 }' /proc/meminfo) / 1000000))
JOBS=$((JOBS < 1 ? 1 : JOBS > $(nproc) ? $(nproc) : JOBS))

export DEBIAN_FRONTEND=noninteractive
# Mesa's generators go through Python sets, whose order is random otherwise.
export PYTHONHASHSEED=0
apt-get update -qq
apt-get install -qq -y --no-install-recommends ca-certificates curl git unzip zip bison flex glslang-tools g++ libc6-dev \
    ninja-build pkg-config python3-venv >/dev/null

mkdir /build && cd /build
fetch() {
    curl -fsSL --retry 3 -o "$1" "$2"
    echo "$3  $1" | sha256sum -c -
}
fetch ndk.zip https://dl.google.com/android/repository/android-ndk-r27b-linux.zip \
    33e16af1a6bbabe12cad54b2117085c07eab7e4fa67cdd831805f0e94fd826c1
fetch base.tar.gz https://codeload.github.com/whitebelyash/mesa-unified/tar.gz/9c7e022677dfa3abb356c2b6732cbd2e25783d01 \
    428af594dadc2e3b56c7985a9c95e23b9e5159e536c145f5aac0c75c380ddc20
# The patches of Turnip V32 and the list of Python packages. The last patch of its series is not in Turnip V32.
fetch kit.zip https://github.com/racha/ForeverGo/releases/download/components-v2/Turnip-V32-FGfix-source.zip \
    f53cc23de3e0bb821ac64fa812439a9323ef0e3981852a59383522e5c5e4fb27
unzip -q ndk.zip
unzip -q kit.zip -d kit
mkdir src
tar -xzf base.tar.gz -C src --strip-components=1
for patch in $(grep -v '^fgfix$' kit/series); do git -C src apply --no-index "/build/kit/patches/$patch.patch"; done
git -C src apply --no-index /patches/sched-adaptive.patch

python3 -m venv env
env/bin/pip install -q -r kit/requirements.txt
export PATH="/build/env/bin:$PATH"

NDK=/build/android-ndk-r27b/toolchains/llvm/prebuilt/linux-x86_64/bin
cat > android.ini <<CROSS
[binaries]
c = '$NDK/aarch64-linux-android28-clang'
cpp = '$NDK/aarch64-linux-android28-clang++'
ar = '$NDK/llvm-ar'
strip = '$NDK/llvm-strip'
[host_machine]
system = 'android'
cpu_family = 'aarch64'
cpu = 'armv8-a'
endian = 'little'
[built-in options]
c_link_args = ['-Wl,-z,max-page-size=16384']
cpp_link_args = ['-static-libstdc++','-Wl,-z,max-page-size=16384']
CROSS
meson setup obj src --cross-file android.ini --buildtype release -Db_ndebug=true -Dplatforms=android -Dplatform-sdk-version=28 \
    -Dandroid-stub=true -Dvulkan-drivers=freedreno -Dfreedreno-kmds=kgsl -Dgallium-drivers= -Degl=disabled -Dgbm=disabled \
    -Dglx=disabled -Dllvm=disabled -Dopengl=false -Dgles1=disabled -Dgles2=disabled -Dvideo-codecs= -Dbuild-tests=false -Dstrip=true
ninja -C obj -j "$JOBS" src/freedreno/vulkan/libvulkan_freedreno.so

mkdir zip
"$NDK/llvm-strip" -o zip/libvulkan_freedreno.so obj/src/freedreno/vulkan/libvulkan_freedreno.so
cp -r kit/licenses zip/
{
    echo "ForeverGo V32 lab 1 for Adreno 8xx, arm64-v8a, Android 28+, 16 KB alignment. Only for Dev builds."
    echo "Built by tools/turnip/build.sh with tools/turnip/sched-adaptive.patch, after"
    echo "https://github.com/YoruDev-Ryland/WoWForeverywhere/pull/122 by grutamu."
    grep -v 'FGfix\|^Experimental build\|^Selected error-path\|^Additional pointer' kit/NOTICE.txt
} > zip/NOTICE.txt
cat > zip/meta.json <<META
{
  "schemaVersion": 1,
  "name": "Turnip-V32-lab1",
  "description": "Turnip V32 with a switch for another shader scheduler. Only for measurements.",
  "author": "Mesa contributors, whitebelyash, RP6, grutamu, ForeverGo",
  "vendor": "Mesa",
  "packageVersion": "1",
  "driverVersion": "26.3.0-devel-9c7e022+kgsl+rp6sched+lab1",
  "minApi": 28,
  "libraryName": "libvulkan_freedreno.so"
}
META
# The same times, modes and order, so the same sources give the same ZIP.
chmod -R u=rwX,go=rX zip
find zip -exec touch -h -d 1980-01-01T00:00:00Z {} +
rm -f /out/turnip-gen8-lab1.zip
(cd zip && find . -type f | LC_ALL=C sort | TZ=UTC zip -q -9 -X -@ /out/turnip-gen8-lab1.zip)
sha256sum /out/turnip-gen8-lab1.zip
CONTAINER
