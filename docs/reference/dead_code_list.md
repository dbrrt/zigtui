# DeadCodeList

`DeadCodeList`: unreferenced symbols, unused imports, and unreachable branches
grouped by module with safe-prune selection markers.

![DeadCodeList](../screenshots/dead_code_list.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawDeadCodeList(s: *Stage) !void {
    try s.widget(zui.code.DeadCodeList{
        .title = "Dead Code Audit",
        .selected = 0,
        .items = &.{
            .{ .module = "sauce", .symbol = "legacyRouxRatio", .kind = .unused_symbol, .line = 48, .prune_checked = true },
            .{ .module = "stock", .symbol = "std.ascii", .kind = .unused_import, .line = 4, .prune_checked = true },
            .{ .module = "menu", .symbol = "else => unreachable", .kind = .unreachable_branch, .line = 112, .prune_checked = false },
            .{ .module = "pastry", .symbol = "stale_grams", .kind = .dead_field, .line = 29, .prune_checked = true },
        },
    });
}
```

## Reference

From [`src/widget/dead_code_list.zig`](../../src/widget/dead_code_list.zig).

```zig
pub const DeadCodeList = struct {
    title: []const u8 = "Dead Code Audit",
    items: []const DeadCodeItem = &.{},
    selected: usize = 0,
    toggle_requested: ?usize = null,
    prune_requested: bool = false,
    show_module: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No unreferenced symbols",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    checked_success_style: Style = Style.default.withFg(.green).withBold(),
    import_info_style: Style = Style.default.withFg(.cyan),
    branch_danger_style: Style = Style.default.withFg(.red).withBold(),
    sym_warning_style: Style = Style.default.withFg(.yellow),
    module_accent_style: Style = Style.default.withFg(.magenta),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn checkedCount(self: DeadCodeList) usize;

    pub fn takeToggle(self: *DeadCodeList) ?usize;

    pub fn takePrune(self: *DeadCodeList) bool;

    pub fn kindTag(k: DeadCodeKind) []const u8;

    pub fn handleKey(self: *DeadCodeList, key: Key) bool;

    pub fn handleMouse(self: *DeadCodeList, event: MouseEvent, area: Rect) bool;

    pub fn render(self: DeadCodeList, area: Rect, buf: *Buffer) void;
};

pub const DeadCodeKind = enum {
    unused_symbol,
    unused_import,
    unreachable_branch,
    dead_field,
};

pub const DeadCodeItem = struct {
    module: []const u8,
    symbol: []const u8,
    kind: DeadCodeKind = .unused_symbol,
    line: u32 = 1,
    prune_checked: bool = true,
};
```
