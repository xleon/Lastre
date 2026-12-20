# 2. Sampling contract

Status: superseded by [0003](0003-composable-architecture.md)

## Context

Several sections (CPU, GPU, memory, network, ...) show a live value and a 60-sample history chart. They all need the same clock, and sampling must stop while the popover is closed, except for the CPU reading shown in the menu bar icon.

## Decision

- **Each model is its own `MetricSource` and keeps its own `History<Value>`.** A shared store keyed by strings would lose the value types. `MetricSource` is a `@MainActor` protocol with `func sample() async` and `samplesWhileClosed` (default `false`). Expensive reads go in `nonisolated`, `Sendable` readers that `sample()` awaits.
- **`Sampler` owns the clock.** It is `@MainActor @Observable`, lives in `AppModel.sampler` and ticks every `openInterval` (default 1 s, a property so the settings can change it later) while the popover is open, and every `closedInterval` (2 s) while it is closed, sampling only sources with `samplesWhileClosed`. Switching `isPopoverOpen` to `true` runs an immediate tick and restarts the loop. A tick is skipped if the previous one is still running.
- **Registration goes through `attach`.** A model registers with `.task { await sampler.attach(model) }`: the source is registered while the view lives and unregistered when the task is cancelled. Sources are identified by `ObjectIdentifier`.
- **Popover visibility is detected with the window's occlusion state.** `onAppear`/`onDisappear` on `MenuBarExtra(.window)` content do not fire on every open and close, so `PopoverVisibility` (an `NSViewRepresentable`) observes `NSWindow.didChangeOcclusionStateNotification` on the host window and sets `isPopoverOpen`. `onAppear`/`onDisappear` also set it; both write the same truth.
- **`SparklineChart` draws every history.** Swift Charts, 1.5 pt line over a 0.35 -> 0 gradient area, no axes or grid, 120x44 pt, an optional second line-only series, series right-aligned in a fixed `0..<capacity` X domain, and no data animation (`docs/DESIGN.md` only allows animating expansion and numbers).

## Consequences

- A new metric adds one model that conforms to `MetricSource`, one `.task` that attaches it and a `SparklineChart` over `history.values`; it does not touch the sampler.
- The sampler runs from launch (for `samplesWhileClosed` sources) and costs nothing while no source is registered.
