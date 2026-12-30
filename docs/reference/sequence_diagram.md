# SequenceDiagram

`SequenceDiagram`: messages between parties from the top down, each an
arrow from the column of one to the column of the other.

![SequenceDiagram](../screenshots/sequence_diagram.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawSequenceDiagram(s: *Stage) !void {
    try s.widget(zui.net.SequenceDiagram{
        .parties = &.{ "guest", "waiter", "kitchen" },
        .selected = 2,
        .messages = &.{
            .{ .from = 0, .to = 1, .label = "order" },
            .{ .from = 1, .to = 2, .label = "ramen" },
            .{ .from = 2, .to = 2, .label = "cook" },
            .{ .from = 2, .to = 1, .label = "ready", .kind = .answer },
            .{ .from = 1, .to = 0, .label = "served", .kind = .answer },
            .{ .from = 0, .to = 1, .label = "pay" },
            .{ .from = 1, .to = 0, .label = "declined", .kind = .failed },
        },
    });
}
```

## Reference

From [`src/widget/sequence_diagram.zig`](../../src/widget/sequence_diagram.zig).

```zig
pub const SequenceDiagram = struct {
    parties: []const []const u8 = &.{},
    messages: []const SequenceMessage = &.{},
    selected: usize = 0,
    offset: usize = 0,
    focused: bool = true,
    style: Style = .{},
    party_style: Style = Style.default.withBold(),
    line_style: Style = Style.default.withDim(),
    call_style: Style = Style.default.withFg(.blue),
    answer_style: Style = Style.default.withFg(.green),
    failed_style: Style = Style.default.withFg(.red),
    selected_style: Style = Style.default.withReverse(),

    pub fn handleKey(self: *SequenceDiagram, key: Key, area: Rect) bool;

    /// A click selects, and the wheel scrolls.
    pub fn handleMouse(self: *SequenceDiagram, event: MouseEvent, area: Rect) bool;

    pub fn render(self: SequenceDiagram, area: Rect, buf: *Buffer) void;
};

pub const SequenceMessage = struct {
    /// Indices of `parties`. The same one twice is a note to itself.
    from: usize,
    to: usize,
    label: []const u8 = "",
    kind: enum { call, answer, failed } = .call,
};
```
