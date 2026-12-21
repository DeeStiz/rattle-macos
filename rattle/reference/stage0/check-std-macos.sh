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
  declare -A staged=()
  for crate in $(crates compiler/mir) $(crates compiler/base/memo) $(crates compiler/base/walk) $(crates compiler/base/stack/tests:stack_tests); do
    if [[ -n ${staged[$crate]:-} ]]; then continue; fi
    staged[$crate]=yes
    module=$(name "$crate")
    if [[ $module == stack_tests ]]; then
      # Stage 0 has no cfg(test). Keep the counter, omit its test harness.
      mkdir "$dir/stack_tests"
      sed '/^#\[cfg(test)\]$/{N;s/^#\[cfg(test)\]\nmod tests;$//;}' \
        "$(root "$crate")" > "$dir/stack_tests/lib.rt"
    elif [[ $module != std && $module != core ]]; then
      ln -s "$PWD/$(dirname "$(root "$crate")")" "$dir/$module"
    fi
    printf '%s %s/lib.rt' "$module" "$module"
    for dep in $(dependencies "$crate"); do printf ' %s' "$(name "$dep")"; done
    printf '\n'
  done
  echo 'app app/main.rt core std limits base encoding stack stack_tests mir memo walk'
) > "$dir/crates"
cat > "$dir/app/main.rt" <<'RT'
use std::collections::VecDeque;
use std::darwin::fs;
fn mir_checks() -> bool {
    // Visit a nested loop, then resume at the next statement in the outer body.
    let mut empty = mir::BodyBuf::new();
    let mut inner = mir::BodyBuf::new();
    inner.push_loop(&mut empty);
    let mut outer = mir::BodyBuf::new();
    outer.push_block(&mut inner);
    outer.push_loop(&mut empty);
    let mut cursor = mir::Preorder::new(outer.as_body(), 0u32);
    match cursor.next() {
        Some((mir::Statement::Block(body), 0)) => cursor.enter_body(body, 1),
        _ => return false,
    }
    match cursor.next() {
        Some((mir::Statement::Loop(body), 1)) => if !body.is_empty() { return false; },
        _ => return false,
    }
    match cursor.next() {
        Some((mir::Statement::Loop(body), 0)) => if !body.is_empty() { return false; },
        _ => return false,
    }
    cursor.next().is_none()
}

#[derive(Drop)]
struct Candidate {
    number: u32,
}

impl memo::Suits<u32> for Candidate {
    ghost suits = { λ limit it. it.number ≤ limit };
}

fn memo_checks() -> bool {
    let limit = 64u32;
    let cell: memo::Memo<u32, Candidate> = memo::Memo::new(&limit);
    if cell.get().is_some() { return false; }
    if cell.fill(Candidate { number: 42 }).number != 42 { return false; }
    if cell.fill(Candidate { number: 17 }).number != 42 { return false; }
    match cell.get() {
        Some(first) => first.number == 42,
        None => false,
    }
}

fn walk_checks() -> bool {
    let mut nodes = walk::Preorder::new(0u32);
    if nodes.next() != Some(0) { return false; }
    nodes.enter(&[1u32, 4]);
    if nodes.next() != Some(1) { return false; }
    nodes.enter(&[2u32, 3]);
    nodes.next() == Some(2) && nodes.next() == Some(3)
        && nodes.next() == Some(4) && nodes.next().is_none()
}

fn stack_checks() -> bool {
    // Force growth past the inline frame and the first heap reservation.
    let mut frames = stack::Stack::new();
    let mut n = 0u32;
    while n < 1024 {
        frames.push(n);
        n += 1;
    }
    while n > 0 {
        n -= 1;
        match frames.pop() {
            Some(value) => if value != n { return false; },
            None => return false,
        }
    }
    if !frames.is_empty() { return false; }
    let mut seen = false;
    if stack_tests::count(1_000_000, &mut seen) != 1_000_000 || !seen { return false; }

    true
}

fn encoding_checks() -> bool {
    let config = limits::CompilationConfig::new(0x0102_0304);
    let mut file = encoding::to_bytes(&config);
    if file.len() != 12 || file[0] != 4 || file[1] != 3 || file[2] != 2 || file[3] != 1 {
        return false;
    }
    match encoding::from_bytes::<limits::CompilationConfig>(file.as_slice()) {
        Ok(decoded) => if decoded.max_type_depth() != config.max_type_depth() { return false; },
        Err(_) => return false,
    }
    file[0] = 6;
    match encoding::from_bytes::<limits::CompilationConfig>(file.as_slice()) {
        Err(error) => if error.kind() != encoding::DecodeErrorKind::BadChecksum { return false; },
        Ok(_) => return false,
    }
    let short = [5u8, 0, 0];
    match encoding::from_payload::<limits::CompilationConfig>(&short) {
        Err(error) => error.kind() == encoding::DecodeErrorKind::UnexpectedEnd,
        Ok(_) => false,
    }
}


fn main() -> u8 {
    let text = match fs::read_to_string("source") {
        Ok(text) => text,
        Err(code) => if code == -92 { return 5; } else { return 1; },
    };
    let config = limits::CompilationConfig::new(text.len() as u32);
    if !stack_checks() { return 6; }
    if !encoding_checks() { return 7; }
    if !mir_checks() { return 8; }
    if !memo_checks() { return 9; }
    if !walk_checks() { return 10; }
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
echo "Darwin std, encoding, stack, MIR, memo and walk checks passed"
