# Working with this repository

Rattle is a Rust-like language whose contracts and proofs are written in AnTT, a proof assistant. Neither is Rust, Lean or Agda, so read the matching skill before you write any.

| To write | Read |
|---|---|
| Rattle code, contracts or proofs (`.rt` files, `specs/`, `proofs/`) | [skills/rattle/SKILL.md](skills/rattle/SKILL.md), then the one below |
| AnTT definitions or proofs (`.antt` files) | [skills/antt/SKILL.md](skills/antt/SKILL.md) |

The compiler has to be [built from source](rattle/README.md#building-from-source) first, which takes hours. Check for `rattle/build/rattle` before you start that.

## Apple Silicon fork

Before starting port work and again before opening a PR, fetch `origin` and `upstream` (anthropics/rattle). Compare the task branch with upstream main and the Apple port in [PR #3](https://github.com/anthropics/rattle/pull/3). Use `git fetch upstream refs/pull/3/head` and `git log --oneline HEAD..FETCH_HEAD` to include work that has not landed on main. Search upstream PRs for the specific feature as well. Integrate applicable commits on the task branch before implementing missing pieces. Check overlapping changes and rerun affected tests after integration.

## Before merging each fork PR

Check the proposed result against the latest `origin/main` before opening a PR and again before merging. Include any needed documentation changes in the same PR.

- Update [README.md](README.md#macos-port-status) when the port’s capabilities, limitations, or next milestones change. Base claims on the checks run for the PR. Exclude work still pending in other branches.
- Verify the README counting command uses the same crate roots as [the Darwin std check](rattle/reference/stage0/check-std-macos.sh) and [Stage 1](rattle/reference/stage0/stage1-macos.sh). Run it and keep the shared count, total, percentage to one decimal place, and source revision in sync. Label the percentage as the share of Stage 1 crates included in the check.
- Check [CONTRIBUTORS.md](CONTRIBUTORS.md) against PR authors, co-authors, and incorporated upstream work. Add missing credits or update existing entries with the contribution and a public PR or commit link. Preserve prior attribution.

Record the count and any status or credit changes in the PR description. If nothing changed, say so there and leave the files untouched. After merging, verify both files on `origin/main`.
