# Lastre — agent instructions

macOS menu bar app (SwiftUI): system monitor, cleanup of simulators, DerivedData, Android, package caches, build folders and worktrees, and Claude subscription usage.

- **Read `docs/DESIGN.md` before touching the UI.** It is the spec: platform, structure, section order, colors, typography, copy and behavior.
- Tasks live in nudo (`nudo ls --json` from this folder). Each one says which data to read and where from; the look comes from `docs/DESIGN.md`.
- Cleanup paths and commands: for Simulators, DerivedData and Worktrees, `~/kDrive/System/Tools/dev-disk-cleanup/dev-disk-cleanup.sh` is the source of truth (read it, don't modify it). For every other category it is "Categories specified here" in `docs/DESIGN.md`: a new category is specified there before it is implemented.
- Build: `swift build`; packaged app: `scripts/bundle.sh` → `build/Lastre.app`.
- Release: a `v*` tag runs `.github/workflows/release.yml`, which builds the Homebrew bottle (`scripts/bottle.sh`) on the oldest supported macOS, checks it installs (`scripts/check-install.sh`) and only then updates the formula in `xleon/homebrew-tap`. Raising the minimum macOS also means changing `Package.swift`, `scripts/bundle.sh`, the workflow's runner, the formula, the README and `docs/DESIGN.md`.
- Every deletion goes through a confirmation dialog. Never delete booted simulators, data of running Android emulators, worktrees with uncommitted changes, or anything outside the script's paths, the paths in `docs/DESIGN.md` and the repositories folder the user picks in Settings. Worktrees: only with `git worktree remove`.
- Types that read metrics or scan the disk don't depend on SwiftUI and have tests (`swift test`).
- Reducers and dependency clients live in `LastreFeatures` and are tested with `TestStore`.
- Localized text in the app target uses `bundle: .lastre`, never `.module`: the accessor SwiftPM generates on Xcode 26 can't find the resources in a Homebrew install and crashes the app. CI checks it.
- The UI is localized into nudo's languages (en, es, de, fr, ja, pt-BR, ru, zh-Hans) and follows the user's system language; see "Copy" in `docs/DESIGN.md`.

## Language

- Everything that goes to GitHub is in English: code, comments, commits, branch names, issues, PRs, PR comments and reviews, and the docs in this repo.
- nudo tasks (titles, notes and comments) stay in Spanish. When a task's content goes to GitHub (an issue, a PR description, a plan or a comment), translate it into English first; never paste the Spanish text.
