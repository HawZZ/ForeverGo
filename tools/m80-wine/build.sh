#!/usr/bin/env bash
# Android NDK r27d. A local Wine entry program, not an APK or an ntdll replacement.
set -eu
: "${ANDROID_NDK_ROOT:?Set ANDROID_NDK_ROOT to Android NDK r27d}"
output="${1:?Pass a destination for M80WineSafe}"
case "$output" in /*) ;; *) output="$PWD/$output" ;; esac
case "$(uname -s)" in
    Darwin) host=darwin-x86_64 ;;
    Linux) host=linux-x86_64 ;;
    *) exit 2 ;;
esac
b="$ANDROID_NDK_ROOT/toolchains/llvm/prebuilt/$host/bin"
cd "$(dirname "$0")"
"$b/aarch64-linux-android29-clang" -std=c11 -Os -Werror -Wall -Wextra \
    -ffile-prefix-map="$PWD"=. -fPIE -pie -fstack-protector-strong \
    -Wl,--export-dynamic,-z,relro,-z,now,-z,max-page-size=16384,--build-id=none \
    -s main.c -ldl -o "$output"
"$b/llvm-readelf" -lW "$output" | grep -q 'interpreter: /system/bin/linker64'
for name in wine_main_preload_info wine_r_debug; do
    "$b/llvm-readelf" --dyn-syms -W "$output" | grep -q "OBJECT .*GLOBAL .*DEFAULT .* $name$"
done
"$b/llvm-readelf" -d "$output" | grep NEEDED
