# 4. Private system APIs

Status: accepted.

## Context

Some data the app shows isn't available through public APIs: sensor temperatures and fan speeds (this ADR's first section) and per-process figures (added by the Top apps issue). The private interfaces change between macOS releases, and a hard link against a symbol that later disappears makes the app fail to launch.

## Rules for every private API

- **Load with `dlsym`, never link.** No C module, no `-lIOReport`. Each function is looked up lazily and typed with `@convention(c)`.
- **A missing symbol hides the block, it doesn't crash.** The loader returns `nil`, the reader returns nothing and the section isn't drawn.
- **No privileges.** Anything that needs root or an entitlement is out.
- Readers live in `LastreCore` (no SwiftUI or TCA) and are exposed to the reducers through a `@DependencyClient`.

## Temperatures and fans

Measured on a MacBook Air M1 (`MacBookAir10,1`) with macOS 27.2.1, with no sudo. Anything that depends on a Mac with fans is untested.

- **Temperatures come from the HID event system** (`IOHIDEventSystemClient`, usage page `0xff00`, usage 5). It returns 57 named sensors: `pACC MTR` (performance cores), `eACC MTR` (efficiency cores), `GPU MTR`, `SOC MTR`, `PMGR SOC Die`, `NAND`, the battery gauge and `PMU tdie*`/`tdev*`. Readings outside 1…150 °C are discarded (some sensors report -22). Chip is `pACC` and `eACC MTR`, or `PMU tdie*` if there are none; GPU is `GPU MTR`.
- **Not the SMC for temperatures.** `AppleSMC` opens without root and has 1644 keys, 134 of them `flt ` temperatures, but the keys other tools use for the M1 (`Tp09`, `Tp0T`, `Tg05`...) don't exist on macOS 27, and the ones that do have no documented name. A per-chip key table would break with every OS.
- **Fans come from the SMC**: `FNum` and `F{i}Ac`, `F{i}Mn`, `F{i}Mx`, decoded from `flt ` (little-endian), `fpe2` (big-endian 14.2), `ui8` and `ui16`. On the Air `FNum` doesn't exist, so the list is empty. The connection is opened once and `SMCReader.read(key:)` is generic, so per-component power can read other keys through it.
- **The private HID functions** (`IOHIDEventSystemClientCreate`, `SetMatching`, `CopyServices`, `IOHIDServiceClientCopyEvent`, `CopyProperty`, `IOHIDEventGetFloatValue`) are resolved with `dlsym(RTLD_DEFAULT, ...)` in `PrivateSymbols`.
- **IOReport can't give CPU energy without sudo** on the M1 with macOS 27, so it isn't used.
- **Both readers are owned by one actor** inside `SensorsClient`, which serializes their calls and opens them on first use. The section reads only while it is expanded.

## Consequences

- If Apple removes or renames a HID function or the sensor names change, the temperatures disappear and the rest of the app keeps working. The name classification is covered by a fixture of the real M1 list, so a change in the names shows up in the tests only if the fixture is refreshed.
- A Mac without fans (or macOS without `FNum`) shows no fans, not an error.
- Intel and fan control are out of scope.
