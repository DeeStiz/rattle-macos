#!/bin/bash
# SPDX-License-Identifier: Apache-2.0
# Exercise the default allocator through std, without a custom global allocator.
set -euo pipefail
source "$(dirname "$0")/macos-env.sh"
cd "$here/../.."
mkdir -p build
dir=$(mktemp -d "$PWD/build/check-alloc.XXXXXXXX")
trap 'rm -rf "$dir"' EXIT
mkdir "$dir/app"
cat > "$dir/app/main.rt" <<'RT'
fn main() -> u8 {
    let mut byte = 0u8;
    if unsafe { std::io::read(0, &raw mut byte, 1) } != 1 { return 1; }
    let mut values = Vec::with_capacity(1);
    values.push(byte);
    let mut i = 0u8;
    while i < 32 {
        values.push(i);
        i += 1;
    }
    if values.len() != 33 { return 2; }
    while i > 0 {
        i -= 1;
        if unsafe { values.remove_last() } != i { return 3; }
    }
    let result = Box::into_inner(Box::new(unsafe { values.remove_last() }));
    let data = match std::fs::read("input file") {
        Ok(bytes) => bytes,
        Err(_) => return 5,
    };
    let bytes = data.as_slice();
    if unsafe { std::io::write_all(1, bytes.as_ptr(), bytes.len()) } != 0 { return 4; }
    result
}
RT
"$here/macos.sh" --darwin-alloc --unproved "$dir/app/main.rt" "$dir/run"
[[ $(lipo -archs "$dir/run") == arm64 ]]
codesign --verify --strict "$dir/run"
cd "$dir"
check() {
  local expected=$1 result=0
  ./run < stdin > output || result=$?
  [[ $result == "$expected" ]] || { echo "expected $expected, got $result" >&2; exit 1; }
}
: > stdin
check 1
[[ ! -s output ]]
printf '*' > stdin
check 5
[[ ! -s output ]]
: > "input file"
check 42
[[ ! -s output ]]
cat run app/main.rt > "input file"
check 42
cmp "input file" output
result=0
./run < stdin >&- || result=$?
[[ $result == 4 ]]
echo "Darwin arm64 default allocator, Vec growth, Box and binary file I/O passed"
