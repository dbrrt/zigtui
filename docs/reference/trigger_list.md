# TriggerList

`TriggerList`: table triggers and stored routines table displaying timing
(`BEFORE` / `AFTER` / `INSTEAD OF`), firing events, enabled state, and body.

![TriggerList](../screenshots/trigger_list.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawTriggerList(s: *Stage) !void {
    try s.widget(zui.db.TriggerList{
        .table_title = "Triggers: public.orders",
        .triggers = &.{
            .{ .trigger_name = "trg_touch_updated_at", .timing = .before, .events_spec = "UPD", .function_call = "set_updated_at()", .enabled = true },
            .{ .trigger_name = "trg_emit_kds_ticket", .timing = .after, .events_spec = "INS", .function_call = "notify_kds_bus()", .enabled = true },
            .{ .trigger_name = "trg_legacy_pantry", .timing = .after, .events_spec = "DEL", .function_call = "sync_old_pantry()", .enabled = false },
        },
    });
}
```

## Reference

From [`src/widget/trigger_list.zig`](../../src/widget/trigger_list.zig).

```zig
pub const TriggerList = struct {
    table_title: []const u8 = "Triggers: public.orders",
    triggers: []const TableTriggerRow = &.{},
    selected: usize = 0,
    toggle_requested: ?usize = null,
    show_events: bool = true,
    show_bodies: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No triggers attached to table",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    enabled_success_style: Style = Style.default.withFg(.green),
    disabled_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    timing_info_style: Style = Style.default.withFg(.cyan).withBold(),
    event_accent_style: Style = Style.default.withFg(.magenta),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn timingTag(t: TriggerTiming) []const u8;

    pub fn disabledCount(self: TriggerList) usize;

    pub fn takeToggle(self: *TriggerList) ?usize;

    pub fn handleKey(self: *TriggerList, key: Key) bool;

    pub fn handleMouse(self: *TriggerList, event: MouseEvent, area: Rect) bool;

    pub fn render(self: TriggerList, area: Rect, buf: *Buffer) void;
};

pub const TriggerTiming = enum {
    before,
    after,
    instead_of,
};

pub const TableTriggerRow = struct {
    trigger_name: []const u8,
    timing: TriggerTiming = .before,
    events_spec: []const u8 = "INS|UPD",
    function_call: []const u8,
    enabled: bool = true,
};
```
