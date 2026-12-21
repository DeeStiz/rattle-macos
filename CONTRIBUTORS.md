# Contributors to Rattle for Apple Silicon

[Anthropic PBC and the Rattle team](https://github.com/anthropics/rattle) created Rattle, AnTT and the x86 model. See the [upstream acknowledgments](README.md#acknowledgments) for the research and projects behind them.

## Fork maintainer

[Derek (@DeeStiz)](https://github.com/DeeStiz) maintains this fork. He integrated the Apple Silicon port, extended dispatch and memory proofs, and added Darwin checks for the allocator, standard library and compiler crates. The [encoding and stack checks](https://github.com/DeeStiz/rattle-macos/commit/f2dc708f2f295fd7e891d48462953b04ec52f2f6) cover compiler file serialization and heap-backed recursion. He also added [native MIR, memo and walk checks](https://github.com/DeeStiz/rattle-macos/commit/380ea295e572a58f4df6a198865b2b86cfbf316f).

## Upstream work used by this fork

The [initial macOS port](https://github.com/DeeStiz/rattle-macos/pull/1) incorporated work from these pull requests against Anthropic’s repository.

| Contributor | Contribution |
| --- | --- |
| [@eugenebokhan](https://github.com/eugenebokhan) | [Stage 0 arm64 executables for macOS and iOS](https://github.com/anthropics/rattle/pull/3) |
| [@kimjooyoon](https://github.com/kimjooyoon) | [macOS build ID support for the AnTT cache](https://github.com/anthropics/rattle/pull/83) |
| [@Kilbex](https://github.com/Kilbex) | [Platform portability fixes for nine AnTT tests](https://github.com/anthropics/rattle/pull/134) |
| [@ibrahimafridi7](https://github.com/ibrahimafridi7) | [Reference compiler checks for allocator intrinsics](https://github.com/anthropics/rattle/pull/1428) |

To contribute, see [Contributing to the Mac port](README.md#contributing-to-the-mac-port).

## License and notices

This fork uses the same [Apache License 2.0](LICENSE) as upstream. Individual directories may specify different terms. See [NOTICE](NOTICE) for Anthropic’s copyright notice and links to third-party notices.
