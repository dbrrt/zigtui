# Callout

`Callout`: a titled note, tip, important, warning, or caution block with a
left accent rail and wrapped body text.

![Callout](../screenshots/callout.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawCallout(s: *Stage) !void {
    try s.widget(zui.Callout{
        .kind = .warning,
        .title = "Shellfish station",
        .body = .{ .text = "Keep prawn tongs and sesame ladles on the lower rack away from vegetarian dashi." },
    });
}
```

## Reference

From [`src/widget/callout.zig`](../../src/widget/callout.zig).

```zig
pub const Callout = struct {
    kind: CalloutKind = .note,
    title: []const u8 = "",
    body: Content = .{ .text = "" },
    show_rail: bool = true,
    style: Style = .{},
    title_style: Style = Style.default.withBold(),
    message_style: Style = .{},

    /// Rows needed to show the heading and wrapped body at `width`.
    pub fn height(self: Callout, width: u16) u16;

    pub fn render(self: Callout, area: Rect, buf: *Buffer) void;
};

pub const CalloutKind = enum {
    note,
    tip,
    important,
    warning,
    caution,

    pub fn icon(self: CalloutKind) []const u8;

    pub fn label(self: CalloutKind) []const u8;

    pub fn color(self: CalloutKind) Color;
};
```
