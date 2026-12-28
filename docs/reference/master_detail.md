# MasterDetail

`MasterDetail`: a list next to the record it selects, or one at a time
where there is no room for both.

It only gives the areas and draws the line between them.

![MasterDetail](../screenshots/master_detail.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawMasterDetail(s: *Stage) !void {
    const view = try s.keep(@as(zui.MasterDetail, .{ .min_width = 30 }));
    const at = view.areas(s.area);
    try s.show(view, s.area);
    _ = try s.on(at.master, zui.List{ .items = &.{ "Order 41", "Order 42", "Order 43" }, .selected = 1 });
    _ = try s.on(at.detail, zui.KeyValues{ .entries = &.{ .{ .label = "Table", .value = "7" }, .{ .label = "Items", .value = "2 Ramen, Tea" }, .{ .label = "State", .value = "cooking" } } });
}
```

## Reference

From [`src/widget/master_detail.zig`](../../src/widget/master_detail.zig).

```zig
pub const MasterDetail = struct {
    /// Width of the list, when both are shown.
    master: geometry.Constraint = .{ .percentage = 35 },
    /// Both are shown from this width on.
    min_width: u16 = 60,
    /// Which one is shown alone, and has the focus.
    pane: Pane = .master,
    style: Style = Style.default.withDim(),

    pub const Pane = enum { master, detail };

    pub const Areas = struct { master: Rect = .{}, divider: Rect = .{}, detail: Rect = .{} };

    pub fn isSplit(self: MasterDetail, area: Rect) bool;

    /// Empty for the one that is not shown.
    pub fn areas(self: MasterDetail, area: Rect) Areas;

    /// Enter goes to the record, and Escape back to the list. Give the key to
    /// the widget in the pane first. Returns whether it was consumed.
    pub fn handleKey(self: *MasterDetail, key: Key) bool;

    /// A left press goes to the pane under it. It is not consumed, so that
    /// the widget there gets it too.
    pub fn handleMouse(self: *MasterDetail, event: MouseEvent, area: Rect) void;

    pub fn render(self: MasterDetail, area: Rect, buf: *Buffer) void;
};
```
