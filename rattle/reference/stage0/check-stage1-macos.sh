#!/bin/bash
# SPDX-License-Identifier: Apache-2.0
# Exercise compiler source and host calls without substituting for the Stage 1 build.
set -euo pipefail
source "$(dirname "$0")/macos-env.sh"
cd "$here/../.."
mkdir -p build
dir=$(mktemp -d "$PWD/build/check-stage1.XXXXXXXX")
trap 'rm -rf "$dir"' EXIT
mkdir "$dir/app" "$dir/link" "$dir/core"
# Stage 0 reads every .rt file beside a root. Isolate the original module.
cp compiler/backend/link/src/align.rt "$dir/link/"
cp bootstrap/apple/core.rt "$dir/core/"
cat > "$dir/crates" <<'END'
core core/core.rt
link link/align.rt core
app app/main.rt core link
END
cat > "$dir/app/main.rt" <<'RT'
#![targets("aarch64-macos")]
use core::intrinsics::{addr, retype};
use core::ptr::NonNull;

fn main() -> u8 {
    if link::padding_at(16384, 16384) != 0 { return 1; }
    if link::padding_at(16385, 16384) != 16383 { return 2; }
    if link::padding_at(0xffff_ffff_ffff_ffff, 16384) != 1 { return 3; }
    unsafe {
        let bounds: *const [NonNull<u8>; 6] = retype(core::operations::inputs());
        let argv: *const [*const u8; 2] = retype((*bounds)[3]);
        let envp: *const u8 = retype((*bounds)[4]);
        if addr(envp) < addr(argv) + 24 { return 4; }
        let fd = core::darwin::open((*argv)[1], 0, 0);
        if fd < 0 { return 5; }
        let mut byte = 0u8;
        let n = core::darwin::read(fd as i32, &raw mut byte, 1);
        if core::darwin::close(fd as i32) != 0 { return 6; }
        if n != 1 { return 7; }
        link::padding_at(byte as u64, 64) as u8
    }
}
RT
: > "$dir/empty"
WORK=$dir/work SKIPPED=$dir/empty UNCOMPILED=$dir/empty JOBS=${JOBS:-2} \
  bash "$here/stage0.sh" --unproved --target macos "$dir/crates" "$dir/run"
[[ $(lipo -archs "$dir/run") == arm64 ]]
codesign --verify --strict "$dir/run"
expect() {
  local expected=$1 result=0
  shift
  "$dir/run" "$@" || result=$?
  if [[ $result != "$expected" ]]; then
    echo "expected exit $expected, got $result" >&2
    exit 1
  fi
}
expect 4
expect 5 "$dir/missing"
expect 7 "$dir/empty"
printf A > "$dir/input file"
expect 63 "$dir/input file"
printf Z > "$dir/input file"
expect 38 "$dir/input file"
echo "Stage 1 host: signed arm64 linker alignment and file input passed"
