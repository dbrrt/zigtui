# AlertList

`AlertList`: alerts that fire, the worst first, to acknowledge or to
silence.

![AlertList](../screenshots/alert_list.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawAlertList(s: *Stage) !void {
    try s.widget(zui.ops.AlertList{
        .alerts = &.{
            .{ .name = "Orders wait too long", .level = .danger, .value = "31m > 20m", .source = "kitchen", .age_ms = 340_000 },
            .{ .name = "Fridge is warm", .level = .danger, .value = "9° > 7°", .source = "cellar", .age_ms = 5_400_000, .acknowledged = true },
            .{ .name = "Few clean plates", .value = "12 < 40", .source = "wash", .age_ms = 900_000 },
            .{ .name = "Printer is offline", .level = .info, .source = "bar", .age_ms = 60_000 },
            .{ .name = "Backup is late", .value = "26h > 24h", .source = "office", .age_ms = 7_200_000, .silenced = true },
        },
    });
}
```

## Reference

From [`src/widget/alert_list.zig`](../../src/widget/alert_list.zig).

```zig
pub const AlertList = struct {
    alerts: []const AlertItem = &.{},
    /// Counted in the order on screen, see `alertAt`.
    selected: usize = 0,
    offset: usize = 0,
    request: ?Request = null,
    focused: bool = true,
    style: Style = .{},
    name_style: Style = Style.default.withBold(),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    /// With indices into `alerts`.
    pub const Request = union(enum) { acknowledge: usize, silence: usize, open: usize };

    /// What was asked for, once.
    pub fn takeRequest(self: *AlertList) ?Request;

    /// The index in `alerts` of a row.
    pub fn alertAt(self: AlertList, row: usize) ?usize;

    /// `a` acknowledges, `s` silences and Enter opens an alert.
    pub fn handleKey(self: *AlertList, key: Key, area: Rect) bool;

    /// A click selects, a double click opens, and the wheel scrolls.
    pub fn handleMouse(self: *AlertList, event: MouseEvent, area: Rect) bool;

    pub fn render(self: AlertList, area: Rect, buf: *Buffer) void;
};

pub const AlertItem = struct {
    name: []const u8,
    level: Level = .warning,
    /// What is measured and what is allowed, such as `94% > 90%`.
    value: []const u8 = "",
    source: []const u8 = "",
    age_ms: u64 = 0,
    acknowledged: bool = false,
    silenced: bool = false,
};
```
