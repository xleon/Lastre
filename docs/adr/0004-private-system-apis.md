# 4. Private system APIs

Status: accepted

## Context

Some things the app shows are not exposed by any public API: which app a helper process belongs to (Top apps), and sensor and fan readings. The only way to get them is a private symbol. Private symbols can change or disappear between macOS releases, and the app is not sandboxed or App Store bound, so using them is acceptable as long as a missing symbol can never crash the app or break a section.

## Decision

- **Every private symbol is loaded at run time with `dlsym`, never linked.** A release that drops it cannot stop the app from launching.
- **Every private symbol has a fallback.** If `dlsym` returns `nil`, the feature degrades to what public APIs give, or the part that needs it is not shown.
- **Private calls live in `LastreCore` readers**, behind a small type with a public interface, so reducers and views never see the symbol.
- **Nothing here needs root.** Whatever the process isn't allowed to read is left out, not worked around.

## Top apps

- `responsibility_get_pid_responsible_for_pid(pid)` returns the process responsible for `pid` (the app that spawned a helper). It is how "Helper (Renderer)" processes are summed into their browser. On a MacBook Air M1 it grouped 230 of 519 readable processes under an open app, against 77 with `NSRunningApplication` alone.
- Fallback: if the symbol is missing, or it returns a pid that is not in the snapshot, each process is its own app.
- The rest of the section uses public calls: `proc_listpids`, `proc_pid_rusage` (`RUSAGE_INFO_V4`) and `proc_pidpath`. Processes owned by other users return `EPERM`; they are counted and shown as "N system processes not shown (they need admin access)".
