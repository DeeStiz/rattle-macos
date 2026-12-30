# Rattle for Apple Silicon

This fork of [Anthropic’s Rattle research preview](https://github.com/anthropics/rattle) is bringing the compiler to arm64 macOS. **You can build and run small Rattle programs on a Mac today.** Building the full Rattle compiler on macOS is still in progress.

[Build your first Mac executable](rattle/reference/stage0/README.md#apple-targets) · [Run the bootstrap checks](rattle/reference/stage0/README.md#stage-1-on-an-apple-silicon-mac)

## macOS port status

**100.0% of Stage 1 crates** (76 of 76) are in the [Darwin standard library check](rattle/reference/stage0/check-std-macos.sh) as of [`b2edf0319`](https://github.com/DeeStiz/rattle-macos/commit/b2edf0319) plus the expansion on `apple/darwin-workers`. This counts crates included in one test build. Crates vary in size, and the test exercises selected functions. The percentage measures neither total effort nor proof coverage.

| Area | What works on Apple Silicon | What remains |
| --- | --- | --- |
| [Stage 0](rattle/reference/stage0/README.md#apple-targets) | The reference compiler builds signed arm64 Mach-O executables. Examples include multi-file programs, callbacks and shared trait objects. | The driver requires `--unproved`. AnTT checks the image, while source contracts and the full [Darwin process proof](rattle/compiler/backend/refinement/darwin/README.md) remain open. |
| [Darwin runtime](rattle/reference/stage0/README.md#darwin-runtime-for-stage-0-programs) | Programs can use file descriptors, memory mappings and wait/wake operations. The [allocator check](rattle/reference/stage0/README.md#darwin-programs-with-the-regular-allocator) exercises `Vec` and `Box`. The Darwin check runs a two-thread `pool::Pool::map` through `pthread_create`. | General host services still depend on Linux. |
| [Standard library](rattle/reference/stage0/README.md#darwin-std-and-the-first-compiler-crates) | The test uses `std::darwin::fs`, `limits` and `base` for UTF-8 file I/O and formatting. It checks `encoding` with a compiler configuration and runs one million nested calls through `stack`. | The test uses temporary library copies with scalar replacements. The ARM64 proofs still need to cover the optimized paths. |
| [Compiler data structures](rattle/reference/stage0/README.md#darwin-std-and-the-first-compiler-crates) | The test visits nested MIR bodies, checks preorder traversal, verifies that a memo cell retains its first value, and checks `types::Level` and `types::Table`. | The memo test runs on one thread. Concurrent fills remain untested on macOS. |
| [Stage 1](rattle/reference/stage0/stage1-macos.sh) | Every Stage 1 crate now declares `aarch64-macos`: `stage1-macos.sh --prepare` reports 76 crates with 0 explicit exclusions, and the Darwin check builds all of them. | A full Stage 1 build (`stage1-macos.sh --unproved`) has not yet been run end to end. The full compiler still needs to build and run on macOS. |

**Next up** is a full Stage 1 build on macOS, followed by proof coverage for the optimized paths the check currently avoids with scalar replacements.

<details>
<summary>How to reproduce the crate count</summary>

The check builds `compiler/mir`, `compiler/types`, the `compiler/base/stack/tests:stack_tests` helper, `compiler/backend/abi/ffi/foreign`, `compiler/backend/abi/layout`, `compiler/backend/object`, `compiler/backend/x86/assembler`, `compiler/backend/abi/ffi/adapters`, `compiler/backend/runtime`, `compiler/backend/abi/ffi/hosted`, `compiler/backend/abi/tables/recipes`, `compiler/syntax`, `compiler/traits`, `compiler/resolve`, `compiler/body`, `compiler/typeck`, `compiler/elaborate`, `compiler/engine`, `compiler/interpreter`, `compiler/lower`, `compiler/backend/codegen/baseline`, `compiler/backend/bodies`, `compiler/borrowck`, `compiler/driver`, `compiler/cli` and `compiler/cli/bootstrap`, plus their dependencies. The helper itself is outside Stage 1. Stage 1 builds `compiler/cli/bootstrap` and its dependencies. Both use [the same build definitions](rattle/bootstrap/steps.sh). From the repository root with the [Mac prerequisites](rattle/reference/stage0/README.md#apple-targets) installed, run the following to count the shared crates without compiling anything.

```sh
cd rattle
PATH="$(brew --prefix)/opt/gnu-sed/libexec/gnubin:$PATH" "$(brew --prefix)/opt/bash/bin/bash" <<'BASH'
source bootstrap/steps.sh
awk 'NR == FNR { probe[$1] = 1; next }
     { total++; shared += ($1 in probe) }
     END { printf "%d of %d (%.1f%%)\n", shared, total, 100 * shared / total }' \
  <(crates compiler/mir; crates compiler/types; crates compiler/base/stack/tests:stack_tests; crates compiler/backend/abi/ffi/foreign; crates compiler/backend/abi/layout; crates compiler/backend/object; crates compiler/backend/x86/assembler; crates compiler/backend/abi/ffi/adapters; crates compiler/backend/runtime; crates compiler/backend/abi/ffi/hosted; crates compiler/backend/abi/tables/recipes; crates compiler/syntax; crates compiler/traits; crates compiler/resolve; crates compiler/body; crates compiler/typeck; crates compiler/elaborate; crates compiler/engine; crates compiler/interpreter; crates compiler/lower; crates compiler/backend/codegen/baseline; crates compiler/backend/bodies; crates compiler/borrowck; crates compiler/driver; crates compiler/cli; crates compiler/cli/bootstrap) <(crates compiler/cli/bootstrap)
BASH
```

When the check changes, update its crate root here and refresh the count. To test the actual program, run `reference/stage0/check-std-macos.sh` from `rattle/`.

</details>

## Contributing to the Mac port

Open a pull request against [`DeeStiz/rattle-macos` on `main`](https://github.com/DeeStiz/rattle-macos/pulls). Include the macOS version, commands you ran and their results. The fork owner reviews and merges changes.

See [Contributors](CONTRIBUTORS.md) for the people behind the port and the upstream work it builds on.

## Upstream Rattle research preview

The overview below describes the upstream project and its x86-64 Linux toolchain. Its verification claims do not automatically extend to the Apple port.

> [!WARNING]
> Rattle is not security audited, so it should not be used for deployment or verification of untrusted or malicious code.

Rattle is a Rust-like, dependently-typed language with the following goals:

- **Correctness**: Rattle enables end-to-end verification of general-purpose programs, all the way down to their executable's bytes running on the target processor. It includes memory safety by default but scales up to functional correctness proofs of large systems, and it clearly states its assumptions on its environment.
- **Fast compilation**: Rattle aims for 10x faster debug builds than Rust and fast incremental builds, with less than 100ms from an edit to a binary in incremental mode.
- **Fast binaries**: Rattle is as expressive as Rust and is suitable for low-level systems programming, from OS kernels and drivers to language runtimes to distributed systems. It has a fully verified, self-hosted O3 backend that is competitive with LLVM O3.

We built Rattle to enable the development of high-performance, general-purpose programs with strong correctness guarantees and a relatively small trusted codebase. Our design of Rattle is intended to scale to large codebases and with increasing model intelligence, where smarter models can assist with mechanizing the proofs for increasingly complex implementations. We believe formal verification of programs is a critical technology for enabling the correct and secure development of software when LLMs write most code.

This repository contains several major artifacts:

| Folder | Contents |
|---|---|
| [`rattle/`](rattle/README.md) | The Rattle language: its compiler, program logic, standard library and examples |
| [`antt/`](antt/README.md) | AnTT, the dependent type theory and proof assistant in which contracts and proofs are written |
| [`x86-model/`](x86-model/README.md) | A formal model of x86 processors and Linux processes, in both Lean and AnTT |

## Overview

Rattle functions are annotated with `requires` and `ensures` contracts, which are expressed in AnTT. For example, this accessor of [a `Vec`](rattle/tests/programs/vec/vec/src/lib.rt) has no bounds check, since each caller proves that the index is in bounds.

```rattle
#[total]
pub fn at(&self, index: usize) -> &T
    requires { index < length self.now }
    ensures { specs.IsAt self.now index result.now }
{
    unsafe { &*self.buffer.as_ptr().add(index) }
}
```

Rattle has fully defined formal semantics on its MIR, the compiler's intermediate representation, and a function's contracts are lifted into proof obligations over its MIR. The compiler then lowers MIR into an x86 Linux executable via its verified backends, and each backend has to prove that it preserves the original program's semantics. Because the surface language does not currently have defined semantics, the frontend's compilation of Rattle source to MIR is trusted. 

The compiler itself is [bootstrapped directly from AnTT](rattle/README.md#bootstrapping). See [the threat model](rattle/docs/THREAT_MODEL.md) for more details.

## Demos

### Rattle

- [A verified compiler](rattle/examples/exprc/README.md) from a small expression language to x86 executables. Its specification is just an interpreter, and its theorem is one line: when Linux loads and runs the bytes it emits, they print what the interpreter returns.
- [A verified zlib](rattle/examples/zlib/README.md) that decompresses whole files about 1.5x as fast as libdeflate, the fastest unverified library in our preliminary benchmark. Three implementations meet the same 500-line specification, and even the inline AVX-512 assembly is proved.
- [A verified ray tracer](rattle/examples/ray_tracer/README.md), proved from the physics over real numbers down to floating point, SIMD and threads. Its specification is proven to converge to the rendering equation, and the implementation is competitive with industry ray tracers on millions of shapes (preliminary).

### AnTT

- [Nearly all of Lean's Mathlib](antt/mathlib/README.md), as an AnTT library: over 230,000 theorems, translated and checked.
- [An existing Lean proof of the Generalized Riemann Hypothesis](antt/mathlib/README.md), based on Levent Alpöge's proof with Claude, and translated into 1.4 GB of AnTT proof terms and checked. The same checker that verifies your Rattle programs scales to research mathematics. Note that this proof has not been peer-reviewed yet.

### The formal x86 processor model

- [Linux boots on the model](x86-model/x86-examples/README.md), from reset to a shell on four processors. It can also boot a second Linux inside a virtual machine. The model is executable (in Lean) and complete enough to run a real kernel.
- [Full user-space applications](x86-model/x86-examples/README.md), such as GCC, Python, Java with its JIT, nginx and Doom run. Even Lean runs on the model, where it checks a proof about the model while running on the model.
- [A verified compiler for a small expression language in Lean](x86-model/x86-demo/README.md), the counterpart of the Rattle one, shows how to prove programs against the model.

## Getting Started

- To write Rattle programs, [build the compiler](rattle/README.md#building-from-source) and read [the guide](rattle/docs/GUIDE.md).
- To learn AnTT, read [the primer](antt/docs/primer.md).
- To work with an AI model, give it [the two skills](skills). They follow the Agent Skills format, so you can copy them into your tool's folder of skills.
- To run binaries on the x86 processor model, follow [its build instructions](x86-model/README.md#building) and look at [the demo applications](x86-model/x86-examples/README.md).

## Security considerations

[The threat model](rattle/docs/THREAT_MODEL.md) enumerates the trusted base, and lists known holes. [AnTT's README](antt/README.md#trusted-base) describes the proof checker's trusted base.

- AnTT and Rattle both have known holes, and there may be more. Please do not use either for production use cases.
- Bootstrapping the Rattle toolchain depends on AnTT, which is currently unverified, which then uses the Rust toolchain. Theorems about Rattle's compiler do not strictly carry over to the `rattle` executable since it statically links AnTT and musl.
- Our proofs end at a model of x86 and Linux, whose match with the real ones is tested, not proved. It makes assumptions about its environment, and nothing checks them at run time. For example, it assumes the processor and kernel have no bugs, no debugger is attached, and nobody (including the program itself) writes to its memory through `/proc`. See [the threat model summary](rattle/docs/THREAT_MODEL.md#the-machine) and the full lists of assumptions for [Linux](x86-model/x86-user/docs/CLAIM.md) and [the processor](x86-model/x86/docs/CLAIM.md).
- A check does not defend against hostile build files or forged caches. Do not share AnTT's or Bazel's cache with people or jobs that you do not trust.
- Rattle makes no guarantees for a program that's built without proofs.
- The scripts under `tools` and `tests` folders are for trusted input only.

## Open questions

- **Effects**: Contracts can say which system calls a function makes and whether it may panic or fail to terminate, but each statement has its own mechanism. Can we unify these with an effect system in the surface language?
- **Contract legibility**: How can we make contracts legible to human readers that aren't familiar with AnTT? And how can we design the "pit of success" for adopting formal methods?
- **Proving abort-freedom with stack and heap overflows**: Rattle's semantics model stack and heap overflows but currently don't provide a mechanism to rule them out. How should resource bounds look in contracts and get passed to the optimizing backend?
- **Proving liveness and constant time**: We can prove termination but can't show liveness or security properties around timing or side channels.
- **Proving FFI**: Calls to C take their declared contract as an axiom, and no theorem covers the resulting executable. Is there a way we can easily compose theorems across languages?
- **Rattle for kernel development**: Rattle is ideal for high assurance kernel development but needs a freestanding target, model of the hardware, and assembly stubs that don't conform to the calling convention.
- **More targets**: How should library crates be proven across multiple target architectures and operating systems? The self-hosted compiler targets x86-64 Linux without glibc. The [Apple bootstrap](rattle/README.md#apple-bootstrap) builds and verifies arm64 Mach-O executables and C/Swift exports for macOS and iOS.
- **Scaling verification**: Rattle currently verifies a single userspace Linux process. How can it scale up to theorems for large distributed systems?
- **Incremental adoption**: How can we make it easy to incrementally adopt Rattle within an existing Rust crate graph as well as from other language ecosystems, like JavaScript, the JVM, and .NET?
- **Toolchain and package management**: Rattle currently assumes a monorepo-like setup driven by Bazel and doesn't provide any package registry.

## Acknowledgments

Rattle builds on decades of work from the programming languages community. We owe the most to:

- **Rust**: Rattle's syntax, type system, MIR, and standard library all follow Rust's, and our borrow checker follows Polonius. Our design for pinning comes from withoutboats's articles, especially Pinned Places (withoutboats, 2024).
- **RustBelt and its successors**: Our program logic builds on Iris (Jung et al., JFP 2018), RustBelt (Jung et al., POPL 2018), RustBelt Meets Relaxed Memory (Dang et al., POPL 2020), RustHornBelt (Matsushita et al., PLDI 2022), RefinedRust (Gäher et al., PLDI 2024) and its follow-up (Gäher et al., OOPSLA 2026), and Nola (Matsushita et al., PLDI 2025).
- **Semantics**: MIR's semantics draw on MiniRust, Miri (Jung et al., POPL 2026), Interaction Trees (Xia et al., POPL 2020), Choice Trees (Chappe et al., POPL 2023), and VIP (Lepigre et al., POPL 2022).
- **Termination and deadlock freedom**: We follow Deadlock-Free Channels and Locks (Leino et al., ESOP 2010), Modular Termination Verification (Jacobs et al., ECOOP 2015), and Ghost Signals (Reinhard et al., CAV 2021).
- **Verified compilation**: Our backend's proofs follow the papers on CompCert (Leroy, CACM 2009) and Concurrent CompCert (Cuellar et al., Princeton TR 2020), along with Sequential Reasoning for Optimizing Compilers under Weak Memory Concurrency (Cho et al., PLDI 2022).
- **Compilers and runtimes**: We take our approach to generics from Swift, many optimizations from LLVM, our compiler's data-oriented design from Zig, and our allocator's design from Mimalloc (Leijen et al., APLAS 2019).
- **Type theory**: AnTT implements Cartesian cubical type theory (Angiuli et al., MSCS 2021) with higher inductive types (Cavallo et al., POPL 2019). It draws on cooltt, redtt, Agda, and András Kovács's cctt and smalltt, and its libraries follow Lean and Mathlib.
- **Processor and memory modeling**: We implement a standard non-deterministic operational semantics that describe x86 processors. The instruction semantics are based on the Intel and AMD manuals, as well as on synthesis of observed experimental data, similar to Stratified Synthesis (Heule et al., PLDI 2016). We implement an x86-TSO memory model (Sewell et al., CACM 2010).

See [Rattle's related work](rattle/RELATED_WORK.md), [AnTT's sources](antt/docs/sources.md), and [the notices](NOTICE) for the full lists.

## License

Copyright 2026 Anthropic PBC

The code is under the [Apache License 2.0](LICENSE), except where a folder's `NOTICE` or license file says otherwise. [`NOTICE`](NOTICE) lists the notices for the work of others.
