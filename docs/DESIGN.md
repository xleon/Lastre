# Lastre — UI design

macOS menu bar app: system monitor plus cleanup of development "dead weight" (simulators, DerivedData, worktrees) and Claude subscription usage.

Visual references in `docs/reference/`:
- `macgauge.png`: **the main style reference** (glass popover, rows with a chart on the right).
- `macpulse-1.png`, `macpulse-2.png`: frames from another app; only specific ideas are taken from it (per-core bars, stacked memory, top apps, header). Its dark, dense style is **not** the goal.

## Platform and structure

- macOS 14+, Swift 6, SwiftUI, Swift Charts, The Composable Architecture (TCA).
- Swift Package (no `.xcodeproj`): executable target `Lastre` plus the `LastreFeatures` and `LastreCore` library targets. `scripts/bundle.sh` builds in release and packages `Lastre.app` with an `Info.plist` that sets `LSUIElement = true` (no Dock icon). No sandbox.
- Targets: `Lastre` (SwiftUI views, resources and the app entry point), `LastreFeatures` (TCA reducers and dependency clients, no views, with `LastreFeaturesTests`) and `LastreCore` (readers, scanners, value types and the Claude usage reader (`claude -p /usage`); no SwiftUI, TCA or Observation, with `LastreCoreTests`). The views only read `StoreOf<...>` and send actions.
- **One file per section** in `Sources/Lastre/UI/Sections/` and shared components in `UI/Components/` (`MetricRow`, `SparklineChart`, `CleanupRow`, `SectionHeader`). `PopoverView` stacks the sections in the order below and is not touched when implementing a section, so tasks can run in parallel without conflicts.

## Menu bar icon

Symbol `waveform.path.ecg` + CPU % in monospaced digits (`32%`). If the thermal state is Serious or Critical, the symbol turns orange or red.

## Popover

- `MenuBarExtra` with `.menuBarExtraStyle(.window)`. Fixed width **360 pt**; height follows the content, up to 85 % of the screen, scrolling beyond that.
- Background `.ultraThinMaterial` (glass, follows the system light or dark mode). System corner radius.
- 16 pt side margins. Sections are separated by a low-opacity `Divider`, with no cards or boxes.

### Anatomy of a metric row (as in macgauge.png)

```
[colored icon] Title                          ┌──────────────┐
Big value                                     │    chart     │
Gray subtitle                                 └──────────────┘
```
- 16 pt SF Symbol in the section color + `.headline` title.
- Value: `.system(size: 28, weight: .bold, design: .rounded)`, with `monospacedDigit()`.
- Subtitle: `.subheadline`, `.secondary`.
- Chart on the right: about 120×44 pt, the last 60 s, 1.5 pt `LineMark` + `AreaMark` with a vertical gradient of the section color (opacity 0.35 to 0). No axes or grid. Fixed Y scale 0–100 for percentages, automatic for network.

### Colors per section

| Section | Symbol | Color |
|---|---|---|
| CPU | `cpu` | blue `.blue` |
| GPU | `cube` | red `.red` |
| Memory | `memorychip` | purple `.purple` |
| Network | `network` | cyan `.cyan` |
| Wi-Fi | `wifi` | green `.green` |
| Storage | `internaldrive` | orange `.orange` |
| Battery | `battery.100` (by level) | green, or red below 20 % |
| Temperature | `thermometer.medium` | green, yellow, orange or red by state |
| Power and temperatures | `thermometer.high` | pink `.pink` |
| Simulators | `iphone` | indigo `.indigo` |
| DerivedData | `hammer` | brown `.brown` |
| Worktrees | `arrow.triangle.branch` | mint `.mint` |
| Claude | no logo; `sparkle` | Claude orange `#D97757` |

### Top to bottom order

Sample copy below is in English, the base language; every string is localized (see "Copy").

1. **Header**: `Lastre` in `.title3.bold` with the symbol; below it, small and gray, `Apple M1 · 16 GB · up 3 d 4 h`. On the right, the thermal state pill (colored dot + text: Nominal, Fair, Serious or Critical) and the menu button (`line.3.horizontal`) with Settings, Activity Monitor and Quit.
2. **CPU**: metric row (value "32 %", subtitle "Load 4.25 · 7.75 · 7.17"). Collapsible (chevron on the right, like macgauge's Wi-Fi): when open, per-core bars (performance and efficiency in two groups, as in macpulse) and User/System bars.
3. **GPU**: metric row ("16 %", "Device utilization").
4. **Memory**: row ("69.2 / 96 GB", "Pressure · Normal", with "Normal" in green, "Warning" in yellow and "Critical" in red). Collapsible: stacked App, Wired and Compressed bar, plus Swap and Cached (as in macpulse).
5. **Network**: row ("↓ 129 KB/s", subtitle "↑ 52 KB/s"). Chart with both series (download in solid cyan, upload in cyan at 50 %).
6. **Wi-Fi**: compact one-line row ("Wi-Fi  −58 dBm / Good", chart and chevron). When open: SSID, channel, noise and transmit rate.
7. **Storage**: title on the left and "608 GB free" in bold on the right; 8 pt orange progress bar with rounded corners; below, "1387 GB used" on the left and "1995 GB total" on the right, in gray.
8. **Battery and temperature**, on one line: battery icon + "100 %" + "Plugged in" in gray on the left; thermometer + state on the right.
9. **Top apps** (collapsed by default): a segmented picker (CPU | Memory) and the top 5 with icon, name and value on the right.
10. **Power and temperatures** (collapsed by default, idea from macpulse): average and maximum for the chip and GPU, fans if any, System power (SMC) and watts for the components whose energy counters move; on an M1 without root, usually only the GPU. Whatever can't be read is not shown.
11. **Development** (see below).
12. **Claude** (see below).
13. **Footer**: "↗ Activity Monitor" on the left and "Quit" on the right, `.secondary`, borderless buttons.

### Development block

Block header: "DEVELOPMENT" in `.caption.weight(.semibold)`, `.secondary`, with the total reclaimable space on the right ("23.4 GB reclaimable") and a refresh button (`arrow.clockwise`; spins while calculating).

Three collapsible rows with the same format:

```
[icon] Simulators                      12.3 GB  ›
       4.1 GB can be freed safely
```
- Collapsed: total size on the right and, below, what can be freed safely (the categories checked by default in the script, see below). If nothing can be freed: "Nothing to clean" in gray.
- While calculating: a small `ProgressView` and "Calculating…"; the last cached values are shown at reduced opacity.
- Expanded: list grouped by category. Category header: name, total and a "Clean" button (or "Clean selected"). Each item: checkbox, name, gray detail (runtime, path, branch…) and size aligned right. Safe categories come checked; risky ones unchecked, with gray text explaining the cost (for example "The next build will be a full one").
- Locked items (booted simulator, worktree with changes, Xcode open): no checkbox, a padlock and the reason in gray.

**Delete confirmation**: always a `.confirmationDialog` (or `NSAlert`) titled "Delete N items (X GB)?", the list of what gets deleted (up to 8 names and "and N more") and the buttons "Delete" (`.destructive` role) and "Cancel". While deleting, the row shows progress; when done, a short inline notice: "Freed 4.1 GB".

Categories, from `~/kDrive/System/Tools/dev-disk-cleanup/dev-disk-cleanup.sh` (read it: it is the source of truth for paths and commands):
- **Simulators**: data of reinstalled apps ✓, logs ✓, SwiftUI preview simulators ✓, simulators without a runtime ✓, erasing the content of large ones ✗, old runtimes ✗.
- **DerivedData**: orphaned ✓, shared caches ✓, live ✗ (showing "Last used N days ago", from `LastAccessedDate` in the folder's `info.plist`, or the modification date).
- **Worktrees** (git repositories up to two levels below the repositories folder chosen in Settings): merged and clean ✓, unmerged or with changes ✗ (those with changes are locked). Detail: `repo · branch · N days ago`.

✓ = checked by default, ✗ = unchecked.

### Claude block

Header "CLAUDE". Two bars:

```
Session (5 h)    ████████░░░░  64 %   resets in 1 h 20 min
Week             ███░░░░░░░░░  23 %   resets Mon 09:00
```
6 pt bar in Claude color, turning yellow above 75 % and red above 90 %. With no data: "No usage data" and the reason (Claude Code missing, not signed in, or unreadable).

### Settings

A grouped form, about 420 pt wide: General (Open at login), Sampling interval (1, 2 or 5 s), Repositories folder and Sections (one toggle per section; the header and footer can't be hidden). On first launch, if no repositories folder is set, Lastre asks for it once with a folder picker; if cancelled, the Worktrees row offers to choose it in Settings.

## Behavior

- Metrics are sampled every 1 s (configurable: 1, 2 or 5 s) only while the popover is open; while it is closed, only the CPU for the icon (every 2 s).
- Development block sizes are computed in the background: when the popover opens if the cache is older than 10 min, and with the refresh button. The cache is stored on disk (`~/Library/Caches/Lastre`).
- Formats: `ByteCountFormatter` (decimal bytes, like Finder; the exception is memory, both the installed RAM in the header and the Memory section, which use `.countStyle = .memory` so a 16 GB Mac reads "16 GB" and not "17.18 GB", and "69.2 / 96 GB" adds up), numbers with the system's regional settings.
- Animations: only expand/collapse (`.snappy`) and the number transition (`.contentTransition(.numericText())`).

## Copy

The UI is localized into the same languages as nudo: English (`en`, base and fallback language), Spanish (`es`), German (`de`), French (`fr`), Japanese (`ja`), Brazilian Portuguese (`pt-BR`), Russian (`ru`) and Simplified Chinese (`zh-Hans`). The app follows the user's preferred system language (no in-app picker); if it is none of these, English.

- Strings live in a `Localizable.xcstrings` catalog in the `Lastre` target's resources, with `defaultLocalization: "en"` in `Package.swift` and `Bundle.module` when resolving them (`Text("…", bundle: .module)`, `String(localized:bundle:)`).
- `Info.plist` with `CFBundleDevelopmentRegion = en` and `CFBundleLocalizations` listing the eight languages, so macOS picks the user's.
- No visible string outside the catalog; every new string ships translated into all eight languages in the same change. Plurals use catalog variations, never concatenation.
- Dates, numbers and bytes use the system formatters, which already follow language and region.

Short tone, no exclamation marks, in every language.
