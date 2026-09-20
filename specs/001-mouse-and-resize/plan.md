# Implementation Plan: Mouse Input & Immediate Resize

**Branch**: `001-mouse-and-resize` | **Date**: 2026-09-20 | **Spec**: [spec.md](./spec.md)

**Input**: Feature specification from `/specs/001-mouse-and-resize/spec.md`

## Summary

Extend zui's ANSI escape parser to decode SGR mouse sequences (press,
release, drag, scroll wheel) into a new `Event.mouse` variant, give
`Button`, `Select`, `List`, `Table`, `Tree`, `Slider`, and `Scrollbar` a
`handleMouse` method following the existing `handleKey`-consumed convention,
and replace polled resize detection with a `SIGWINCH` handler that interrupts
the blocking input poll so resizes render on the very next frame instead of
waiting up to `tick_ms`. See [research.md](./research.md) for the technical
decisions behind each part.

## Technical Context

**Language/Version**: Zig 0.16.0

**Primary Dependencies**: None — Zig standard library and POSIX syscalls only (`std.posix`, `ioctl`, `signal`), per Constitution Principle IV.

**Storage**: N/A — no persisted state; all new state is in-memory (`Event`/`MouseEvent`, a `resize_pending` atomic flag).

**Testing**: `zig build test` via `just test` (Zig's built-in test runner); `zui.testing.Harness` for headless app-level behavior, `zui.testing.expectRender` for widget-render assertions — no new test framework introduced.

**Target Platform**: Linux/macOS terminals with SGR mouse reporting support (POSIX only, consistent with existing platform support).

**Project Type**: Single library (`src/` + demo), per existing repo layout — no new top-level project.

**Performance Goals**: No measurable regression to the diff-only render path (Principle V); mouse-drag events must not force a full-buffer redraw beyond what the changed widget already causes. Resize must render on the next frame after `SIGWINCH` (SC-003), not the next `tick_ms` interval.

**Constraints**: Zero-allocation `render`/`handleMouse` path (Principle II) — coordinate hit-testing uses only stack values (`Rect.contains`), no allocator. Signal handler must be async-signal-safe (atomic store only, no allocation, no syscalls beyond what's already signal-safe).

**Scale/Scope**: 7 widgets gain `handleMouse`; `event.zig`, `terminal.zig`, `app.zig`, `testing.zig` are touched; no new files beyond tests.

## Constitution Check

*GATE: Must pass before Phase 0 research. Re-check after Phase 1 design.*

| Principle | Check | Status |
|-----------|-------|--------|
| I. Headless Testability | Every new behavior (mouse parsing, per-widget `handleMouse`, resize coalescing) is verifiable via `Harness`/`expectRender`/direct parser tests; only the `SIGWINCH` OS-signal wiring itself is exercised manually via `just demo`, matching the existing carve-out for the terminal backend. | PASS |
| II. Zero-Allocation Rendering Path | `handleMouse`, `parseSgrMouse`, and the resize flag check allocate nothing; hit-testing is `Rect.contains` on stack values. | PASS |
| III. Composable, Interface-Free Widgets | `handleMouse(event, area) bool` mirrors `handleKey`'s existing "returns whether consumed" shape; no vtable/registry introduced. | PASS |
| IV. No External Runtime Dependencies | SGR parsing and `SIGWINCH` handling use only `std` + POSIX; no new dependency in `build.zig.zon`. | PASS |
| V. Diff-Only Terminal Output | No change to `Buffer`/diffing logic; mouse and resize handling only affect *what* widgets do in `update`, not how `Terminal.draw` emits output. | PASS |
| VI. Documented Gaps Over Silent Half-Support | README "Known gaps" will be updated in this change: remove the "no mouse input" and "resize is polled" bullets, and add a bullet noting SGR-only mouse support (no X10/URXVT) and no hover-only (motion-without-button) tracking. | PASS (planned edit, tracked in tasks) |

No violations — Complexity Tracking section is not needed.

## Project Structure

### Documentation (this feature)

```text
specs/001-mouse-and-resize/
├── plan.md              # This file
├── research.md          # Phase 0 output
├── data-model.md        # Phase 1 output
├── quickstart.md        # Phase 1 output
├── contracts/
│   └── public-api.md    # Phase 1 output
└── tasks.md             # Phase 2 output (/speckit-tasks — not created here)
```

### Source Code (repository root)

```text
src/
├── event.zig        # + MouseEvent, Event.mouse, parseSgrMouse (extends parseCsi)
├── terminal.zig      # + SIGWINCH handler, resize_pending flag, mouse-mode enable/disable in enter()/exit()
├── app.zig            # + route Event.mouse to model.update(); check resize_pending around pollInput's EINTR
├── testing.zig       # + Harness.sendMouse
├── geometry.zig      # (no change — Rect.contains already exists; used, not modified)
└── widget/
    ├── button.zig     # + handleMouse
    ├── select.zig     # + handleMouse (field + popup)
    ├── list.zig       # + handleMouse (row select + scroll)
    ├── table.zig      # + handleMouse (row select + scroll, header-aware)
    ├── tree.zig       # + handleMouse (row select + scroll)
    ├── slider.zig     # + handleMouse (drag)
    ├── scrollbar.zig  # + handleMouse (drag)
    └── textarea.zig   # + handleMouse (scroll only, per FR-007)

README.md              # "Known gaps" section updated per Constitution Principle VI
```

Tests live alongside each source file as Zig's built-in inline `test` blocks
(existing convention — no separate `tests/` directory in this repo).

**Structure Decision**: Extend the existing single-library layout in place;
no new modules, directories, or projects. Every touched file already exists
except the new `contracts/public-api.md` doc artifact.

## Complexity Tracking

*No violations — table intentionally omitted.*
