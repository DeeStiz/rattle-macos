#!/bin/bash
# SPDX-License-Identifier: Apache-2.0
# Run from stock macOS shells without changing the user's PATH.
set -euo pipefail
runtime=no
case ${1:-} in
  --darwin-runtime) runtime=yes; shift ;;
  --darwin-alloc) runtime=alloc; shift ;;
esac
if [[ $# != 3 || $1 != --unproved || $2 != *.rt ]]; then
  echo "usage: $0 [--darwin-runtime|--darwin-alloc] --unproved ROOT.rt OUTPUT" >&2
  exit 2
fi
source "$(dirname "$0")/macos-env.sh"
if [[ ! -f $2 || -L $2 || ${2##*/} =~ [[:space:]] ]]; then
  echo "expected a regular .rt root file without whitespace in its name" >&2
  exit 2
fi
if [[ -L $3 || -d $3 || $3 == *.rt || $2 -ef $3 ]]; then
  echo "choose a separate executable output path" >&2
  exit 2
fi
root=$(realpath -e -- "$2")
output=$(realpath -- "$3")
# Give every build fresh intermediate modules. Use short manifest paths even
# when the source directory contains spaces. Publish only a checked executable.
mkdir -p "$here/../../build"
scratch=$(mktemp -d "$here/../../build/stage0.XXXXXXXX")
trap 'rm -rf "$scratch"' EXIT
ln -s "${root%/*}" "$scratch/app"
ln -s "$here/../../bootstrap/apple" "$scratch/apple"
if [[ $runtime == alloc ]]; then
  # Use the regular allocator graph. Only std has a Darwin-specific root.
  library=$here/../../library
  for crate in core os access heap global alloc; do
    ln -s "$library/$crate/src" "$scratch/$crate"
  done
  mkdir -p "$scratch/std/fs"
  cp "$library/std/darwin/alloc-root.rt" "$scratch/std/lib.rt"
  cp "$library/std/darwin/src/fs.rt" "$scratch/std/fs/stream.rt"
  cp "$library/std/src/alloc.rt" "$library/std/darwin/"{host,fs}.rt \
    "$library/std/darwin/src/io.rt" "$scratch/std/"
  cat > "$scratch/crates" <<EOF
core core/lib.rt
os os/lib.rt core
access access/lib.rt core os
heap heap/lib.rt core access os
global global/lib.rt core
alloc alloc/lib.rt core global
std std/lib.rt core os access heap global alloc
app app/${root##*/} core std
EOF
  : > "$scratch/empty"
  export SKIPPED=$here/../../bootstrap/skipped UNCOMPILED=$scratch/empty
elif [[ $runtime == yes ]]; then
  library=$here/../../library
  mkdir "$scratch/os" "$scratch/heap"
  cp "$library/os/darwin/lib.rt" "$library/os/src/intrinsics.rt" "$scratch/os/"
  cp "$library/heap/darwin/lib.rt" "$library/heap/src/mapping.rt" "$scratch/heap/"
  ln -s "$library/std/darwin/src" "$scratch/std"
  cat > "$scratch/crates" <<EOF
core apple/core.rt
os os/lib.rt core
heap heap/lib.rt core
std std/lib.rt core os
app app/${root##*/} core os heap std
EOF
  : > "$scratch/empty"
  export SKIPPED=$scratch/empty UNCOMPILED=$scratch/empty
else
  printf 'core apple/core.rt\napp app/%s core\n' "${root##*/}" > "$scratch/crates"
fi
WORK="$scratch/work" JOBS=${JOBS:-2} bash "$here/stage0.sh" --unproved --target macos "$scratch/crates" "$scratch/program"
if [[ $runtime == alloc ]]; then
  [[ -f $scratch/work/macos/stubs && ! -s $scratch/work/macos/stubs ]] || { echo "expected zero allocator stubs" >&2; exit 1; }
fi
mv -T -- "$scratch/program" "$output"
