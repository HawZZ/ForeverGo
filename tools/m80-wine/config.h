/* Only the native Android ARM64 Wine startup program is built here. */
#if !defined(__ANDROID__) || !defined(__aarch64__)
#error M80 Android arm64 only
#endif
#ifndef _GNU_SOURCE
#define _GNU_SOURCE
#endif
#include <errno.h>
#include <stdint.h>
#include <sys/stat.h>
