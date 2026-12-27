# zui Constitution

## Core Principles

### I. Headless Testability
Every widget and app behavior must be verifiable without a real terminal.
Stateful widgets render via `render(area, buf)` against an in-memory `Buffer`;
apps are driven through `zui.testing.Harness` (raw bytes in, screen/cursor
assertions out). Nothing user-facing ships without a test that exercises it
this way. Only the raw-mode/ioctl terminal backend itself is exempt, and only
because it cannot be headlessly simulated — it is verified by running the demo.

### II. Zero-Allocation Rendering Path
`render` and `view` must not allocate. Only `TextInput` and `TextArea` may own
allocated state (their own `init`/`deinit`), because editable text needs a
growable buffer; every other widget is a plain struct copied and drawn by
value. New widgets follow the same rule unless there is no way to avoid it,
and any exception must be justified in the PR description.

### III. Composable, Interface-Free Widgets
A widget is any type with `render(self, area: Rect, buf: *Buffer) void` — no
registration, no vtable, no base class. Inputs additionally expose a
`focused` flag and a `handleKey` returning whether the key was consumed, so
`Focus` can dispatch without knowing widget types. New widgets must fit one
of these two shapes rather than inventing a third.

### IV. No External Runtime Dependencies
`zui` depends only on the Zig standard library and the operating system:
POSIX syscalls (`termios`, `ioctl`), or `kernel32` on Windows. Convenience is never a reason to pull in a package;
anything a dependency would provide (parsing, formatting, data structures)
is implemented locally at the scope zui actually needs, not the general case.

### V. Diff-Only Terminal Output (NON-NEGOTIABLE)
The renderer emits escape sequences only for cells that changed frame-to-frame,
skips cursor moves between adjacent cells, and re-emits SGR only when style
changes. Any change to `terminal.zig` or `buffer.zig` diffing must preserve
this and must include a test (or a `just screenshot` check) showing output
volume doesn't regress for the unchanged-frame case.

### VI. Documented Gaps Over Silent Half-Support
Partial support (wide-character coverage, single-series `Chart`, integer-only
`NumberInput`, etc.) is recorded in
`docs/GAPS.md`, linked from the README, rather than hidden. Closing a gap means updating that file in
the same change; adding a new sharp edge means adding a new bullet, not
leaving it undocumented.

## Additional Constraints

- **Zig 0.16.0**, on Linux, macOS and Windows 10 1809 or newer. What differs
  between systems stays in `src/terminal/`.
- Build and test only through the module graph (`just demo`, `just test`,
  `zig build ...`) — `zig run` on a single file is not a supported entry point
  because the `zui` import won't resolve.
- Public API surface is exported from `src/root.zig`; widgets live under
  `src/widget/`. New widgets are added there and re-exported, not bolted onto
  unrelated modules.

## Development Workflow

- `just fmt` / `just fmt-check` before committing.
- `just test` (currently 221+ tests) must pass; new widgets and app-level
  behavior need `Harness`-based or `expectRender`-based tests in the same
  change, per Principle I.
- Favor closing a "Known gaps" bullet outright over a partial fix that adds a
  new undocumented edge case.

## Governance

This constitution governs `/speckit-plan`, `/speckit-specify`, and
`/speckit-tasks` output for this repository; specs and plans that conflict
with it must call out the conflict explicitly and justify it. Amendments
happen by editing this file and bumping the version below.

**Version**: 1.2.0 | **Ratified**: 2026-09-20 | **Last Amended**: 2026-12-27
