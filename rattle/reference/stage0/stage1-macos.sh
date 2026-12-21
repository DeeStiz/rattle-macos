#!/bin/bash
# SPDX-License-Identifier: Apache-2.0
# Prepare the real bootstrap compiler graph before scheduling its expensive MIR build.
set -euo pipefail
case ${1:-} in
  --prepare|--unproved) [[ $# == 1 ]] || exit 2 ;;
  *) echo "usage: $0 --prepare|--unproved" >&2; exit 2 ;;
esac
source "$(dirname "$0")/macos-env.sh"
if (( BASH_VERSINFO[0] < 5 )); then exec bash "$0" "$@"; fi
cd "$here/../.."
if [[ $PWD =~ [[:space:]] ]]; then
  echo "Stage 1 manifest requires a checkout path without whitespace" >&2
  exit 1
fi
export JOBS=${JOBS:-2}
out=build/stage1-macos
mkdir -p "$out"
run=$(mktemp -d "$out/run.XXXXXXXX")
echo "Stage 1 inputs: $run"
# steps.sh sets up the Linux Cargo environment and unsets ANTT. Keep it
# local to source generation. Its bare antt command must use our host binary.
(
  host=$ANTT
  source bootstrap/steps.sh
  antt() { "$host" "$@"; }
  generate_sources "$run"
  stage1_manifest
) > "$run/crates"
awk '
  NF < 2 || seen[$1]++ || (NR == 1 && $1 != "core") { exit 1 }
  { for (i = 3; i <= NF; ++i) if (!seen[$i] || $i == $1) exit 1 }
  END { if ($1 != "bootstrap") exit 1 }
' "$run/crates" || { echo "invalid Stage 1 dependency order" >&2; exit 1; }
# Fast diagnostic for the current single-line root attributes. Stage 0
# remains responsible for parsing and enforcing all target restrictions.
while read -r name root deps; do
  [[ -s $root ]] || { echo "missing source for $name: $root" >&2; exit 1; }
  awk -v name="$name" '/^#!\[targets\(.*\)\]$/ && !/"aarch64-macos"/ {print name, FILENAME, $0}' "$root"
done < "$run/crates" > "$run/excluded"
echo "$(wc -l < "$run/crates") crates, $(wc -l < "$run/excluded") explicit exclusions (see $run/excluded)"
if [[ $1 == --prepare ]]; then exit 0; fi
if [[ -s $run/excluded ]]; then
  echo "cannot build Stage 1 for macOS yet" >&2
  head -1 "$run/excluded" >&2
  exit 1
fi
WORK=$PWD/$run/work SKIPPED=$PWD/bootstrap/skipped UNCOMPILED=$PWD/bootstrap/uncompiled \
  bash "$here/stage0.sh" --unproved --target macos "$run/crates" "$run/bootstrap"
[[ $(lipo -archs "$run/bootstrap") == arm64 ]]
codesign --verify --strict "$run/bootstrap"
echo "Signed arm64 compiler: $run/bootstrap"
