# 3. Composable Architecture

Status: accepted. Supersedes [0002](0002-sampling-contract.md).

## Context

The app grew on `@Observable` models, a `Sampler` that polled registered `MetricSource`s, and views that attached their own model with `.task`. Every new section had to touch the root and the view tree in the same places, and nothing about the sampling clock could be tested without real time. The decision was taken to adopt The Composable Architecture (TCA) before more sections are built.

## Decision

- **TCA `from: 1.27.0`**, with `Package.resolved` committed. swift-dependencies is not declared separately: TCA re-exports it. `swift-tools-version` is 6.1 (TCA's manifest needs it) and the language mode stays Swift 6. Cost, measured on an M1: a clean debug build goes from 11 s to about 49 s and a clean release build (`scripts/bundle.sh`) from 11 s to about 220 s; incremental builds stay at 2 to 4 s and `swift test` takes about 7 s.
- **Three targets.** `LastreCore` holds readers, pure functions, value types and `History`, and depends on no TCA, SwiftUI or Observation. `LastreFeatures` holds reducers and dependency clients and no views. `Lastre` holds the views, resources and the `NSViewRepresentable`.
- **One reducer per section, composed with `Scope`.** `AppFeature` owns one child state per section (`gpu`, `network`, `memory`, `storage`, `battery`, plus the stubs `cpu`, `wifi`, `topApps`, `power`, `developer` and `claudeUsage`) and `PopoverView` hands each section a scoped store. The stubs have an empty `State` and a `.tick` that does nothing, so the issues that fill them in do not touch the root.
- **Sampling is a single root effect.** `AppFeature` runs one loop with `@Dependency(\.continuousClock)`: an immediate `.tick` and then one per interval (1 s open, 2 s closed). It is restarted, with an immediate tick, whenever `popoverVisibilityChanged` changes the value; a repeated value does nothing. With the popover open every child gets `.tick`; closed, only the sections in `closedSections` do, which today is just `cpu` (the menu bar icon's CPU). The list replaces `samplesWhileClosed`.
- **Readers are `@DependencyClient`s** (`GPUClient`, `NetworkClient`, `MemoryClient`, `StorageClient`, `BatteryClient`) whose live value wraps the `LastreCore` reader in `Task.detached`, so the main actor is never blocked. `ThermalClient` offers `current()` and a `changes()` stream.
- **`cancelInFlight` instead of skipping ticks.** A section's read effect is `.cancellable(id:, cancelInFlight: true)`: if a read is still running when the next tick arrives, the new one wins. This replaces the "skip the tick" of 0002.
- **`History` is `Equatable` by values** (`capacity` and `values`, not the ring's internal head), so it can live in a reducer's `State`.
- **Time in state comes from dependencies.** `NetworkReader.sample()` returns the counters with `CLOCK_MONOTONIC_RAW` nanoseconds (which also count sleep, like `ContinuousClock`), and storage throttles with `@Dependency(\.date.now)`.
- **Row expansion lives in `State`** (`isExpanded`, `setExpanded`), bound in the view with `$store.isExpanded.sending(\.setExpanded)`. Sections that only sample when expanded check it in `.tick`.
- **Popover visibility is still detected with the window's occlusion state** (inherited from 0002): `PopoverVisibility` observes `NSWindow.didChangeOcclusionStateNotification` and, together with `onAppear`/`onDisappear`, sends `popoverVisibilityChanged`.
- **`SparklineChart` draws every history**, unchanged from 0002: Swift Charts, 1.5 pt line over a 0.35 to 0 gradient area, no axes or grid, 120x44 pt, an optional second line-only series, series right-aligned in a fixed `0..<capacity` X domain, no data animation.
- **Persistent settings** will use `@Shared(.appStorage)`.

## Consequences

- A new section adds a reducer in `LastreFeatures/Sections`, a client if it reads something, a view that takes its scoped store, and a `.tick` in the root's list only if it samples while closed. It does not touch the clock.
- Reducers are tested with `TestStore` and `TestClock`; no test waits on real time.
- Clean release builds take several minutes. Incremental ones do not.
