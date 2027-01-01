#!/usr/bin/env bash
# Builds both editions from the same code, checks them, and puts them in OUTDIR, each with a .sha256:
#   ForeverGo-NAME.apk                 World: every region but mainland China
#   Mainland-China-ForeverGo-NAME.apk  China: mainland China only
#
#   tools/build_editions.sh NAME OUTDIR [Gradle arguments]
#
# Release (release.yml):  tools/build_editions.sh "$TAG" dist -PCURSEFORGE_PROXY=...
# Dev build:              tools/build_editions.sh Dev-295 OUTDIR -Pdev
# Test release:           the same, attached by hand to a GitHub pre-release. The updater never offers pre-releases.
# One edition alone:      ./gradlew -Pdev :app:assembleModernRelease                    World
#                         ./gradlew -Pdev -Pedition=china :app:assembleModernRelease    China
#
# -Pdev makes World the Dev app, which installs beside the released one. China has no Dev app: -Pdev only gives it the test build's number.
# Signed with another key than the releases, it can't be updated to one. It has to be uninstalled first, which deletes a game in App storage.
#
# AppUpdater.apkName knows these names. Apps from before the two editions install the first .apk of the release marked latest, and
# GitHub lists files by name, so China's name must sort after World's. A release with China's file alone must never be marked latest.
set -euo pipefail

[ $# -ge 2 ] || { sed -n '2,15p' "$0"; exit 1; }
NAME=$1
OUT=$2
shift 2
cd "$(dirname "$0")/.."
mkdir -p "$OUT"
OUT=$(cd "$OUT" && pwd)

SDK=${ANDROID_HOME:-$(sed -n 's/^sdk\.dir=//p' local.properties)}
TOOLS=$(ls -d "$SDK"/build-tools/* | sort -V | tail -1)
CHINA_HOSTS='battlenet\.com\.cn|blizzard\.cn|163\.com|netease\.com'

world_id=app.wowforeverytouch
case " $* " in *" -Pdev "* | *" -Pdev="*) world_id=$world_id.dev ;; esac
fail() { echo "build_editions: $*" >&2; exit 1; }
signer() { "$TOOLS/apksigner" verify --print-certs "$1" | sed -n 's/.*certificate SHA-256 digest: //p' | head -1; }
# Counts instead of grep -q, which would end unzip early and trip pipefail.
china_hosts() { unzip -p "$1" 'classes*.dex' | LC_ALL=C grep -aEc "$CHINA_HOSTS" || true; }

build() {
  local edition=$1 id=$2 apk=$OUT/$3
  shift 3
  rm -rf app/build/outputs/apk/modern/release
  ./gradlew --no-daemon --console=plain "-Pedition=$edition" "$@" :app:assembleModernRelease
  cp app/build/outputs/apk/modern/release/app-modern-release.apk "$apk"
  local built
  built=$("$TOOLS/aapt2" dump packagename "$apk")
  [ "$built" = "$id" ] || fail "$edition is $built, not $id"
  [ -n "$(signer "$apk")" ] || fail "$edition is not signed"
  (cd "$OUT" && shasum -a 256 "${apk##*/}" > "${apk##*/}.sha256")
}

world=ForeverGo-$NAME.apk
china=Mainland-China-ForeverGo-$NAME.apk
build world "$world_id" "$world" "$@"
build china app.forevergo.cn "$china" "$@"

[ "$(signer "$OUT/$world")" = "$(signer "$OUT/$china")" ] || fail "the editions are signed with different keys"
[ "$(china_hosts "$OUT/$world")" = 0 ] || fail "World names a server in China"
[ "$(china_hosts "$OUT/$china")" != 0 ] || fail "China names no server in China, so the check above sees nothing"
echo "Signed with $(signer "$OUT/$world")"
cat "$OUT/$world.sha256" "$OUT/$china.sha256"
