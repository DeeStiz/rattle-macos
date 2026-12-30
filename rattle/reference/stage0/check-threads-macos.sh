#!/bin/bash
# SPDX-License-Identifier: Apache-2.0
set -euo pipefail
source "$(dirname "$0")/macos-env.sh"
cd "$here/../.."
mkdir -p build
dir=$(mktemp -d "$PWD/build/check-threads.XXXXXXXX")
trap 'rm -rf "$dir"' EXIT
mkdir "$dir/app"
cat > "$dir/app/main.rt" <<'RT'
// Neither side can complete this handshake if spawn runs synchronously.
unsafe fn worker(state: *mut u32) {
    unsafe {
        os::atomic_store(state, 1u32);
        while os::atomic_load(state) != 2 {}
        os::atomic_store(state, 42u32);
    }
}

fn main() -> u8 {
    let mut state = 0u32;
    let word = &raw mut state;
    unsafe {
        if os::spawn(worker, word, 16777216) { return 1; }
        if !os::spawn(worker, word, 4194304) { return 2; }
        while os::atomic_load(word) != 1 {}
        os::atomic_store(word, 2u32);
        while os::atomic_load(word) != 42 {}
    }
    42
}
RT
"$here/macos.sh" --darwin-runtime --unproved "$dir/app/main.rt" "$dir/run"
test "$(lipo -archs "$dir/run")" = arm64
codesign --verify --strict "$dir/run"
result=0
timeout 15 "$dir/run" || result=$?
echo "Darwin worker handshake returned $result"
test "$result" = 42
