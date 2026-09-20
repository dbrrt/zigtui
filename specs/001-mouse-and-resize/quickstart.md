# Quickstart: Validating Mouse Input & Immediate Resize

## Prerequisites

- Zig 0.16.0, this repo checked out on branch `001-mouse-and-resize`.
- A real terminal emulator that supports SGR mouse reporting (xterm, most
  modern terminals, tmux) for the manual checks; the headless checks need
  nothing beyond `zig build test`.

## Headless validation (primary — required, per Principle I)

```sh
just test
```

New tests to look for (added by this feature, alongside the existing 221+):

- `src/event.zig`: SGR mouse sequence parsing (press/release/drag/scroll,
  malformed sequences yield `null`, partial sequences request more bytes).
- `src/widget/button.zig`, `select.zig`, `list.zig`, `table.zig`, `tree.zig`,
  `slider.zig`, `scrollbar.zig`: `handleMouse` acceptance-scenario tests
  matching spec.md's User Story 1–3 scenarios.
- `src/testing.zig`: `Harness.sendMouse` round-trip test.
- `src/terminal.zig` / `src/app.zig`: resize-signal coalescing behavior
  (simulate repeated `SIGWINCH`-flag sets between two `checkResize()` calls
  and assert only the latest size is reported).

All existing tests must still pass unmodified (SC-004).

## Manual validation (terminal backend, per Principle I's stated exception)

```sh
just demo
```

1. **Click** — click a `Button` or an item in a `List`/`Table` in the demo;
   confirm it behaves as pressing Enter/Space or arrow+Enter would.
2. **Drag** — open a screen with a `Slider` or `Scrollbar`; press and drag
   the handle/thumb; confirm the value/offset tracks the pointer smoothly
   while the button is held, and stops updating on release.
3. **Scroll** — hover the wheel over a `List`/`Table` with more rows than
   fit; scroll up/down; confirm the view moves by a fixed step and clamps at
   the content start/end.
4. **Resize** — with the demo running and idle (no keys pressed), resize the
   terminal window; confirm the layout redraws at the new size immediately,
   without waiting up to `tick_ms` (100ms default — the lag should not be
   perceptible).
5. **Rapid resize** — drag-resize the terminal window continuously for a few
   seconds; confirm no crash and the final frame matches the final window
   size (no stale intermediate size stuck on screen).

## Expected outcome

All five manual checks pass, `just test` is green, and the full form flow in
SC-001 (select an option, drag a slider, scroll a list, click submit — mouse
only, no keyboard) can be completed in the demo.
