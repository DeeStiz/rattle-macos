#!/bin/bash
# SPDX-License-Identifier: Apache-2.0
set -euo pipefail
source "$(dirname "$0")/macos-env.sh"
cd "$here/../.."
mkdir -p build
dir=$(mktemp -d "$PWD/build/check-darwin.XXXXXXXX")
trap 'rm -rf "$dir"' EXIT
mkdir "$dir/app"
cat > "$dir/app/main.rt" <<'RT'
use core::intrinsics::{addr, retype};
use core::ptr::NonNull;

fn main() -> u8 {
    unsafe {
        let bounds: *const [NonNull<u8>; 6] = retype(core::operations::inputs());
        let argv: *const [*const u8; 2] = retype((*bounds)[3]);
        let envp: *const u8 = retype((*bounds)[4]);
        if addr(envp) < addr(argv) + 24 { return 1; }
        let word = 0u32;
        os::timed_wait(&raw const word, 1, 1);
        os::wake_all(&raw const word);
        if os::getpid() <= 0 { return 2; }
        if addr(core::operations::map_pages(0)) != 0 { return 3; }
        if addr(heap::allocate(1, 3)) != 0 { return 4; }
        let p = heap::allocate(16385, 16384);
        if addr(p) == 0 || (addr(p) & 16383) != 0 { return 5; }
        let exposed = p as usize;
        let restored = exposed as *mut u8;
        if addr(restored) != addr(p) || *restored != 0 { return 11; }
        let last = core::operations::with_addr(p, addr(p) + 16384);
        if *p != 0 || *last != 0 { return 6; }
        // A failed CAS must preserve the old byte. Fetch-add wraps at 8 bits.
        os::atomic_store(p, 254u8);
        if os::compare_exchange(p, 0u8, 99u8) != 254 { return 12; }
        if os::atomic_load(p) != 254 { return 13; }
        if os::compare_exchange(p, 254u8, 255u8) != 254 { return 14; }
        if os::fetch_add(p, 2u8) != 255 { return 15; }
        if os::swap(p, 0u8) != 1 || *p != 0 { return 16; }
        *last = 42;
        let status = std::fs::copy_to((*argv)[1], 1, p, 16384);
        if *last != 42 { return 7; }
        heap::deallocate(p, 16385, 16384);
        if status == -2 { return 8; }
        if status < 0 { return 9; }
        0
    }
}
RT
: > "$dir/empty"
"$here/macos.sh" --darwin-runtime --unproved "$dir/app/main.rt" "$dir/run"
"$ANTT" check --no-cache --step-limit 400000000000 --memory-limit 32GiB \
  bootstrap/arm64/proof/src/AtomicActions.antt
[[ $(lipo -archs "$dir/run") == arm64 ]]
codesign --verify --strict "$dir/run"
"$dir/run" "$dir/empty" > "$dir/output"
cmp "$dir/empty" "$dir/output"
cat "$dir/run" "$dir/app/main.rt" > "$dir/input file"
"$dir/run" "$dir/input file" > "$dir/output"
cmp "$dir/input file" "$dir/output"
result=0
"$dir/run" "$dir/missing" || result=$?
[[ $result == 8 ]]
result=0
"$dir/run" "$dir/input file" >&- || result=$?
[[ $result == 9 ]]
echo "Darwin arm64 wait/wake, pointer round trip, atomic operations, mapped heap and binary file I/O passed"
