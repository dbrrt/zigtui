# PrintQueue

`PrintQueue`: CUPS/IPP print jobs and thermal printers table showing page
progress, paper/ribbon alerts, and pause/cancel job triggers.

![PrintQueue](../screenshots/print_queue.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawPrintQueue(s: *Stage) !void {
    try s.widget(zui.sys.PrintQueue{
        .title = "Chit & Receipt Printers (CUPS)",
        .jobs = &.{
            .{ .job_id = "#814", .printer_doc = "saute-epson: T12 fire", .pages_done = 1, .pages_total = 1, .state = .printing },
            .{ .job_id = "#815", .printer_doc = "pastry-star: T04 order", .pages_done = 0, .pages_total = 2, .alert_note = "PAPER", .state = .fault_paper_ink },
            .{ .job_id = "#816", .printer_doc = "front-pos: T19 check", .pages_done = 0, .pages_total = 1, .state = .queued },
        },
    });
}
```

## Reference

From [`src/widget/print_queue.zig`](../../src/widget/print_queue.zig).

```zig
pub const PrintQueue = struct {
    title: []const u8 = "CUPS / IPP Print Queue",
    jobs: []const PrintJobRow = &.{},
    selected: usize = 0,
    cancel_or_pause_requested: ?usize = null,
    show_pages: bool = true,
    show_alerts: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No CUPS/IPP print jobs queued",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    printing_success_style: Style = Style.default.withFg(.green).withBold(),
    queued_info_style: Style = Style.default.withFg(.cyan),
    paused_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    fault_danger_style: Style = Style.default.withFg(.red).withBold(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn stateBadge(st: PrintJobState) []const u8;

    pub fn alertCount(self: PrintQueue) usize;

    pub fn takeJobAction(self: *PrintQueue) ?usize;

    pub fn handleKey(self: *PrintQueue, key: Key) bool;

    pub fn handleMouse(self: *PrintQueue, event: MouseEvent, area: Rect) bool;

    pub fn render(self: PrintQueue, area: Rect, buf: *Buffer) void;
};

pub const PrintJobState = enum {
    printing,
    queued,
    paused_alert,
    fault_paper_ink,
};

pub const PrintJobRow = struct {
    job_id: []const u8,
    printer_doc: []const u8,
    pages_done: u16 = 0,
    pages_total: u16 = 1,
    alert_note: []const u8 = "",
    state: PrintJobState = .queued,
};
```
