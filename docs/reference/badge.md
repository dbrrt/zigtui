# Badge

`Badge`: a short colored label, for counts and states.

`Level` is what badges, alerts and toasts have in common.

![Badge](../screenshots/badge.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawBadge(s: *Stage) !void {
    var x: u16 = 0;
    for ([_]zui.Badge{
        .{ .label = "open", .level = .success },
        .{ .label = "late", .count = 3, .level = .danger },
        .{ .label = "draft" },
        .{ .label = "v0.1", .variant = .outline, .level = .info },
    }) |badge| {
        badge.render(s.at(x, 0, badge.width(), 1), s.buf);
        x += badge.width() + 1;
    }
}
```

## Reference

From [`src/widget/badge.zig`](../../src/widget/badge.zig).

```zig
pub const Badge = struct {
    label: []const u8 = "",
    /// Shown after the label, shortened from a thousand on.
    count: ?u64 = null,
    level: Level = .neutral,
    /// `outline` colors the text instead of the background.
    variant: enum { solid, outline } = .solid,
    /// Replaces the colors of the level.
    style: ?Style = null,

    pub fn width(self: Badge) u16;

    pub fn render(self: Badge, area: Rect, buf: *Buffer) void;
};

/// How good or bad some news is.
pub const Level = enum {
    neutral,
    info,
    success,
    warning,
    danger,

    pub fn symbol(self: Level) []const u8;

    pub fn color(self: Level) style_mod.Color;
};
```
