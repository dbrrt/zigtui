# SlowQueryList

`SlowQueryList`: kinds of queries by the time they take together, with how
often they run and how long one takes.

![SlowQueryList](../screenshots/slow_query_list.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawSlowQueryList(s: *Stage) !void {
    try s.widget(zui.db.SlowQueryList{
        .queries = &.{
            .{ .query = "select … from orders where table_id = ?", .calls = 84_000, .mean_ms = 12 },
            .{ .query = "select … from orders join tables …", .calls = 310, .mean_ms = 1460 },
            .{ .query = "update orders set served_at = ? …", .calls = 21_000, .mean_ms = 6 },
            .{ .query = "insert into receipts …", .calls = 9200, .mean_ms = 4 },
            .{ .query = "select … from menu", .calls = 120_000, .mean_ms = 0.2 },
        },
    });
}
```

## Reference

From [`src/widget/slow_query_list.zig`](../../src/widget/slow_query_list.zig).

```zig
pub const SlowQueryList = struct {
    queries: []const QueryStat = &.{},
    selected: usize = 0,
    offset: usize = 0,
    picked: ?usize = null,
    /// One that takes longer than this is marked.
    slow_ms: f64 = 100,
    focused: bool = true,
    style: Style = .{},
    bar_style: Style = Style.default.withFg(.blue),
    slow_style: Style = Style.default.withFg(.red),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn takePicked(self: *SlowQueryList) ?usize;

    /// Enter opens a query.
    pub fn handleKey(self: *SlowQueryList, key: Key, area: Rect) bool;

    /// A double click opens a query, and the wheel scrolls.
    pub fn handleMouse(self: *SlowQueryList, event: MouseEvent, area: Rect) bool;

    pub fn render(self: SlowQueryList, area: Rect, buf: *Buffer) void;
};

pub const QueryStat = struct {
    /// The query with its values left out.
    query: []const u8,
    calls: f64 = 0,
    mean_ms: f64 = 0,

    pub fn total(self: QueryStat) f64;
};
```
