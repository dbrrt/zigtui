# BlackboardView

`BlackboardView`: shared multi-agent key-value workspace highlighting the
most recent writer agent, revision counters, and freshly mutated keys.

![BlackboardView](../screenshots/blackboard_view.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawBlackboardView(s: *Stage) !void {
    try s.widget(zui.ai.BlackboardView{
        .title = "Service Blackboard",
        .selected = 1,
        .entries = &.{
            .{ .key = "covers", .value = "48", .writer = "host", .revision = 3 },
            .{ .key = "allergen_alert", .value = "Table 6: shellfish", .writer = "intake", .revision = 2, .fresh = true },
            .{ .key = "catch_of_day", .value = "Turbot 6.4kg", .writer = "pantry", .revision = 5, .fresh = true },
            .{ .key = "pairing_flight", .value = "Chablis / Barolo", .writer = "somm", .revision = 4 },
        },
    });
}
```

## Reference

From [`src/widget/blackboard_view.zig`](../../src/widget/blackboard_view.zig).

```zig
pub const BlackboardView = struct {
    title: []const u8 = "Agent Blackboard",
    entries: []const BlackboardEntry = &.{},
    selected: usize = 0,
    show_header: bool = true,
    empty_text: []const u8 = "Blackboard empty",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    fresh_accent_style: Style = Style.default.withFg(.yellow).withBold(),
    writer_info_style: Style = Style.default.withFg(.magenta),
    rev_warning_style: Style = Style.default.withFg(.cyan),
    key_success_style: Style = Style.default.withFg(.green).withBold(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn totalRevisions(self: BlackboardView) u64;

    pub fn freshCount(self: BlackboardView) usize;

    pub fn handleKey(self: *BlackboardView, key: Key) bool;

    pub fn handleMouse(self: *BlackboardView, event: MouseEvent, area: Rect) bool;

    pub fn render(self: BlackboardView, area: Rect, buf: *Buffer) void;
};

pub const BlackboardEntry = struct {
    key: []const u8,
    value: []const u8,
    writer: []const u8,
    revision: u32 = 1,
    fresh: bool = false,
};
```
