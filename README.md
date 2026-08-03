# zui

A terminal UI library for Zig, borrowing from two projects:

- **Ratatui** for rendering — widgets draw into a cell `Buffer` over `Rect` areas
  computed by constraint-based layout, and each frame only the cells that
  actually changed are written to the terminal.
- **Bubbletea** for structure — you write a model with `update` and `view`, and
  the runtime owns the terminal, the event loop and the render cycle.

Requires Zig 0.16.0. POSIX only (Linux, macOS) for now.

## Running the demo

The `zui` module is wired up in `build.zig`, so the demo must go through the
build system from the repository root:

```sh
just demo         # or: zig build run
just test         # or: zig build test — 83 tests
```

Note that `zig run src/main.zig` does *not* work: invoking the compiler on a
single file builds it with no module graph, so the `zui` import isn't resolved.
`just --list` shows the rest of the targets (`build`, `release`, `fmt`,
`fmt-check`, `clean`).

The demo needs a real terminal. If stdout is piped or redirected it exits with
`error.NotATerminal` rather than drawing into a non-TTY.

## The shape of an app

```zig
const std = @import("std");
const zui = @import("zui");

const Model = struct {
    count: i64 = 0,

    pub fn update(self: *Model, event: zui.Event) zui.Cmd {
        switch (event) {
            .key => |key| {
                if (key.matches('q', .{})) return .quit;
                if (key.is(.up)) self.count += 1;
                if (key.is(.down)) self.count -= 1;
            },
            .tick => {},
            .resize => {},
        }
        return .none;
    }

    pub fn view(self: *Model, frame: *zui.Frame) void {
        var buf: [64]u8 = undefined;
        const line = std.fmt.bufPrint(&buf, "count: {d}", .{self.count}) catch return;

        const block = zui.Block{ .title = " counter ", .borders = .rounded };
        block.render(frame.area, frame.buffer);

        const p = zui.Paragraph{ .content = line, .alignment = .center };
        p.render(block.innerArea(frame.area), frame.buffer);
    }
};

pub fn main(init: std.process.Init) !void {
    var model: Model = .{};
    try zui.run(Model, &model, .{
        .allocator = init.arena.allocator(),
        .io = init.io,
    });
}
```

`run` checks at compile time that your model has both methods and reports a
readable error naming the missing signature if it doesn't.

## Modules

| Module | What's in it |
| --- | --- |
| `style.zig` | `Color` (16 ANSI / 256 palette / 24-bit RGB), `Modifier`, `Style` with fluent builders |
| `geometry.zig` | `Rect`, `Size`, `Margin`, and `split` — constraint layout (`length`, `percentage`, `min`, `fill`) |
| `text.zig` | Character widths (CJK and emoji count as two columns), truncation, word wrapping |
| `buffer.zig` | `Cell` and `Buffer`: the draw target, plus frame-to-frame diffing |
| `event.zig` | `Event`, `Key`, and the ANSI escape parser (arrows, function keys, ctrl/alt/shift, UTF-8) |
| `terminal.zig` | Raw mode, alternate screen, resize detection, cursor control, diff-to-ANSI rendering |
| `widget/` | `Block`, `Paragraph`, `List`, `Table`, `Tabs`, `TextInput`, `Gauge`, `Scrollbar`, `Spinner` |
| `app.zig` | The `run` loop, `Cmd`, `Frame` |
| `testing.zig` | `Harness` for driving a model headlessly, plus `expectRender` for widgets |

## Widgets

| Widget | Notes |
| --- | --- |
| `Block` | Border and title; `innerArea` gives the content region. Per-side borders via `sides` |
| `Paragraph` | Optional word `wrap`, alignment, vertical `scroll`, `lineCount` for sizing |
| `List` | Selection highlight, `selectNext`/`selectPrevious`, `scrollToSelected` |
| `Table` | Header row, per-column `Constraint` widths, selection, header-aware scrolling |
| `Tabs` | Wrapping `next`/`previous`, stops cleanly when it runs out of width |
| `TextInput` | Owns its text; UTF-8-safe editing, emacs chords, `mask`, `placeholder`, `max_len` |
| `Gauge` | Proportional bar, centered label that stays legible across the fill boundary |
| `Scrollbar` | Track and proportional thumb, vertical or horizontal |
| `Spinner` | Frame sets (`dot`, `line`, `bounce`, `pulse`, `points`) advanced by `tick` |

Stateful widgets are plain structs you keep in your model and mutate from
`update`, then render in `view`. `TextInput` is the only one that allocates, so
it is the only one with `init`/`deinit`.

### Text input and the cursor

`TextInput.handleKey` returns whether it consumed the key, which is how you let
the input own ordinary typing while keeping your own bindings:

```zig
if (self.input.handleKey(key) catch false) return .none;
if (key.is(.enter)) return self.submit();
```

To show a real terminal cursor, hand its position to the frame. Anything else
leaves the cursor hidden:

```zig
self.input.scrollToCursor(field.width);
self.input.render(field, frame.buffer);
frame.setCursor(self.input.cursorPosition(field));
```

## Testing

`zui.testing.Harness` runs a model against an in-memory buffer — no terminal, no
PTY, no raw mode — so app behaviour is testable in ordinary unit tests. `send`
takes raw terminal bytes, so `"jjq"` is three keypresses and `"\x1b[A"` is one
arrow key:

```zig
var h = try zui.testing.Harness(Model).init(allocator, &model, 46, 14);
defer h.deinit();

try h.send("\t\tsushi\r");        // switch tabs, type, press enter
try h.expectVisible("Order added");
try h.expectCursor(.{ .x = 3, .y = 2 });
try h.expectStillRunning();
```

Available: `send`, `press`, `pressWith`, `tick`, `resize`, `render`, `snapshot`,
`expectScreen`, `expectVisible`, `expectNotVisible`, `expectRow`,
`expectCursor`, `expectQuit`, `expectStillRunning`, and `debugPrint` for dumping
the screen mid-test. A failing `expectVisible` prints the whole screen, which is
usually enough to see what went wrong.

For single widgets, `expectRender` compares against text art:

```zig
try zui.testing.expectRender(allocator, 6, 3, zui.Block{},
    \\┌────┐
    \\│    │
    \\└────┘
);
```

Trailing blank rows and trailing spaces are trimmed on both sides, so the
expected art only needs the characters you care about.

The demo can also render a frame straight to stdout, which needs no TTY:

```sh
just screenshot order
```

## Layout

`split` divides a `Rect` into slots. Fixed sizes are satisfied first, then
leftover space is shared among `.fill` slots; if the constraints overflow, slots
are clipped from the end.

```zig
const areas = try zui.split(allocator, frame.area, .vertical, &.{
    .{ .length = 3 },   // header
    .fill,              // body takes what's left
    .{ .length = 1 },   // footer
});
defer allocator.free(areas);
```

## Widgets

A widget is anything with `render(self, area: Rect, buf: *Buffer) void` — the
four built-ins are just the ones that ship with the library, and your own types
work the same way with no interface to implement.

`Block` draws a border and title; call `block.innerArea(area)` to get the region
inside it for content. `List` handles selection highlighting and has
`scrollToSelected(height)` to keep the cursor visible. `Gauge` draws a
proportional bar with an optional centered label.

## Rendering model

Each frame, `view` draws into a fresh buffer. `Terminal.draw` compares it to
what's on screen, emits escape sequences only for changed cells, skips cursor
moves between horizontally adjacent cells, and re-emits an SGR sequence only
when the style actually changes. Then the buffers swap.

Writes outside the buffer bounds are silently dropped, so widgets can draw
without bounds arithmetic at every call site.

## Known gaps

Worth knowing before you build on this:

- **Wide-character coverage is partial.** `text.zig` handles the East Asian and
  common emoji ranges, not the full Unicode width tables, and there is no
  grapheme clustering — so a base character plus combining marks is measured per
  codepoint, and emoji ZWJ sequences (family emoji, skin-tone modifiers) will
  measure short.
- **No mouse input** — the event parser handles keys only.
- **Resize is polled**, not driven by `SIGWINCH`, so it lands on the next tick
  rather than immediately.
- **`Cmd` is an enum**, so there are no async commands or message passing the way
  Bubbletea has them. Widening it to a tagged union carrying user messages is the
  natural next step, and the one that most changes the API.
- **`Paragraph` wrapping is greedy** and breaks on spaces only — no hyphenation
  and no CJK line-breaking rules.
- **`Table` lays out at most 16 columns** (`Table.max_columns`) so that rendering
  needs no allocator; extra columns are ignored rather than reported.
- **POSIX only.** Raw mode and size queries go through `termios` and `ioctl`, so
  Windows needs a separate backend.
- **The terminal backend is unverified by tests.** Everything above it is covered
  headlessly through the harness, but raw mode, the alternate screen and the
  escape output are only exercised by actually running the demo.
