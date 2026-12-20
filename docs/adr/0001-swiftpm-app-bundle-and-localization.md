# 1. Swift Package app bundle and localization

Status: accepted

## Context

Lastre is a menu bar app that must be built from the command line (Homebrew builds it from source) and has no `.xcodeproj`. It also has to be localized into eight languages and follow the system language.

## Decision

- **Swift Package, no `.xcodeproj`.** Targets: `Lastre` (SwiftUI executable), `LastreCore` (no SwiftUI) and `LastreCoreTests`.
- **`scripts/bundle.sh` assembles `build/Lastre.app`.** It builds in release, copies the binary into `Contents/MacOS` and writes `Info.plist` (`LSUIElement`, `net.xleon.Lastre`, `CFBundleDevelopmentRegion`, `CFBundleLocalizations`).
- **The SwiftPM resource bundle `Lastre_Lastre.bundle` is copied into `Contents/Resources/`.** `Bundle.module` calls `fatalError` when it can't find it, so without this copy the app crashes when it draws the first string.
- **Strings live in `Localizable.xcstrings`**, written by hand (SwiftPM does not extract keys), with the English text as the key and every entry `translated` in all eight languages. They are always resolved with `bundle: .module`. A test fails if any key lacks a language.
- **Ad hoc signing** (`codesign -s -`), verified with `codesign --verify --strict`. A dedicated certificate can replace it later.

## Consequences

- Compiling the catalog needs `xcstringstool`, which ships with Xcode and not with the Command Line Tools alone.
- Every task adds its strings to the single catalog file, so the translations are checked by `swift test`.
