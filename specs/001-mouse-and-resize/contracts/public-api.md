# Contract: Public API additions

zui is a library; its "contract" is the public surface re-exported from
`src/root.zig`. This feature adds the following, and changes nothing else
(FR-012 — existing keyboard semantics are unchanged).

## New types (`zui.event` / re-exported at top level)

```zig
pub const MouseEvent = struct {
    col: u16,
    row: u16,
    button: Button,
    action: Action,

    pub const Button = enum { left, middle, right, none };
    pub const Action = enum { press, release, drag, scroll_up, scroll_down };
};
```

## Changed type

```zig
pub const Event = union(enum) {
    key: Key,
    mouse: MouseEvent, // new variant
    resize: geometry.Size,
    tick,
};
```

Consumers with an existing `switch (event) { .key, .resize, .tick }` that has
no `else` branch will fail to compile until they handle `.mouse` — this is an
intentional, minimal-surface-area breaking change to the union, called out
here rather than hidden; adding an `else => {}` arm is the one-line migration.

## New widget method (adopted by `Button`, `Select`, `List`, `Table`, `Tree`,
`Slider`, `Scrollbar`; scrollable widgets also gain scroll handling)

```zig
pub fn handleMouse(self: *Self, event: MouseEvent, area: geometry.Rect) bool
```

Returns whether the event was consumed — same contract as the existing
`handleKey(key: Key) !bool` convention, so callers dispatch mouse events the
same way they already dispatch key events.

## New `Terminal` behavior (no signature change, behavioral contract only)

- `Terminal.enter()` additionally enables SGR mouse reporting
  (`\x1b[?1000h\x1b[?1002h\x1b[?1006h`) and installs a `SIGWINCH` handler.
- `Terminal.exit()` additionally disables mouse reporting
  (`\x1b[?1002l\x1b[?1000l`) so the caller's terminal isn't left in mouse-report
  mode after the app quits.
- `Terminal.checkResize()` keeps its existing signature/return type
  (`!?geometry.Size`) but now also returns promptly when `SIGWINCH` interrupts
  a blocking `pollInput` call, instead of only being checked once per
  `tick_ms` interval.

## New `Harness` method (`src/testing.zig`)

```zig
pub fn sendMouse(self: *Harness(Model), event: MouseEvent) !void
```

Injects a mouse event through the same dispatch path `send` uses for key
bytes, so mouse-driven widget behavior is headlessly testable per Principle I.
`send` (raw bytes) also continues to accept literal SGR mouse escape
sequences (e.g. `"\x1b[<0;10;5M"`), for tests that want to exercise the raw
parser end-to-end rather than construct a `MouseEvent` directly.
