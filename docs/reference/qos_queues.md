# QosQueues

`QosQueues`: traffic-control (`tc`/`HTB`/`fq_codel`/`CAKE`) class tree
displaying rate/ceil limits, backlog packets, packet drops, and ECN marks.

![QosQueues](../screenshots/qos_queues.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawQosQueues(s: *Stage) !void {
    try s.widget(zui.net.QosQueues{
        .dev_title = "tc QoS Classes (wan0 HTB)",
        .classes = &.{
            .{ .class_handle = "1:1(root)", .qdisc = .htb_class, .rate_ceil_label = "500/500M", .backlog_pkts = 0 },
            .{ .class_handle = "1:10(pos-rt)", .qdisc = .fq_codel, .rate_ceil_label = "150/400M", .backlog_pkts = 2, .ecn_marks = 5, .depth = 1 },
            .{ .class_handle = "1:30(backup)", .qdisc = .cake, .rate_ceil_label = "50/200M", .backlog_pkts = 41, .drops = 18, .depth = 1 },
        },
    });
}
```

## Reference

From [`src/widget/qos_queues.zig`](../../src/widget/qos_queues.zig).

```zig
pub const QosQueues = struct {
    dev_title: []const u8 = "tc QoS Classes (wan0 HTB)",
    classes: []const QosClassRow = &.{},
    selected: usize = 0,
    inspect_requested: ?usize = null,
    show_ecn: bool = true,
    show_rates: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No tc QoS qdisc classes",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    clean_success_style: Style = Style.default.withFg(.green),
    ecn_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    drop_danger_style: Style = Style.default.withFg(.red).withBold(),
    rate_info_style: Style = Style.default.withFg(.cyan),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn qdiscTag(q: QdiscSchedulerKind) []const u8;

    pub fn totalDrops(self: QosQueues) u64;

    pub fn takeInspect(self: *QosQueues) ?usize;

    pub fn handleKey(self: *QosQueues, key: Key) bool;

    pub fn handleMouse(self: *QosQueues, event: MouseEvent, area: Rect) bool;

    pub fn render(self: QosQueues, area: Rect, buf: *Buffer) void;
};

pub const QdiscSchedulerKind = enum {
    htb_class,
    fq_codel,
    cake,
    prio,
};

pub const QosClassRow = struct {
    class_handle: []const u8,
    qdisc: QdiscSchedulerKind = .fq_codel,
    rate_ceil_label: []const u8 = "50/200M",
    backlog_pkts: u16 = 0,
    drops: u32 = 0,
    ecn_marks: u32 = 0,
    depth: u8 = 0,
};
```
