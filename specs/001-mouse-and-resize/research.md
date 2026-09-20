# Research: Mouse Input & Immediate Resize

## 1. Mouse escape sequence protocol

**Decision**: Support SGR mouse mode only (`\x1b[<Cb;Cx;CyM` for press/move, `...m` for release), enabled by writing `\x1b[?1000h\x1b[?1002h\x1b[?1006h` on entering raw mode and disabled with the `l` forms on exit.

**Rationale**: SGR (mode 1006) is unambiguous for coordinates beyond 223 (unlike X10/UTF-8 modes which corrupt at higher columns/rows) and is supported by every terminal emulator zui already targets implicitly through its ANSI-diffing renderer (xterm, most modern terminals, tmux). Mode 1002 ("button event tracking") reports motion only while a button is held, which is exactly what dragging (User Story 2) needs without flooding the input stream with every mouse move.

**Alternatives considered**:
- X10 mode (1000 alone, no motion): rejected — cannot support drag (US2) or hover-scroll distinction.
- Full motion tracking (1003, reports movement even with no button down): rejected — no shipped widget needs hover-only events yet (out of scope per spec Assumptions), and it would triple input volume for no acceptance-criteria benefit.
- URXVT mode: rejected in favor of SGR; strictly worse coordinate encoding, no upside.

## 2. Parser integration point

**Decision**: Extend `parseCsi` in `src/event.zig` to detect `\x1b[<` (input[2] == '<') and branch into a new `parseSgrMouse`, returning `Event.mouse` instead of falling through to the existing digit/`;`-based numeric-parameter path built for key sequences.

**Rationale**: `parseCsi` already isolates the CSI final byte and owns escape-consumption bookkeeping (partial-sequence detection via `consumed == 0`); reusing that scan-for-final-byte loop (final byte is `M` or `m` for SGR mouse) avoids duplicating the incomplete-sequence handling `app.zig`'s read loop depends on.

**Alternatives considered**: A fully separate top-level `parseMouse` dispatched from `parseKey`'s `0x1b` case before `parseEscape` — rejected; it would duplicate the "find final byte, handle incomplete" scanning logic that already exists in `parseCsi`, violating the project's default of no premature abstraction by literally duplicating rather than branching.

## 3. Event/model shape

**Decision**: Add `mouse: MouseEvent` as a new variant to the existing `Event` union (alongside `key`, `resize`, `tick`), where `MouseEvent = struct { col: u16, row: u16, button: Button, action: Action }`, `Button = enum { left, middle, right, none }`, `Action = enum { press, release, drag, scroll_up, scroll_down }`.

**Rationale**: Matches `Key`'s existing shape (a small plain struct nested in the union) and requires no change to `app.zig`'s dispatch loop beyond routing the new parsed variant through the same `model.update(ev)` call — Principle III (composable, interface-free widgets) is preserved since widgets keep reacting via the same `update`/`handleKey`-shaped functions, just now also given `mouse` events to match on.

**Alternatives considered**: Widening `Cmd` or introducing a message-passing layer to carry mouse events — rejected as out of scope; that's Wave 2's `Cmd`-as-tagged-union work per the roadmap, and mixing it into this feature would violate scope boundaries in the spec's Assumptions.

## 4. Hit-testing (click routing to widgets)

**Decision**: No new abstraction — each mouse-aware widget's `render` call site already computes the `Rect` it draws into (via `zui.split`/manual layout in `view`); apps route mouse events to widgets themselves by checking `Rect.contains(.{ .x = col, .y = row })` the same way `Focus`/`handleKey` dispatch already work by convention, and each widget gains a `handleMouse(event: MouseEvent, area: Rect) bool` method returning whether it consumed the event — mirroring `handleKey`'s existing "returns whether consumed" contract.

**Rationale**: Consistent with Principle III: widgets stay interface-free structs; there is no central mouse-routing registry to keep in sync (same tradeoff `Focus` already documents as a known gap for keyboard — acceptable here since it doesn't regress anything, only extends the existing per-app-wiring convention).

**Alternatives considered**: A central hit-test registry that owns widget areas and dispatches automatically — rejected; would introduce a new architectural concept (a widget registry) that doesn't exist anywhere else in zui and isn't required by any acceptance scenario in the spec.

## 5. SIGWINCH-driven resize

**Decision**: Install a `SIGWINCH` handler in `Terminal.enter()` that sets an `std.atomic.Value(bool)` flag (async-signal-safe: no allocation, no syscalls beyond the trivial write); `Terminal.pollInput`'s `posix.poll` call, on `EINTR` (which a delivered signal causes), returns early instead of retrying, and `app.zig`'s main loop checks the resize flag both after `poll` returns via `EINTR` and on every loop iteration before blocking again.

**Rationale**: This is the direct fix for the documented "resize is polled" gap — signal delivery interrupts the blocking `poll` syscall immediately (standard POSIX behavior) rather than waiting for `tick_ms` to elapse, satisfying FR-010/SC-003 without adding a background thread or an event-loop redesign.

**Alternatives considered**:
- Spawning a dedicated resize-watcher thread: rejected — adds concurrency (allocator/thread-safety concerns) to a single-threaded runtime for no benefit `SIGWINCH` + `EINTR` doesn't already provide.
- Reducing `tick_ms` to make polling feel more responsive: rejected — it's a latency band-aid, not a fix, and increases CPU wake-ups for all apps regardless of whether they resize.

## 6. Coalescing rapid resizes

**Decision**: The signal handler only ever sets a single boolean flag (not a queue); `checkResize()` (already existing) re-queries the terminal size via `ioctl(TIOCGWINSZ)` when the flag is set, so multiple signals before the next check collapse into one `ioctl` call reporting the latest size.

**Rationale**: `checkResize()` already exists and already re-queries current size rather than trusting signal payloads (SIGWINCH carries no size information on POSIX anyway) — this satisfies FR-011 with no new data structure.

**Alternatives considered**: Queueing each signal with a timestamp — rejected; SIGWINCH carries no size delta, so queuing multiple deliveries provides no more information than the flag + latest-`ioctl` approach already gives.

## 7. Headless testability for mouse (Harness)

**Decision**: Add a `Harness.sendMouse(event: MouseEvent) !void` (or extend `send` to also accept raw SGR byte sequences like it already does for key bytes) so tests can inject `\x1b[<0;10;5M` style sequences and assert on widget state, matching the existing `send("jjq")`-style convention.

**Rationale**: Directly required by FR-013 and Principle I (headless testability, non-negotiable) — every widget behavior change in this feature must be verifiable through the harness exactly like keyboard behavior already is.

**Alternatives considered**: A separate `MouseHarness` type — rejected; would fork the testing API for no reason when the existing `Harness` already generically feeds raw bytes through the same parser `app.zig` uses.
