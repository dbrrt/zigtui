# SnapshotReview

`SnapshotReview`: golden/snapshot test diff reviewer with side-by-side
expected vs actual output and `a` (accept) / `x` (reject) review keys.

![SnapshotReview](../screenshots/snapshot_review.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawSnapshotReview(s: *Stage) !void {
    try s.widget(zui.dev.SnapshotReview{
        .snapshot_name = "golden/receipt_ramen.snap",
        .verdict = .pending,
        .lines = &.{
            .{ .expected = "BISTRO TONKOTSU", .actual = "BISTRO TONKOTSU", .changed = false },
            .{ .expected = "Broth:   $14.00", .actual = "Broth:   $15.00", .changed = true },
            .{ .expected = "Ajitama:  $2.00", .actual = "Ajitama:  $2.50", .changed = true },
            .{ .expected = "Nori x3:  $1.50", .actual = "Nori x3:  $1.50", .changed = false },
            .{ .expected = "Total:   $17.50", .actual = "Total:   $19.00", .changed = true },
        },
    });
}
```

## Reference

From [`src/widget/snapshot_review.zig`](../../src/widget/snapshot_review.zig).

```zig
pub const SnapshotReview = struct {
    snapshot_name: []const u8 = "golden/output.snap",
    verdict: SnapshotVerdict = .pending,
    lines: []const SnapshotLinePair = &.{},
    selected: usize = 0,
    show_line_numbers: bool = true,
    show_key_hints: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No snapshot lines",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    expected_danger_style: Style = Style.default.withFg(.red),
    actual_success_style: Style = Style.default.withFg(.green).withBold(),
    verdict_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    gutter_style: Style = Style.default.withDim(),
    border_style: Style = Style.default.withDim(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn verdictBadge(v: SnapshotVerdict) []const u8;

    pub fn changedCount(self: SnapshotReview) usize;

    pub fn handleKey(self: *SnapshotReview, key: Key) bool;

    pub fn handleMouse(self: *SnapshotReview, event: MouseEvent, area: Rect) bool;

    pub fn render(self: SnapshotReview, area: Rect, buf: *Buffer) void;
};

pub const SnapshotVerdict = enum {
    pending,
    accepted,
    rejected,
};

pub const SnapshotLinePair = struct {
    expected: []const u8,
    actual: []const u8,
    changed: bool = false,
};
```
