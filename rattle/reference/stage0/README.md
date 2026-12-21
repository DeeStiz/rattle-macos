# Compiling from source with AnTT

`stage0.sh` compiles Rattle source with AnTT, Bash and the GNU utilities. It builds an x86-64 Linux executable by default. The grammar's spec parses, the reference resolves, types and elaborates, the typed body's spec lowers to MIR, and [the backend](../../bootstrap/README.md) writes the machine code.

```sh
cat > crates <<END
core library/core/src/lib.rt
os library/os/src/lib.rt
access library/access/src/lib.rt os
heap library/heap/src/lib.rt os
global library/global/src/lib.rt
alloc library/alloc/src/lib.rt global
std library/std/src/lib.rt os access heap global alloc
app app/main.rt std
END
reference/stage0/stage0.sh --unproved crates ./app
```

Each line of `crates` has a crate's name, its root file relative to that list, and the earlier crates that it uses. The first is `core`. The last has `main`, which returns a `u8` or an `ExitCode`.

`core` alone takes a few minutes, and the compiler about two hours on 12 cores. Resolving `std`'s names takes 17 GB, whatever `JOB_MEMORY` is.

| Variable | Meaning | Default |
|---|---|---|
| `JOBS` | How many copies of AnTT run at once | 8 |
| `JOB_MEMORY` | How many GiB each may take. A batch that needs more is run again, with fewer jobs. | 4 |
| `MAX_TYPE_DEPTH`, `SEARCH_DEPTH`, `MAX_MACRO_DEPTH` | The limits, as the compiler's options of those names give them | The compiler's |
| `SKIPPED`, `UNCOMPILED` | Files that list the items which may be skipped, but for functions' bodies, and the functions which may be left uncompiled | Any may |
| `WORK` | A folder for the steps' results. A run goes on from what is there, so empty it when the source changes. | A new one |

## Apple targets

On an Apple silicon Mac with Xcode, install the command-line dependencies with
`brew install bash coreutils gnu-sed findutils` and build AnTT once.
From `rattle/`, compile a crate with the Mac driver.

```sh
(cd ../antt && cargo build --locked --release -p antt)
mkdir -p build/demo
echo 'fn main() -> u8 { 37u8 }' > build/demo/main.rt
reference/stage0/macos.sh --unproved build/demo/main.rt build/demo-app
build/demo-app
echo "$?"  # 37
```

The driver uses Apple core and reads every `.rt` file under the root file’s
directory. Keep each crate in a separate directory. A child module can live
in `child.rt` or `child/mod.rt`. Supplying both is an error. The driver
sets up the GNU tools for this process, uses two jobs by default, and discards
intermediate modules on exit. Set `ANTT` to an absolute executable path
to reuse an existing build. Run `reference/stage0/check-macos.sh` to
compile and launch a nested crate and check its architecture and signature.
The example passes two functions through the same callback, including a
generic function instantiated at `u8`. It passes the result (47) through
the second method of two different `&dyn Adjust` implementations at the
same call site. The expected exit code is 57.

Apple core supports shared trait objects (`&dyn Trait`) for methods without
method-level generic arguments. A shared reference carries a data pointer
and a witness table pointer. Method and component-table entries in the
signed image are offsets from the start of their table. The ARM64 backend
resolves the selected descriptor at the call site.

The front end requires `--unproved` because it does not prove source contracts.
The signed-image proof still runs. This driver builds Stage 0 examples.
The full compiler bootstrap in `bootstrap/steps.sh` still uses Linux musl,
and `compiler/cli/bootstrap/src/main.rt` targets x86-64 Linux.

### Stage 1 on an Apple Silicon Mac

Run these commands from `rattle/` with the same tools as the Stage 0 Mac
driver. Each check covers a different part of the bootstrap.

```sh
reference/stage0/stage1-macos.sh --prepare
reference/stage0/check-stage1-macos.sh
reference/stage0/check-core-macos.sh
```

Preparation uses the native AnTT executable to generate the table listings
and the bootstrap scripts to hash the logic and compiler sources. It writes
the ordered Stage 1 manifest (`crates`) and a report of explicit single-line
target exclusions (`excluded`) in a fresh `build/stage1-macos/run.*` folder.
Run this in a checkout path without whitespace. Generated compiler sources
under `build/compiler` are shared with the Linux bootstrap. Run one source
generation at a time per checkout.

The host check compiles the compiler linker's `align.rt` in isolation with
Apple core. It passes a path through argv, opens and reads the file, closes
the descriptor and computes padding from the byte read. It also checks
missing arguments, missing files and EOF. The longer core check uses all of
`library/core/src` and the existing bootstrap skip policy. It calls two
trait implementations through a shared reference and requires zero stubs.
Both checks run signed arm64 executables. Stage 0 leaves source contracts
unproved and checks the image proof.

`reference/stage0/stage1-macos.sh --unproved` requests a compiler build.
It stops before translating the graph if a root explicitly excludes macOS.
An empty report alone cannot establish compatibility. The reference frontend
still enforces target declarations, and the standard library and compiler
still depend on Linux interfaces. The host CPU and the architecture of code
emitted by the resulting compiler are separate choices.

### Darwin programs with the regular allocator

From `rattle/` on Apple Silicon, run

```sh
reference/stage0/macos.sh --darwin-alloc --unproved app/main.rt build/app-bin
reference/stage0/check-alloc-macos.sh
```

The driver builds the regular `core`, `os`, `access`, `heap`, `global` and
`alloc` crates and a Darwin subset of `std`. An app that depends on this
`std` gets `Vec` and `Box` from its prelude. Stage 0 invokes the regular
`std::default_allocator!` macro from `library/std/src/alloc.rt` when the app
has no custom allocator. This connects the four `global` operations to
`heap::Heap`, including reallocation when a vector grows.

`std::fs::read(path: &str)` returns `Result<Vec<u8>, isize>`. Paths need
no trailing NUL. An embedded NUL returns -22 (EINVAL). Read and close
errors are negative Darwin errno values. The streaming `std::fs::copy_to`
and raw descriptor functions from the smaller runtime are available too.

The check grows a vector from one to 33 bytes, verifies the contents while
removing elements, and moves the remaining byte through a box. It checks
EOF, missing and empty files, a closed output and a binary file larger than the read
buffer. It requires a signed arm64 image, the existing bootstrap skip list
and zero uncompiled functions. Source contracts remain unproved.

### Darwin std and the first compiler crates

Run `reference/stage0/check-std-macos.sh` on Apple Silicon. The script
builds `compiler/mir`, `compiler/base/memo`, `compiler/base/walk` and the stack test
helper with their dependencies from the Stage 1 Bazel
labels, then links a test program. The program passes a UTF-8 byte count
through `limits::CompilationConfig` and a `VecDeque<base::Span>`, formats
the length with `format!`, appends text to a `String` and writes the result.
The driver checks the image proof, signature, architecture and empty stub list
before running. Stage 0 leaves Rattle source contracts unproved.

The program also pushes and pops 1,024 numbered frames, then calls the
existing stack test machine through one million nested calls. It serializes
a compiler configuration, checks the little-endian bytes and round-trips
the checksummed file in memory. A changed byte must produce `BadChecksum`
and a truncated payload must produce `UnexpectedEnd`. Exit codes 6 and 7
identify failures in the stack and encoding checks respectively.

The MIR check builds an outer block with a loop inside, followed by a
second loop. It checks the traversal tags as the cursor enters the block
and returns to the outer body. The memo check fills an empty cell twice
on one thread and verifies that the first value survives. The preorder
check visits two levels of children and verifies sibling order and
exhaustion. Failures return 8 for MIR, 9 for memo and 10 for preorder.

The script copies core and std into a fresh `build/std-probe.*` directory.
`darwin-scalar.patch` selects scalar code for byte search, comparison,
integer reads and writes, UTF-8 validation and character counting. The ARM64
proof does not yet cover the SIMD, transmute and bulk comparison operations
used by those fast paths. The patch applies only to this copy.

Use `std::darwin::fs::{read, read_to_string, write}` for Darwin files in this
configuration. Errors are negative Darwin errno values, including -92 for
invalid UTF-8. The test covers creation, truncation, a directory as the
output path, a missing input and malformed UTF-8. The ordinary `std::fs`
and other Linux host services remain unsuitable for general Darwin use.
The full Stage 1 driver still uses its original library roots.

### Darwin runtime for Stage 0 programs

From `rattle/`, use the Mac driver with the optional bootstrap libraries.

```sh
reference/stage0/macos.sh --darwin-runtime --unproved app/main.rt build/app-bin
reference/stage0/check-darwin.sh
```

The first command expects your own source file. The second builds its own
fixture and checks the signature, architecture, wait and wake calls, page
alignment, zero filling and byte-for-byte streaming across a page boundary.
It also exercises EOF, a missing path and a failed write.

The driver assembles three small crate roots alongside Apple core. It leaves
the Stage 1 manifest and the Linux build unchanged.

* `os` uses the shared OS intrinsics and Darwin descriptors. `open_read` takes
  a NUL-terminated path and sets Darwin's close-on-exec flag. Wait may return
  spuriously. The bootstrap runtime still refuses thread creation.
* `heap::allocate(size, align)` uses the shared heap mapping module. Each
  allocation owns a separate mapping. Zero sizes, invalid alignments and
  alignments above 16 KiB return null. Pass the original size and alignment
  to `heap::deallocate` once, only for a successful allocation.
* `std::fs::copy_to(path, output, buffer, size)` streams through a nonempty
  caller-owned buffer. It closes its input and leaves the output open.
  `std::io::read` and `std::io::write_all` retry interruptions. Errors are
  negative errno values. These are unsafe pointer APIs for bootstrap code.

The Darwin check reads through a heap pointer after casting it to `usize`
and back. On the same mapping it tests both outcomes of compare-and-exchange,
an 8-bit fetch-add that wraps from 255 to 1, and the old value returned by
swap. It checks `AtomicActions.antt` and its dependencies without the AnTT cache.

`Control.antt` dispatches atomic loads, stores, swaps, compare-and-exchange
and wrapping fetch-add to statement proofs for 1, 2, 4 and 8 byte operations.
They relate register setup, synchronization, shared memory and result
writeback to MIR. A failed comparison returns the old value and leaves the
bytes unchanged. This path does not cover fetch-sub or standalone fences.

Run `reference/stage0/check-core-macos.sh --heap` to exercise the regular
core, os, access and heap crates together. The probe acquires a lock, checks
that a second attempt fails, releases it, allocates 64 bytes with 16-byte
alignment, writes and reads a byte, and frees the allocation. It requires
zero stubs, a checked image, a valid arm64 signature and exit code 42.
The proof covers repeated arrays, type sizes and enum tags. For a reachable
`user_abort`, `Control.antt` checks the link to the panic routine and proves
the ARM64 branch reaches it. The successful run does not trigger a panic.
As with the core check, Stage 0 uses the bootstrap skip list and leaves source
contracts unproved. The regular `std` crate still uses Linux services.

### Manual manifests and cross-compilation

Use `--target macos`, `--target ios` or `--target ios-simulator` for arm64. On macOS, put Bash 5, GNU coreutils, GNU sed and GNU findutils on `PATH` before the system tools. Set `ANTT` to the absolute path of the release binary. From `rattle/`, run

```sh
mkdir -p build/example
cat > build/example/main.rt <<'END'
fn plus(x: u8) -> u8 { x + 3 }
fn main() -> u8 { plus(34) }
END
printf 'core ../../bootstrap/apple/core.rt\napp main.rt core\n' > build/example/crates
reference/stage0/stage0.sh --unproved --target macos build/example/crates build/example/plus
build/example/plus
echo "$?"  # 37
```

The example uses [Apple core](../../bootstrap/apple/core.rt). The full standard library still targets Linux. If a crate declares `#![targets(...)]`, use `"aarch64-macos"` for macOS and `"aarch64-ios"` for both iOS destinations. Each Apple target uses its own folder under `WORK`.

To try the argument example, replace `build/example/main.rt` and rebuild with a fresh `WORK` directory. Since `envp` follows `argv`, the code checks for 24 bytes before reading `argv[1]`. That leaves room for two pointers and the null terminator on arm64.

```rust
#![targets("aarch64-macos", "aarch64-ios")]
use core::intrinsics::{addr, retype};
use core::ptr::NonNull;

fn main() -> u8 {
    unsafe {
        let bounds: *const [NonNull<u8>; 6] = retype(core::operations::inputs());
        let argv: *const [*const u8; 2] = retype((*bounds)[3]);
        let envp: *const u8 = retype((*bounds)[4]);
        if addr(envp) < addr(argv) + 24 { return 7; }
        let arg = (*argv)[1];
        let byte = *arg;
        if byte == 0 { 8 } else if core::darwin::write(1, arg, 1) == 1 { byte } else { 9 }
    }
}
```

With `Z` as the first argument, the program prints `Z` and exits with status 90. A missing argument returns 7, an empty one returns 8, and a failed write returns 9.

`write` and `close` return `-errno` on failure. Test for a negative result so the same code also handles the `-1` returned by `bootstrap/apple/build.sh`.

Rattle links the Mach-O file and `codesign` signs it ad hoc. Running on an iPhone requires a provisioned app and a developer signature. AnTT checks the function proof and the file layout before and after signing. The [proof scope](../../compiler/backend/refinement/darwin/README.md#what-is-proved) explains the assumptions. The front end still requires `--unproved`.

## Limits

A function, constant or static that the reference refuses is skipped with a note, and is an error only if the program needs it. The program has every static that isn't skipped, so it needs all that those name. So is a function, or any item outside the dialect, whose header is refused. So is an impl, but a function that calls through that overflows as it starts. A look-up passes over a refused header, which can be wrong code with only that note, so give `SKIPPED` where it matters.

A function with over 500 variables isn't checked after elaboration, so a bug of the reference that is an error in a short function can be wrong code in a long one.

Lowering's time and memory grow with the square of a function's length, and elaboration's with the product of a guarded pattern's alternatives. In a generic function, a constant array is built again each time that it is indexed.

It is only for programs that the compiler accepts and that don't panic. It checks no borrows, contracts, impl headers, exhaustiveness, `Send` or `Sync`, and an operator that overflows has no defined result, even in the Rust dialect. `bootstrap/README.md` lists what the backend leaves out.
