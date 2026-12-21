#!/bin/bash
# SPDX-License-Identifier: Apache-2.0
set -euo pipefail
source "$(dirname "$0")/macos-env.sh"
if (( BASH_VERSINFO[0] < 5 )); then exec bash "$0" "$@"; fi
cd "$here/../.."
mkdir -p build
dir=$(mktemp -d "$PWD/build/std-probe.XXXXXXXX")
trap 'rm -rf "$dir"' EXIT
echo "Darwin std inputs: $dir"
mkdir -p "$dir/app"
# Select scalar paths until the ARM64 proof covers SIMD, transmute and bulk comparisons.
cp -RL library/core/src "$dir/core"
patch -s -F 0 -d "$dir/core" -p1 < "$here/darwin-scalar.patch"
cp -RL library/std/src "$dir/std"
echo 'pub mod darwin;' >> "$dir/std/lib.rt"
d=library/std/darwin
mkdir -p "$dir/std/darwin/fs"
cp "$d/extended.rt" "$dir/std/darwin.rt"
cp "$d/host.rt" "$d/fs.rt" "$d/src/io.rt" "$dir/std/darwin/"
cp "$d/src/fs.rt" "$dir/std/darwin/fs/stream.rt"
cp "$d/text.rt" "$dir/std/darwin/fs/"
echo 'mod text; pub use text::read_to_string;' >> "$dir/std/darwin/fs.rt"
# Obtain the dependency closure from the same Bazel labels as Stage 1.
(
  source bootstrap/steps.sh
  for crate in $(crates compiler/base); do
    module=$(name "$crate")
    if [[ $module != std && $module != core ]]; then
      ln -s "$PWD/$(dirname "$(root "$crate")")" "$dir/$module"
    fi
    printf '%s %s/lib.rt' "$module" "$module"
    for dep in $(dependencies "$crate"); do printf ' %s' "$(name "$dep")"; done
    printf '\n'
  done
  echo 'app app/main.rt core std limits base'
) > "$dir/crates"
cat > "$dir/app/main.rt" <<'RT'
use std::collections::VecDeque;
use std::darwin::fs;

fn main() -> u8 {
    let text = match fs::read_to_string("source") {
        Ok(text) => text,
        Err(code) => if code == -92 { return 5; } else { return 1; },
    };
    let config = limits::CompilationConfig::new(text.len() as u32);
    let mut queue = VecDeque::new();
    queue.push_back(base::Span::new(0, config.max_type_depth()));
    let span = match queue.pop_front() {
        Some(value) => value,
        None => return 2,
    };
    let mut report = format!("{} bytes", span.len());
    report.push_str(": ");
    report.push_str(text.as_str());
    if report.as_str() != "5 bytes: café" { return 3; }
    match fs::write("output", report.as_bytes()) {
        Err(_) => return 4,
        Ok(()) => (),
    }
    42
}
RT
: > "$dir/empty"
WORK="$dir/work" SKIPPED="$PWD/bootstrap/skipped" UNCOMPILED="$dir/empty" JOBS=${JOBS:-2} \
  bash "$here/stage0.sh" --unproved --target macos "$dir/crates" "$dir/run"
cd "$dir"
test -f work/macos/stubs
test ! -s work/macos/stubs
test "$(lipo -archs run)" = arm64
codesign --verify --strict run
check_status() {
  local result=0
  ./run || result=$?
  if [[ $result != "$1" ]]; then
    echo "Darwin std probe returned $result, expected $1" >&2
    exit 1
  fi
}
check_status 1  # missing source
printf '\377' > source
check_status 5  # malformed UTF-8
printf 'café' > source
check_status 42
printf '5 bytes: café' | cmp - output
printf 'this must be truncated' > output
check_status 42
printf '5 bytes: café' | cmp - output
mkdir blocked
cp source blocked/
mkdir blocked/output
(cd blocked && ln -s ../run run && check_status 4)
echo "Darwin std and compiler checks passed"
