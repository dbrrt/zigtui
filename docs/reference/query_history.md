# QueryHistory

`QueryHistory`: queries that ran before, on one line each, to find one and
run it again.

![QueryHistory](../screenshots/query_history.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawQueryHistory(s: *Stage) !void {
    try s.widget(zui.db.QueryHistory{
        .filter = "orders",
        .selected = 1,
        .queries = &.{
            .{ .sql = "select id, table_id\n  from orders\n where served_at is null", .ms = 14, .rows = 38, .age = "2m" },
            .{ .sql = "update orders set waiter_id = 4 where table_id = 7", .ms = 6, .rows = 3, .age = "9m" },
            .{ .sql = "select * from staff", .ms = 2, .rows = 12, .age = "20m" },
            .{ .sql = "delete from orders", .ms = 1, .failed = true, .age = "1h" },
            .{ .sql = "select count(*) from orders group by table_id", .ms = 380, .rows = 24, .age = "3h" },
        },
    });
}
```

## Reference

From [`src/widget/query_history.zig`](../../src/widget/query_history.zig).

```zig
pub const QueryHistory = struct {
    queries: []const PastQuery = &.{},
    /// Only queries that contain this, in any case.
    filter: []const u8 = "",
    selected: usize = 0,
    offset: usize = 0,
    /// The index in `queries` of the one to run again.
    picked: ?usize = null,
    focused: bool = true,
    style: Style = .{},
    ok_style: Style = Style.default.withFg(.green),
    failed_style: Style = Style.default.withFg(.red),
    match_style: Style = Style.default.withFg(.yellow).withBold(),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn takePicked(self: *QueryHistory) ?usize;

    /// How many queries the filter leaves.
    pub fn count(self: QueryHistory) usize;

    /// Enter picks a query.
    pub fn handleKey(self: *QueryHistory, key: Key, area: Rect) bool;

    /// A double click picks a query, and the wheel scrolls.
    pub fn handleMouse(self: *QueryHistory, event: MouseEvent, area: Rect) bool;

    pub fn render(self: QueryHistory, area: Rect, buf: *Buffer) void;
};

pub const PastQuery = struct {
    /// Line breaks and indentation are drawn as one space.
    sql: []const u8,
    ms: u64 = 0,
    /// Rows it returned or changed.
    rows: ?u64 = null,
    failed: bool = false,
    age: []const u8 = "",
};
```
