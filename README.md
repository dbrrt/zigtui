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
just test         # or: zig build test — 24 tests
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
        const text = std.fmt.bufPrint(&buf, "count: {d}", .{self.count}) catch return;

        const block = zui.Block{ .title = " counter ", .borders = .rounded };
        block.render(frame.area, frame.buffer);

        const p = zui.Paragraph{ .text = text, .alignment = .center };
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
| `buffer.zig` | `Cell` and `Buffer`: the draw target, plus frame-to-frame diffing |
| `event.zig` | `Event`, `Key`, and the ANSI escape parser (arrows, function keys, ctrl/alt/shift, UTF-8) |
| `terminal.zig` | Raw mode, alternate screen, resize detection, diff-to-ANSI rendering |
| `widget.zig` | `Block`, `Paragraph`, `List`, `Gauge` |
| `app.zig` | The `run` loop, `Cmd`, `Frame` |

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

- **Wide characters** — CJK glyphs and emoji are counted as one column, so they
  will misalign. `displayWidth` in `widget.zig` is where that gets fixed.
- **No text wrapping** — `Paragraph` splits on `\n` and clips; long lines are cut
  rather than wrapped.
- **No mouse input** — the event parser handles keys only.
- **Resize is polled**, not driven by `SIGWINCH`, so it's noticed on the next
  tick rather than immediately.
- **`Cmd` is an enum**, so there are no async commands or message passing the way
  Bubbletea has them. Growing this into a tagged union carrying user messages is
  the natural next step.
