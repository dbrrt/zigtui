# IncidentCard

`IncidentCard`: one outage, with how bad it is, how far it is, who leads
and what happened last.

![IncidentCard](../screenshots/incident_card.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawIncidentCard(s: *Stage) !void {
    try s.widget(zui.ops.IncidentCard{
        .title = "Orders reach the kitchen twice",
        .severity = 2,
        .state = .monitoring,
        .elapsed_ms = 4_020_000,
        .lead = "Grace",
        .affected = "orders, payments",
        .updates = &.{
            .{ .time = "19:42", .text = "Retries are off. No double orders for ten minutes." },
            .{ .time = "19:20", .text = "The queue sent an order again when the kitchen was slow to answer." },
        },
    });
}
```

## Reference

From [`src/widget/incident_card.zig`](../../src/widget/incident_card.zig).

```zig
pub const IncidentCard = struct {
    title: []const u8,
    /// 1 is the worst.
    severity: u8 = 3,
    state: State = .investigating,
    elapsed_ms: u64 = 0,
    lead: []const u8 = "",
    affected: []const u8 = "",
    /// The latest first.
    updates: []const IncidentUpdate = &.{},
    borders: BorderSet = .rounded,
    style: Style = .{},
    title_style: Style = Style.default.withBold(),
    urgent_style: Style = Style.default.withFg(.red),
    done_style: Style = Style.default.withFg(.green),
    meta_style: Style = Style.default.withDim(),

    pub const State = enum { investigating, identified, monitoring, resolved };

    pub fn render(self: IncidentCard, area: Rect, buf: *Buffer) void;
};

pub const IncidentUpdate = struct {
    time: []const u8,
    author: []const u8 = "",
    text: []const u8,
};
```
