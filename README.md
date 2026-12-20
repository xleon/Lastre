# Lastre

A macOS menu bar app for developers: a system monitor, a cleaner for the dead weight that piles up while building apps, and your Claude subscription usage, all in one popover.

> **Status:** in development. There is no release yet.

## What it shows

- **System**: CPU (with per-core bars), GPU, memory pressure, network, Wi-Fi signal, storage, battery, thermal state, top apps by CPU and memory, and power and temperatures where they can be read.
- **Development cleanup**: iOS simulators, Xcode DerivedData and caches, and git worktrees, with how much space each one takes and how much can be freed safely. Nothing is deleted without a confirmation dialog, and booted simulators and worktrees with uncommitted changes are never touched.
- **Claude**: usage of the current 5-hour session and of the week, with when each one resets. Needs Claude Code installed and signed in with a Claude subscription: Lastre runs `claude -p /usage` while the popover is open and never reads your credentials.

## Requirements

- macOS 14 Sonoma or later.

## Install

Once the first version is released, it will install with [Homebrew](https://brew.sh):

```sh
brew install xleon/tap/lastre
```

The formula builds the app from source on your Mac, so it needs the Xcode Command Line Tools (`xcode-select --install`).

## Build from source

Requires Swift 6 (Xcode 16 or its Command Line Tools).

```sh
git clone https://github.com/xleon/Lastre.git
cd Lastre
swift build          # build
swift test           # run the tests
scripts/bundle.sh    # package build/Lastre.app
scripts/run.sh       # package, relaunch and open the app (arguments are passed through)
```

To try another language, pass it through `run.sh`: `scripts/run.sh -AppleLanguages '(de)'`.

## Settings

On first launch Lastre asks for the folder where you keep your git repositories (used by the worktree cleanup); you can change it later in Settings, along with the sampling interval, which sections show and "Open at login". With ad hoc signing, "Open at login" may need re-enabling after a rebuild.

## Wi-Fi network name

The Wi-Fi section shows signal, channel, noise and rate without any permission. The network name needs Location access, which Lastre asks for only when you click "Show network name"; it never reads or stores your location. With ad hoc signing, macOS may ask again after each rebuild. To revoke it: System Settings → Privacy & Security → Location Services.

## Languages

The UI follows your system language: English, Spanish, German, French, Japanese, Brazilian Portuguese, Russian and Simplified Chinese. Any other language falls back to English.

## Contributing

The UI spec lives in [`docs/DESIGN.md`](docs/DESIGN.md), and [`AGENTS.md`](AGENTS.md) has the rules for working on the code. Everything on GitHub (code, commits, issues and pull requests) is in English.

## Credits

App icon: the `weight` glyph from Material Design Icons (Pictogrammers), Apache License 2.0, via Nerd Fonts. See [`Assets/LICENSE-MDI.txt`](Assets/LICENSE-MDI.txt).

## License

[MIT](LICENSE)
