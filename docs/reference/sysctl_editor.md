# SysctlEditor

`SysctlEditor`: hierarchical kernel parameter browser (`net.*`, `vm.*`,
`fs.*`, `kernel.*`) marking runtime values modified from compiled defaults.

![SysctlEditor](../screenshots/sysctl_editor.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawSysctlEditor(s: *Stage) !void {
    try s.widget(zui.sys.SysctlEditor{
        .title = "sysctl: 99-bistro.conf",
        .tunables = &.{
            .{ .oid_key = "net.ipv4.tcp_congestion_control", .current_value = "bbr", .default_value = "cubic", .modified = true, .persisted_conf = true },
            .{ .oid_key = "vm.swappiness", .current_value = "10", .default_value = "60", .modified = true, .persisted_conf = false },
            .{ .oid_key = "fs.file-max", .current_value = "2097152", .default_value = "2097152", .modified = false, .persisted_conf = true },
        },
    });
}
```

## Reference

From [`src/widget/sysctl_editor.zig`](../../src/widget/sysctl_editor.zig).

```zig
pub const SysctlEditor = struct {
    title: []const u8 = "sysctl: /etc/sysctl.d/99-bistro.conf",
    tunables: []const SysctlTunableRow = &.{},
    selected: usize = 0,
    apply_requested: ?usize = null,
    show_defaults: bool = true,
    show_persist_flag: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No sysctl kernel parameters",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    default_success_style: Style = Style.default.withFg(.green),
    modified_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    volatile_danger_style: Style = Style.default.withFg(.red).withBold(),
    value_info_style: Style = Style.default.withFg(.cyan).withBold(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn modifiedCount(self: SysctlEditor) usize;

    pub fn takeApply(self: *SysctlEditor) ?usize;

    pub fn handleKey(self: *SysctlEditor, key: Key) bool;

    pub fn handleMouse(self: *SysctlEditor, event: MouseEvent, area: Rect) bool;

    pub fn render(self: SysctlEditor, area: Rect, buf: *Buffer) void;
};

pub const SysctlTunableRow = struct {
    oid_key: []const u8,
    current_value: []const u8,
    default_value: []const u8 = "",
    modified: bool = false,
    persisted_conf: bool = true,
};
```
