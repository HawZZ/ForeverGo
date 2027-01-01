#!/usr/bin/env bash
# release_checks.sh against a fake gh: no network, and nothing is published. Run: tools/test_release_checks.sh
set -uo pipefail

HERE=$(cd "$(dirname "$0")" && pwd)
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT
mkdir -p "$T/bin" "$T/repo/tools" "$T/repo/app"
cp "$HERE/release_checks.sh" "$T/repo/tools/"

# releases.json is GitHub's list, latest the tag marked so, last.gradle the build file of that release. A PATCH is written down in patch.
cat > "$T/bin/gh" <<'GH'
#!/usr/bin/env bash
shift
patch= jq=. url= fields=
while [ $# -gt 0 ]; do
  case $1 in
    -X) patch=$2; shift 2 ;;
    --jq) jq=$2; shift 2 ;;
    -F | -f) fields="$fields $2"; shift 2 ;;
    -H) shift 2 ;;
    --silent | --paginate) shift ;;
    *) url=${1#repos/o/r/}; shift ;;
  esac
done
cd "$STUB"
if [ -n "$patch" ]; then
  echo "$url$fields" >> patch
  case $fields in *make_latest=true*) echo v-new > latest ;; esac
  if [ -f latest_goes_wrong ]; then cat latest_goes_wrong > latest; fi
  echo https://example.com
  exit
fi
case $url in
  releases/tags/*)
    [ ! -f offline ] || { echo "gh: HTTP 502" >&2; exit 1; }
    jq -e --arg t "${url#releases/tags/}" 'any(.[]; .tag_name == $t and (.draft | not))' releases.json > /dev/null || { echo "gh: Not Found (HTTP 404)" >&2; exit 1; } ;;
  releases/latest) jq -Rr "{tag_name: .} | $jq" latest ;;
  "releases?per_page=100") jq -r "$jq" releases.json ;;
  releases/*) jq --argjson id "${url#releases/}" '.[] | select(.id == $id)' releases.json | jq -r "$jq" ;;
  contents/*ref=v0.0.1-beta.6%2B600) cat last.gradle ;;
  *) echo "unexpected: $url" >&2; exit 1 ;;
esac
GH
chmod +x "$T/bin/gh"
export STUB=$T PATH="$T/bin:$PATH" GITHUB_REPOSITORY=o/r

LAST=v0.0.1-beta.6+600
TEST=v0.0.1-beta.6-cn.1+135
NEXT=v0.0.1-beta.7+700
bad=0
gradle() { printf '        versionCode = %s\n        versionName = "%s"\n            versionCode = 298\n            versionName = "0.0.1-beta.6"\n' "$1" "$2"; }
# state TAG... : published besides the last release
state() {
  rm -rf "$T"/{offline,latest_goes_wrong,patch,dist}
  echo $LAST > "$T/latest"
  gradle 134 0.0.1-beta.6 > "$T/last.gradle"
  cp "$T/last.gradle" "$T/repo/app/build.gradle.kts"
  printf '%s\n' $LAST "$@" | jq -Rn '[inputs | {id: 1, tag_name: ., draft: false, assets: []}]' > "$T/releases.json"
}
# draft TAG FILE... : the same files in dist and in a draft, in GitHub's order
draft() {
  mkdir "$T/dist"
  (cd "$T/dist" && touch "${@:2}")
  printf '%s\n' "${@:2}" | LC_ALL=C sort | jq -Rn --arg t "$1" '[{id: 7, tag_name: $t, draft: true, assets: [inputs | {name: ., state: "uploaded"}]}]' > "$T/draft"
  jq -s add "$T/releases.json" "$T/draft" > "$T/both" && mv "$T/both" "$T/releases.json"
}
run() { out=$("$T/repo/tools/release_checks.sh" "$@" 2>&1); }
ok() { run "${@:2}" || { echo "FAILED: $1: $out"; bad=1; }; }
# no WHAT PART_OF_THE_ERROR arguments...
no() { if run "${@:3}" || [[ "$out" != *"$2"* ]]; then echo "FAILED: $1: $out"; bad=1; fi; }
patched() { [ "$(cat "$T/patch" 2> /dev/null)" = "$2" ] || { echo "FAILED: $1: $(cat "$T/patch" 2> /dev/null)"; bad=1; }; }

state
ok "a first China test" before $TEST
ok "a later one before any other" before v0.0.1-beta.6-cn.12+150
no "the last release's code" "has to be higher" before v0.0.1-beta.6-cn.1+134
no "read as the next release" "so a China test is called" before v0.0.1-beta.7-cn.1+135
no "cn without a number" "so a China test is called" before v0.0.1-beta.6-cn+135
no "the names from before" "so a China test is called" before v0.0.1-beta.6.0.1-cn-test+135
no "another way to write cn" "so a China test is called" before v0.0.1-beta.6-CN.1+135
no "no number" "so a China test is called" before v0.0.1-beta.6-cn.0+135
no "a dot is no wildcard" "so a China test is called" before v0x0.1-beta.6-cn.1+135
no "a dev ending" "so a China test is called" before v0.0.1-beta.6-cn.1+135-dev
no "without cn it is a release, which this version is not" "versionName is" before v0.0.1-beta.6.1+135
touch "$T/offline"
no "GitHub does not answer" "Can't tell" before $TEST

state $TEST
no "a tag that has a release" "already published" before $TEST
no "a code a test already has" "has to be higher" before v0.0.1-beta.6-cn.2+135
ok "the next test" before v0.0.1-beta.6-cn.2+136
gradle 135 0.0.1-beta.7 > "$T/repo/app/build.gradle.kts"
no "a release the testers could not update to" "could not update" before $NEXT
gradle 136 0.0.1-beta.7 > "$T/repo/app/build.gradle.kts"
ok "a release after a test" before $NEXT
no "the last release again" "already published" before $LAST

CHINA=Mainland-China-ForeverGo-$TEST.apk
state
draft $TEST "$CHINA" "$CHINA.sha256"
ok "publishing a China test" publish $TEST "$T/dist"
patched "a pre-release, not latest" "releases/7 draft=false prerelease=true make_latest=false"
echo $TEST > "$T/latest_goes_wrong"
no "latest moved all the same" "is marked latest" publish $TEST "$T/dist"
for extra in "ForeverGo-$TEST.apk" "ForeverGo-$LAST.apk" WoW-Foreverywhere.apk "ForeverGo-addon-$TEST.zip"; do
  state
  draft $TEST "$CHINA" "$CHINA.sha256" "$extra"
  no "a China test with $extra" "China's file alone" publish $TEST "$T/dist"
  patched "nothing is published" ""
done
state
draft $TEST "$CHINA" "$CHINA.sha256"
jq '(.[] | select(.draft) | .assets) += [{name: "ForeverGo-old.apk", state: "uploaded"}]' "$T/releases.json" > "$T/both" && mv "$T/both" "$T/releases.json"
no "a World file left in the draft" "exactly the files" publish $TEST "$T/dist"
patched "nothing is published" ""
state
mkdir "$T/dist" && touch "$T/dist/$CHINA" "$T/dist/$CHINA.sha256"
no "no draft" "Expected one draft" publish $TEST "$T/dist"

release=("ForeverGo-$NEXT.apk" "ForeverGo-$NEXT.apk.sha256" Mainland-China-ForeverGo-v0.0.1-beta.7-cn+135.apk "ForeverGo-addon-$NEXT.zip" WoW-Foreverywhere.apk)
next() { state; gradle 135 0.0.1-beta.7 > "$T/repo/app/build.gradle.kts"; }
next
draft $NEXT "${release[@]}"
ok "publishing a release" publish $NEXT "$T/dist"
patched "latest" "releases/7 draft=false make_latest=true"
next
draft $NEXT "${release[@]:2}"
no "China's file first" "Older apps would install" publish $NEXT "$T/dist"
patched "nothing is published" ""
for wrong in "Mainland-China-ForeverGo-$NEXT.apk" Mainland-China-ForeverGo-v0.0.1-beta.7-cn+134.apk; do
  next
  draft $NEXT "${release[0]}" "$wrong"
  no "China's file is called $wrong" "beta.7-cn+135.apk is missing" publish $NEXT "$T/dist"
  patched "nothing is published" ""
done

[ $bad = 0 ] && echo "release checks ok"
exit $bad
