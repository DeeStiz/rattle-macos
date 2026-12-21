# Working with this repository

Rattle is a Rust-like language whose contracts and proofs are written in AnTT, a proof assistant. Neither is Rust, Lean or Agda, so read the matching skill before you write any.

| To write | Read |
|---|---|
| Rattle code, contracts or proofs (`.rt` files, `specs/`, `proofs/`) | [skills/rattle/SKILL.md](skills/rattle/SKILL.md), then the one below |
| AnTT definitions or proofs (`.antt` files) | [skills/antt/SKILL.md](skills/antt/SKILL.md) |

The compiler has to be [built from source](rattle/README.md#building-from-source) first, which takes hours. Check for `rattle/build/rattle` before you start that.

## Apple Silicon fork

Before starting port work and again before opening a PR, fetch `origin` and `upstream` (anthropics/rattle). Compare the task branch with upstream main and the Apple port in [PR #3](https://github.com/anthropics/rattle/pull/3). Use `git fetch upstream refs/pull/3/head` and `git log --oneline HEAD..FETCH_HEAD` to include work that has not landed on main. Search upstream PRs for the specific feature as well. Integrate applicable commits on the task branch before implementing missing pieces. Check overlapping changes and rerun affected tests after integration.
