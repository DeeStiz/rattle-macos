#!/bin/bash
# SPDX-License-Identifier: Apache-2.0
# Exercise the reference front end, ARM64 backend, linker and signed executable.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd -P)
mkdir -p "$here/../../build"
dir=$(mktemp -d "$here/../../build/check-stage0.XXXXXXXX")
trap 'rm -rf "$dir"' EXIT
src="$dir/sample crate"
mkdir -p "$src/sub" "$src/outer"
cat > "$src/main.rt" <<'RT'
mod outer { pub mod math; }
mod sub;
// Exercise an ordinary call and a method resolved from a known trait witness.
trait Step {
    fn apply(x: u8) -> u8;
}
impl Step for u8 {
    fn apply(x: u8) -> u8 { outer::math::combine(x) }
}
fn invoke<T: Step>(x: u8) -> u8 { T::apply(x) }
// Pass two different function pointers through the same call site.
fn apply(f: fn(u8) -> u8, x: u8) -> u8 { f(x) }
fn advance(x: u8) -> u8 { x + 3 }
// Use a second method so loading the first row cannot pass this check.
trait Adjust {
    fn other(&self, x: u8) -> u8;
    fn adjust(&self, x: u8) -> u8;
}
struct A;
struct B;
impl Adjust for A {
    fn other(&self, x: u8) -> u8 { x }
    fn adjust(&self, x: u8) -> u8 { x + 3 }
}
impl Adjust for B {
    fn other(&self, x: u8) -> u8 { x }
    fn adjust(&self, x: u8) -> u8 { x + 7 }
}
fn dispatch(f: &dyn Adjust, x: u8) -> u8 { f.adjust(x) }
fn main() -> u8 {
    let x = apply(invoke::<u8>, apply(advance, sub::seed()));
    dispatch(&B, dispatch(&A, x))
}
RT
echo 'pub fn combine(x: u8) -> u8 { (x << 1) | 1 }' > "$src/outer/math.rt"
echo 'pub fn seed() -> u8 { 20u8 }' > "$src/sub/mod.rt"
"$here/macos.sh" --unproved "$src/main.rt" "$dir/example"
[[ $(lipo -archs "$dir/example") == arm64 ]]
codesign --verify --strict "$dir/example"
result=0
"$dir/example" || result=$?
if [[ $result != 57 ]]; then
  echo "expected exit 57, got $result" >&2
  exit 1
fi
echo "Stage 0 macOS: signed arm64 executable returned 57"
