# ContextPillBar

`ContextPillBar`: removable attachment chips (`@file`, `#symbol`, `/dir`)
above or below a prompt, with optional token weights.

![ContextPillBar](../screenshots/context_pill_bar.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawContextPillBar(s: *Stage) !void {
    try s.widget(zui.ai.ContextPillBar{
        .focused = true,
        .pills = &.{
            .{ .label = "orders.zig", .kind = .file, .tokens = 1_400 },
            .{ .label = "dispatchOrder", .kind = .symbol, .tokens = 320 },
            .{ .label = "docs/", .kind = .folder, .tokens = 2_800 },
            .{ .label = "pos-spec", .kind = .web, .tokens = 950 },
        },
    });
}
```

## Reference

From [`src/widget/context_pill_bar.zig`](../../src/widget/context_pill_bar.zig).

```zig
pub const ContextPillBar = struct {
    pills: []const ContextPill = &.{},
    selected: usize = 0,
    removed: ?usize = null,
    show_tokens: bool = true,
    focused: bool = false,
    gap: u16 = 1,
    style: Style = .{},
    accent_style: Style = Style.default.withFg(.cyan),
    badge_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    /// Index of the pill the user asked to remove, once.
    pub fn takeRemoved(self: *ContextPillBar) ?usize;

    /// Rows needed to wrap all pills at `width`.
    pub fn height(self: ContextPillBar, width: u16) u16;

    /// Left and Right move across pills; Backspace, Delete and `x` remove the
    /// selected pill.
    pub fn handleKey(self: *ContextPillBar, key: Key) bool;

    /// Clicking a pill selects it; clicking its `×` end removes it.
    pub fn handleMouse(self: *ContextPillBar, event: MouseEvent, area: Rect) bool;

    pub fn render(self: ContextPillBar, area: Rect, buf: *Buffer) void;
};

pub const ContextPill = struct {
    label: []const u8,
    kind: Kind = .file,
    tokens: ?u64 = null,

    pub const Kind = enum {
        file,
        symbol,
        folder,
        web,
        image,

        pub fn prefix(self: Kind) []const u8;
    };
};
```
