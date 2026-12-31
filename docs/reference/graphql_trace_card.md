# GraphqlTraceCard

`GraphqlTraceCard`: federated GraphQL resolver execution waterfall exposing
N+1 resolver fan-out counts, subgraph hops, span durations, and field errors.

![GraphqlTraceCard](../screenshots/graphql_trace_card.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawGraphqlTraceCard(s: *Stage) !void {
    try s.widget(zui.net.GraphqlTraceCard{
        .operation_title = "GQL DinnerTicketDetail (46ms)",
        .total_duration_ms = 46,
        .spans = &.{
            .{ .field_path = "Query.ticket", .subgraph_name = "orders", .start_ms = 0, .duration_ms = 7, .fanout_calls = 1 },
            .{ .field_path = "Course.winePairing", .subgraph_name = "cellar", .start_ms = 7, .duration_ms = 31, .fanout_calls = 14 },
            .{ .field_path = "Ticket.allergenCheck", .subgraph_name = "pantry", .start_ms = 38, .duration_ms = 8, .fanout_calls = 2, .has_error = true },
        },
    });
}
```

## Reference

From [`src/widget/graphql_trace_card.zig`](../../src/widget/graphql_trace_card.zig).

```zig
pub const GraphqlTraceCard = struct {
    operation_title: []const u8 = "GQL query DinnerTicketDetail (48ms)",
    total_duration_ms: u32 = 48,
    spans: []const GraphqlResolverSpan = &.{},
    selected: usize = 0,
    drill_requested: ?usize = null,
    show_subgraphs: bool = true,
    show_waterfall: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No GraphQL resolver spans",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    fast_success_style: Style = Style.default.withFg(.green),
    nplus1_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    error_danger_style: Style = Style.default.withFg(.red).withBold(),
    subgraph_info_style: Style = Style.default.withFg(.cyan),
    track_style: Style = Style.default.withDim(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn nPlusOneCount(self: GraphqlTraceCard) usize;

    pub fn takeDrill(self: *GraphqlTraceCard) ?usize;

    pub fn handleKey(self: *GraphqlTraceCard, key: Key) bool;

    pub fn handleMouse(self: *GraphqlTraceCard, event: MouseEvent, area: Rect) bool;

    pub fn render(self: GraphqlTraceCard, area: Rect, buf: *Buffer) void;
};

pub const GraphqlResolverSpan = struct {
    field_path: []const u8,
    subgraph_name: []const u8 = "monolith",
    start_ms: u32 = 0,
    duration_ms: u32 = 1,
    fanout_calls: u16 = 1,
    has_error: bool = false,
};
```
