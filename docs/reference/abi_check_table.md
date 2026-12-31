# AbiCheckTable

`AbiCheckTable`: shared-library ABI compatibility table flagging struct size
shifts, vtable reordering, and symbol versioning changes.

![AbiCheckTable](../screenshots/abi_check_table.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawAbiCheckTable(s: *Stage) !void {
    try s.widget(zui.dev.AbiCheckTable{
        .soname = "libsauce.so.1 -> .so.2",
        .findings = &.{
            .{ .symbol = "SauceBatch", .change_kind = "size-shift", .detail = "24->32B", .severity = .breaking },
            .{ .symbol = "OvenVtable", .change_kind = "slot-swap", .detail = "#2<->#3", .severity = .breaking },
            .{ .symbol = "brixClamp", .change_kind = "align-grow", .detail = "4->8B", .severity = .warning },
            .{ .symbol = "whiskSimd_v2", .change_kind = "symver-add", .detail = "SAUCE_2", .severity = .compatible },
        },
    });
}
```

## Reference

From [`src/widget/abi_check_table.zig`](../../src/widget/abi_check_table.zig).

```zig
pub const AbiCheckTable = struct {
    soname: []const u8 = "libapp.so.1 -> .so.2",
    findings: []const AbiFindingRow = &.{},
    selected: usize = 0,
    diff_requested: ?usize = null,
    show_details: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No ABI differences found",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    ok_success_style: Style = Style.default.withFg(.green).withBold(),
    warn_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    break_danger_style: Style = Style.default.withFg(.red).withBold(),
    kind_info_style: Style = Style.default.withFg(.cyan),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn severityBadge(s: AbiBreakSeverity) []const u8;

    pub fn breakingCount(self: AbiCheckTable) usize;

    pub fn takeDiff(self: *AbiCheckTable) ?usize;

    pub fn handleKey(self: *AbiCheckTable, key: Key) bool;

    pub fn handleMouse(self: *AbiCheckTable, event: MouseEvent, area: Rect) bool;

    pub fn render(self: AbiCheckTable, area: Rect, buf: *Buffer) void;
};

pub const AbiBreakSeverity = enum {
    compatible,
    warning,
    breaking,
};

pub const AbiFindingRow = struct {
    symbol: []const u8,
    change_kind: []const u8,
    detail: []const u8 = "",
    severity: AbiBreakSeverity = .compatible,
};
```
