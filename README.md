# Lastre

A macOS menu bar app for developers: a system monitor, a cleaner for the dead weight that piles up while building apps, and your AI subscription usage (Claude and Codex), all in one popover.

![Lastre: the popover and its expanded sections](docs/images/overview.png)

## What it shows

- **System**: CPU (with per-core bars), GPU, memory pressure, network, Wi-Fi signal, storage, disk activity, battery, thermal state, top apps by CPU and memory, and power and temperatures where they can be read.
- **Development cleanup**: iOS simulators, Xcode DerivedData and caches, Android emulator, SDK and Gradle files, package manager caches (uv, npm, Homebrew, Pub, Bun, Cargo), build folders, and git worktrees, with how much space each one takes and how much can be freed safely. Nothing is deleted without a confirmation dialog, and booted simulators and worktrees with uncommitted changes are never touched.
- **Claude**: usage of the current 5-hour session and of the week, with when each one resets. Needs Claude Code installed and signed in with a Claude subscription: Lastre runs `claude -p /usage` while the popover is open and never reads your credentials.
- **Codex**: the rate limits of your ChatGPT plan (5-hour and weekly on paid plans, 30 days on the free one), with when each one resets. Needs the Codex CLI installed and signed in with ChatGPT: Lastre asks `codex app-server` for them, reads no credentials and spends no quota. Hidden with an API key or without the CLI.

Every section can be hidden: choose which ones show in Settings.

## Requirements

- macOS 15 Sequoia or later.
- A Mac with Apple silicon.

## Install

With [Homebrew](https://brew.sh):

```sh
brew install xleon/tap/lastre
```

Homebrew downloads the app already built, so you don't need Xcode. It doesn't quarantine what a formula installs, so Gatekeeper has nothing to block and no Developer ID is involved.

The app lands in `$(brew --prefix)/opt/lastre/Lastre.app`. Then:

```sh
brew services start lastre    # open it now and at every login
open "$(brew --prefix)/opt/lastre/Lastre.app"    # or just open it once
```

The first time it runs, Lastre adds `~/Applications/Lastre.app`, a small launcher that opens it through its stable `opt` path, so Spotlight and Launchpad find it and it keeps working after upgrades. Turn it off in Settings ("Show in Spotlight and Launchpad"), or make it by hand with `lastre-launcher`. Don't use a Finder alias instead: it records the versioned folder that `brew upgrade` deletes, and older macOS versions show it in Spotlight as a document. If you made one before, remove it with `rm /Applications/Lastre.app`.

## Update

```sh
brew update
brew upgrade lastre
brew services restart lastre    # if you open it with brew services
```

Lastre keeps running the old version until it restarts. If you don't use `brew services`, quit it and open it again.

## Uninstall

```sh
brew services stop lastre    # stop opening it at login
lastre-launcher --remove     # remove the launcher; run it before uninstalling
brew uninstall lastre
```

## Build from source

Requires Xcode 26 or later (Swift 6.2): the Command Line Tools alone lack the SwiftUI macro plugins and the string catalog compiler. `brew install --build-from-source xleon/tap/lastre` builds it through Homebrew.

```sh
git clone https://github.com/xleon/Lastre.git
cd Lastre
swift build          # build
swift test           # run the tests
scripts/bundle.sh    # package build/Lastre.app (--version X.Y.Z and --output DIR are optional)
scripts/run.sh       # package, relaunch and open the app (arguments are passed through)
```

To try another language, pass it through `run.sh`: `scripts/run.sh -AppleLanguages '(de)'`.

## Settings

Open it with the gear button at the top of the popover:

- **Sections**: show or hide each one, so the popover only has what you use.
- **General**: the language, the CPU percentage in the menu bar and, in a Homebrew install, the launcher for Spotlight and Launchpad.
- **Sampling interval**: 1, 2 or 5 seconds.
- **Repositories folder**: where you keep your git repositories, used to clean build folders and worktrees. Lastre asks for it on first launch.

## Wi-Fi network name

The Wi-Fi section shows signal, channel, noise and rate without any permission. The network name needs Location access, which Lastre asks for only when you click "Show network name"; it never reads or stores your location. With ad hoc signing, macOS may ask again after each rebuild, including each `brew upgrade`. To revoke it: System Settings → Privacy & Security → Location Services.

## Languages

The UI follows your system language:

- 🇬🇧 English
- 🇪🇸 Español
- 🇩🇪 Deutsch
- 🇫🇷 Français
- 🇯🇵 日本語
- 🇧🇷 Português (Brasil)
- 🇷🇺 Русский
- 🇨🇳 简体中文

Any other language falls back to English.

## Contributing

The UI spec lives in [`docs/DESIGN.md`](docs/DESIGN.md), and [`AGENTS.md`](AGENTS.md) has the rules for working on the code. Everything on GitHub (code, commits, issues and pull requests) is in English.

## Credits

App icon: the `weight` glyph from Material Design Icons (Pictogrammers), Apache License 2.0, via Nerd Fonts. See [`Assets/LICENSE-MDI.txt`](Assets/LICENSE-MDI.txt).

## License

[MIT](LICENSE)
