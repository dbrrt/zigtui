# Flamegraph

`Flamegraph`: where a program spends its time, from samples of its stack.

`FlameFrame.fromFolded` reads the "folded" format that most profilers can
write, one line per stack: `main;cook;stir 42`.

![Flamegraph](../screenshots/flamegraph.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawFlamegraph(s: *Stage) !void {
    const frames = try zui.FlameFrame.fromFolded(s.arena, "main;serve;order;parse 14\nmain;serve;order;save 22\nmain;serve;order 6\nmain;serve;menu;render 18\nmain;serve 4\nmain;idle 9\nmain;cook;stir 12\nmain;cook;chop 15\n");
    try s.widget(zui.Flamegraph{ .frames = frames, .selected = 7, .focused = true });
}
```

## Reference

From [`src/widget/flamegraph.zig`](../../src/widget/flamegraph.zig).

```zig
pub const Flamegraph = struct {
    /// Each caller before its callees.
    frames: []const FlameFrame,
    selected: usize = 0,
    /// The frame that takes the whole width.
    zoomed: ?usize = null,
    /// First depth shown.
    offset: usize = 0,
    /// Marks the frames whose name contains it. `/` starts typing.
    filter: Filter = .{},
    typing: bool = false,
    focused: bool = false,
    label_style: Style = Style.default.withFg(.black),
    selected_style: Style = Style.default.withReverse().withBold(),
    match_style: Style = Style.default.withFg(.black).withBg(.magenta),
    detail_style: Style = Style.default.withDim(),
    colors: []const style_mod.Color = &.{ .rgbOf(245, 158, 66), .rgbOf(240, 120, 60), .rgbOf(250, 190, 80), .rgbOf(230, 95, 70), .rgbOf(245, 210, 110) },

    /// Up goes to the caller, Down to a callee, and Left and Right to the
    /// ones beside it. Enter zooms in and Escape out. `/` searches, and n
    /// goes to the next match. Returns whether the key was consumed.
    pub fn handleKey(self: *Flamegraph, key: Key, area: Rect) bool;

    /// A left press selects, and a second one zooms. The wheel scrolls.
    /// Returns whether the event was consumed.
    pub fn handleMouse(self: *Flamegraph, event: MouseEvent, area: Rect) bool;

    pub fn render(self: Flamegraph, area: Rect, buf: *Buffer) void;
};

pub const FlameFrame = struct {
    name: []const u8,
    depth: u16,
    /// Samples before it, and samples with it.
    start: u64,
    value: u64,

    /// The caller owns the result, whose names point into `folded`. Lines
    /// that are not in the format are left out.
    pub fn fromFolded(gpa: std.mem.Allocator, folded: []const u8) std.mem.Allocator.Error![]FlameFrame;
};
```
