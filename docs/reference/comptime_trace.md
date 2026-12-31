# ComptimeTrace

`ComptimeTrace`: compile-time evaluation call tree showing memoized generic
instantiations, branch-quota step count, and evaluated value result.

![ComptimeTrace](../screenshots/comptime_trace.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawComptimeTrace(s: *Stage) !void {
    try s.widget(zui.dev.ComptimeTrace{
        .title = "Comptime Trace",
        .branch_quota = 1000,
        .nodes = &.{
            .{ .expr = "SauceGrid(f32, 4)", .result = "type", .quota_steps = 210, .depth = 0 },
            .{ .expr = "@typeInfo(f32)", .result = ".float", .quota_steps = 12, .depth = 1 },
            .{ .expr = "brixLut(256)", .result = "[256]u16", .quota_steps = 384, .depth = 1 },
            .{ .expr = "SauceGrid(f32, 4)", .result = "type", .quota_steps = 210, .depth = 1, .memoized = true },
        },
    });
}
```

## Reference

From [`src/widget/comptime_trace.zig`](../../src/widget/comptime_trace.zig).

```zig
pub const ComptimeTrace = struct {
    title: []const u8 = "Comptime Trace",
    branch_quota: u32 = 1000,
    nodes: []const ComptimeEvalNode = &.{},
    selected: usize = 0,
    inspect_requested: ?usize = null,
    show_quotas: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No comptime evaluations",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    memo_success_style: Style = Style.default.withFg(.green).withBold(),
    heavy_warning_style: Style = Style.default.withFg(.yellow),
    val_info_style: Style = Style.default.withFg(.cyan),
    tree_accent_style: Style = Style.default.withFg(.magenta),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn totalQuotaUsed(self: ComptimeTrace) u64;

    pub fn takeInspect(self: *ComptimeTrace) ?usize;

    pub fn handleKey(self: *ComptimeTrace, key: Key) bool;

    pub fn handleMouse(self: *ComptimeTrace, event: MouseEvent, area: Rect) bool;

    pub fn render(self: ComptimeTrace, area: Rect, buf: *Buffer) void;
};

pub const ComptimeEvalNode = struct {
    expr: []const u8,
    result: []const u8 = "",
    quota_steps: u32 = 0,
    depth: u8 = 0,
    memoized: bool = false,
};
```
