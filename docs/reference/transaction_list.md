# TransactionList

`TransactionList`: active database transactions table sorted by age, `xid`
wraparound horizon, session state (`active` / `idle in tx`), and cancel key.

![TransactionList](../screenshots/transaction_list.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawTransactionList(s: *Stage) !void {
    try s.widget(zui.db.TransactionList{
        .title = "Active Transactions: pg-bistro",
        .transactions = &.{
            .{ .pid = 7104, .app_name = "order-api", .age_secs = 285, .xid_age_m = 240, .state = .idle_in_tx, .query_head = "BEGIN; UPDATE orders" },
            .{ .pid = 7291, .app_name = "kds-sync", .age_secs = 2, .xid_age_m = 8, .state = .active, .query_head = "SELECT * FROM tickets" },
            .{ .pid = 7318, .app_name = "pantry-job", .age_secs = 41, .xid_age_m = 34, .state = .waiting_lock, .query_head = "UPDATE stock SET butter=12" },
        },
    });
}
```

## Reference

From [`src/widget/transaction_list.zig`](../../src/widget/transaction_list.zig).

```zig
pub const TransactionList = struct {
    title: []const u8 = "Active Transactions (pg_stat_activity)",
    wrap_warn_m: u16 = 200,
    transactions: []const ActiveTxRow = &.{},
    selected: usize = 0,
    cancel_requested: ?usize = null,
    show_xid_age: bool = true,
    show_app_names: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No open database transactions",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    active_success_style: Style = Style.default.withFg(.green),
    idle_tx_danger_style: Style = Style.default.withFg(.red).withBold(),
    wait_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    pid_info_style: Style = Style.default.withFg(.cyan),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn idleInTxCount(self: TransactionList) usize;

    pub fn takeCancel(self: *TransactionList) ?usize;

    pub fn handleKey(self: *TransactionList, key: Key) bool;

    pub fn handleMouse(self: *TransactionList, event: MouseEvent, area: Rect) bool;

    pub fn render(self: TransactionList, area: Rect, buf: *Buffer) void;
};

pub const DbTxState = enum {
    active,
    idle_in_tx,
    waiting_lock,
};

pub const ActiveTxRow = struct {
    pid: u32,
    app_name: []const u8,
    age_secs: u32 = 4,
    xid_age_m: u16 = 12,
    state: DbTxState = .active,
    query_head: []const u8 = "SELECT 1",
};
```
