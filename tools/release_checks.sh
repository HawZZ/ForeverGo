#!/usr/bin/env bash
# What release.yml checks around a build. The tag's name alone decides what kind of run it is, so nobody can start the wrong one:
#   v0.0.1-beta.7+700          a release: both editions, marked latest
#   v0.0.1-beta.6-cn.1+135     a China test: China's file alone, a pre-release, never latest (see tools/build_editions.sh)
# Anything else with "-cn" in it is refused, so such a tag never publishes World's file.
#
#   tools/release_checks.sh before TAG          before the build
#   tools/release_checks.sh publish TAG DIST    checks the draft against the files in DIST and publishes it
#
# tools/test_release_checks.sh runs it against a made-up GitHub.
set -euo pipefail

STEP=${1:?before or publish}
TAG=${2:?tag}
API=repos/${GITHUB_REPOSITORY:?}
GRADLE=app/build.gradle.kts
case $TAG in *-[cC][nN]*) TEST=true ;; *) TEST=false ;; esac

fail() { echo "::error::$*"; exit 1; }
# The first of each is the release's; the dev build has its own below it.
version_code() { sed -n 's/.*versionCode = \([0-9][0-9]*\).*/\1/p' | sed -n 1p; }
version_name() { sed -n 's/.*versionName = "\(.*\)".*/\1/p' | sed -n 1p; }
releases() { gh api --paginate "$API/releases?per_page=100" --jq "$1"; }
# The highest version code a China test was published with; 0 without one.
last_test_code() { releases '.[] | select(.draft | not) | .tag_name | select(contains("-cn.")) | split("+")[1]' | sort -n | tail -1 | grep . || echo 0; }

before() {
  # This endpoint finds published releases only, so a draft left by a failed run passes.
  local answer
  if answer=$(gh api "$API/releases/tags/$TAG" --silent 2>&1); then fail "$TAG is already published and its files must not change. Publish a new version instead."; fi
  grep -q "HTTP 404" <<< "$answer" || fail "Can't tell whether $TAG is published: $answer"

  local tests name code
  tests=$(last_test_code)
  if ! $TEST; then
    name=$(version_name < $GRADLE)
    code=$(version_code < $GRADLE)
    # A subversion tag carries +digits (v0.0.1-beta.4.1+401) so beta 1-3 see it as newer; versionName leaves it out.
    [ "v$name" = "${TAG%%+*}" ] || fail "versionName is $name but the tag is $TAG"
    [ "$code" -gt "$tests" ] || fail "versionCode is $code, but a China test has $tests already. Its testers could not update to this release."
    return
  fi

  local last last_code
  last=$(gh api "$API/releases/latest" --jq .tag_name)
  name=${last%%+*}
  [[ "$TAG" =~ ^"$name"-cn\.[1-9][0-9]*\+([1-9][0-9]*)$ ]] || fail "The last release is $last, so a China test is called $name-cn.1+CODE, not $TAG"
  code=${BASH_REMATCH[1]}
  last_code=$(gh api "$API/contents/$GRADLE?ref=${last//+/%2B}" -H "Accept: application/vnd.github.raw+json" | version_code)
  [ -n "$last_code" ] || fail "Can't read the version code of $last"
  [ "$code" -gt "$last_code" ] && [ "$code" -gt "$tests" ] || fail "+$code has to be higher than $last ($last_code) and the last China test ($tests)"
}

publish() {
  local dist=$1 china=Mainland-China-ForeverGo-$TAG.apk id files first
  if $TEST && [ "$(ls "$dist")" != "$china
$china.sha256" ]; then fail "A China test has China's file alone, but $dist holds: $(ls "$dist" | xargs)"; fi

  id=$(releases ".[] | select(.draft and .tag_name == \"$TAG\") | .id")
  [[ "$id" =~ ^[0-9]+$ ]] || fail "Expected one draft for $TAG, found: $id"
  files=$(gh api "$API/releases/$id" --jq '.assets[] | select(.state == "uploaded") | .name')
  diff <(ls "$dist" | sort) <(sort <<< "$files") || fail "The draft does not hold exactly the files built here"

  if $TEST; then
    gh api -X PATCH "$API/releases/$id" -F draft=false -F prerelease=true -f make_latest=false --jq .html_url
    [ "$(gh api "$API/releases/latest" --jq .tag_name)" != "$TAG" ] || fail "$TAG is marked latest. Older apps would install it: mark the last release as latest again, now."
    return
  fi

  # China's updater knows a release only by this name, with the version code its testers' apps compare.
  china=Mainland-China-ForeverGo-v$(version_name < $GRADLE)-cn+$(version_code < $GRADLE).apk
  grep -qxF "$china" <<< "$files" || fail "$china is missing"

  # Apps from before the two editions install the first .apk listed here, so it has to be World's. Nothing can be changed after this.
  first=$(grep -m1 '\.apk$' <<< "$files")
  [ "$first" = "ForeverGo-$TAG.apk" ] || fail "Older apps would install $first"
  gh api -X PATCH "$API/releases/$id" -F draft=false -f make_latest=true --jq .html_url
}

cd "$(dirname "$0")/.."
case $STEP in
  before) before ;;
  publish) publish "${3:?folder with the files}" ;;
  *) fail "Unknown step $STEP" ;;
esac
