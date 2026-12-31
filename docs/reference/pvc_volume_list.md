# PvcVolumeList

`PvcVolumeList`: persistent volume claims table showing storage class,
access mode, bound PV name, used capacity `%`, and snapshot age.

![PvcVolumeList](../screenshots/pvc_volume_list.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawPvcVolumeList(s: *Stage) !void {
    try s.widget(zui.ops.PvcVolumeList{
        .namespace_title = "PVCs: pantry-storage",
        .warn_used_pct = 80,
        .claims = &.{
            .{ .claim_name = "pg-recipes-0", .storage_class = "io2", .access_mode = .rwo, .bound_pv = "pv-91a", .used_pct = 86, .snapshot_age = "12m" },
            .{ .claim_name = "menu-photos", .storage_class = "efs", .access_mode = .rwx, .bound_pv = "pv-44c", .used_pct = 54, .snapshot_age = "2h" },
            .{ .claim_name = "pos-audit", .storage_class = "gp3", .access_mode = .rox, .bound_pv = "pv-70f", .used_pct = 31, .snapshot_age = "6h" },
            .{ .claim_name = "cold-backup", .storage_class = "gp3", .access_mode = .rwo, .bound_pv = "", .used_pct = 0, .snapshot_age = "-" },
        },
    });
}
```

## Reference

From [`src/widget/pvc_volume_list.zig`](../../src/widget/pvc_volume_list.zig).

```zig
pub const PvcVolumeList = struct {
    namespace_title: []const u8 = "Persistent Volume Claims",
    warn_used_pct: u8 = 80,
    claims: []const PvcClaimRow = &.{},
    selected: usize = 0,
    snapshot_requested: ?usize = null,
    show_bound_pv: bool = true,
    show_snapshot_age: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No PVC claims found",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    healthy_success_style: Style = Style.default.withFg(.green),
    full_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    unbound_danger_style: Style = Style.default.withFg(.red).withBold(),
    class_info_style: Style = Style.default.withFg(.cyan),
    track_style: Style = Style.default.withDim(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn modeLabel(m: PvcAccessMode) []const u8;

    pub fn unboundCount(self: PvcVolumeList) usize;

    pub fn takeSnapshot(self: *PvcVolumeList) ?usize;

    pub fn handleKey(self: *PvcVolumeList, key: Key) bool;

    pub fn handleMouse(self: *PvcVolumeList, event: MouseEvent, area: Rect) bool;

    pub fn render(self: PvcVolumeList, area: Rect, buf: *Buffer) void;
};

pub const PvcAccessMode = enum {
    rwo,
    rwx,
    rox,
};

pub const PvcClaimRow = struct {
    claim_name: []const u8,
    storage_class: []const u8 = "gp3",
    access_mode: PvcAccessMode = .rwo,
    bound_pv: []const u8 = "",
    used_pct: u8 = 0,
    snapshot_age: []const u8 = "1h",
};
```
