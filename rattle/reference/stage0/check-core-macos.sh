#!/bin/bash
# SPDX-License-Identifier: Apache-2.0
# Test the first Stage 1 dependency, without the reduced bootstrap/apple core.
set -euo pipefail
if [[ $# != 0 && ( $# != 1 || $1 != --heap ) ]]; then echo "usage: $0 [--heap]" >&2; exit 2; fi
source "$(dirname "$0")/macos-env.sh"
cd "$here/../.."
mkdir -p build
dir=$(mktemp -d "$PWD/build/check-core.XXXXXXXX")
trap 'rm -rf "$dir"' EXIT
mkdir "$dir/app"
ln -s "$PWD/library/core/src" "$dir/core"
if [[ ${1:-} == --heap ]]; then
  for crate in os access heap; do ln -s "$PWD/library/$crate/src" "$dir/$crate"; done
  cat > "$dir/crates" <<'END'
core core/lib.rt
os os/lib.rt core
access access/lib.rt core os
heap heap/lib.rt core access os
app app/main.rt core os heap
END
  cat > "$dir/app/main.rt" <<'RT'
fn main() -> u8 {
    let mut lock = os::lock::unlocked();
    unsafe {
        if !os::lock::try_acquire(&raw mut lock) { return 1; }
        if os::lock::try_acquire(&raw mut lock) { return 2; }
        os::lock::release(&raw mut lock);
        let p = heap::allocate(64, 16);
        if core::operations::addr(p) == 0 { return 3; }
        *p = 42;
        let byte = *p;
        heap::deallocate(p, 64, 16);
        byte
    }
}
RT
else
  cat > "$dir/app/main.rt" <<'RT'
trait Step { fn step(&self, n: u8) -> u8; }
struct A;
struct B;
impl Step for A { fn step(&self, n: u8) -> u8 { n + 3 } }
impl Step for B { fn step(&self, n: u8) -> u8 { n + 7 } }
fn apply(f: &dyn Step, n: u8) -> u8 { f.step(n) }
fn main() -> u8 { apply(&B, apply(&A, 32)) }
RT
  printf 'core core/lib.rt\napp app/main.rt core\n' > "$dir/crates"
fi
: > "$dir/empty"
WORK=$dir/work SKIPPED=$PWD/bootstrap/skipped UNCOMPILED=$dir/empty JOBS=${JOBS:-2} \
  bash "$here/stage0.sh" --unproved --target macos "$dir/crates" "$dir/run"
[[ ! -s $dir/work/macos/stubs && $(lipo -archs "$dir/run") == arm64 ]]
codesign --verify --strict "$dir/run"
result=0
"$dir/run" || result=$?
[[ $result == 42 ]] || { echo "expected exit 42, got $result" >&2; exit 1; }
echo "Stage 1 core: signed arm64 executable returned 42"
