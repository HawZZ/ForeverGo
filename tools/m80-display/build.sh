#!/usr/bin/env sh
set -eu
dir=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
compiler=${1:-aarch64-w64-mingw32-clang}
output=${2:-"$dir/build/M80DisplayARM64.exe"}
mkdir -p "$(dirname -- "$output")"
# Third argument: Vulkan-Headers v1.3.296 include directory.
includes=${3:-"${VULKAN_SDK:-}/include"}
test -r "$includes/vulkan/vulkan.h" || { echo "Khronos Vulkan-Headers v1.3.296 required" >&2; exit 2; }
"$compiler" -I"$includes" -std=c11 -Os -Wall -Wextra -Werror -ffreestanding -nostdlib -fno-stack-protector \
    -ffile-prefix-map="$dir"=. -Wl,-e,entry -Wl,--subsystem,windows -s \
    -Wl,--no-insert-timestamp -Wl,--build-id=none "$dir/display.c" -luser32 -ladvapi32 -lkernel32 -o "$output"
