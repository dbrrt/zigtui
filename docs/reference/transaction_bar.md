# TransactionBar

`TransactionBar`: interactive SQL session banner displaying `BEGIN`,
`COMMIT`, `ROLLBACK`, and `SAVEPOINT` controls, isolation level, and dirty row count.

![TransactionBar](../screenshots/transaction_bar.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawTransactionBar(s: *Stage) !void {
    try s.widget(zui.db.TransactionBar{
        .session_label = "pg://bistro-prod/orders",
        .xid_label = "xid:984120",
        .tx_state = .in_transaction,
        .isolation = .repeatable_read,
        .dirty_rows = 14,
        .open_seconds = 9,
        .selected = 1,
    });
}
```

## Reference

From [`src/widget/transaction_bar.zig`](../../src/widget/transaction_bar.zig).

```zig
pub const TransactionBar = struct {
    session_label: []const u8 = "pg://bistro-prod/orders",
    xid_label: []const u8 = "xid:984120",
    tx_state: SqlSessionTxState = .in_transaction,
    isolation: SqlIsolationLevel = .repeatable_read,
    dirty_rows: u32 = 14,
    open_seconds: u32 = 9,
    selected: usize = 1,
    action_requested: ?TxControlAction = null,
    show_isolation: bool = true,
    show_dirty_stats: bool = true,
    show_controls: bool = true,
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    commit_success_style: Style = Style.default.withFg(.green).withBold(),
    open_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    abort_danger_style: Style = Style.default.withFg(.red).withBold(),
    iso_info_style: Style = Style.default.withFg(.cyan),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub const actions = [_]TxControlAction{
        .begin_tx,
        .commit_tx,
        .rollback_tx,
        .savepoint_tx,
    };

    pub fn isolationBadge(lvl: SqlIsolationLevel) []const u8;

    pub fn actionLabel(act: TxControlAction) []const u8;

    pub fn takeAction(self: *TransactionBar) ?TxControlAction;

    pub fn handleKey(self: *TransactionBar, key: Key) bool;

    pub fn handleMouse(self: *TransactionBar, event: MouseEvent, area: Rect) bool;

    pub fn render(self: TransactionBar, area: Rect, buf: *Buffer) void;
};

pub const SqlIsolationLevel = enum {
    read_committed,
    repeatable_read,
    serializable,
    read_uncommitted,
};

pub const SqlSessionTxState = enum {
    autocommit_idle,
    in_transaction,
    failed_aborted,
};

pub const TxControlAction = enum {
    begin_tx,
    commit_tx,
    rollback_tx,
    savepoint_tx,
};
```
