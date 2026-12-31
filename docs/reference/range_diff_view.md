# RangeDiffView

`RangeDiffView`: rebased series comparison (`git range-diff`) matching old
and new commits and highlighting meta-diffs inside modified patches.

![RangeDiffView](../screenshots/range_diff_view.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawRangeDiffView(s: *Stage) !void {
    try s.widget(zui.git.RangeDiffView{
        .title = "Range Diff",
        .range_spec = "v1...v2",
        .pairs = &.{
            .{ .old_idx = 1, .old_sha = "a12b34c", .new_idx = 1, .new_sha = "f89e01d", .subject = "Prep mirepoix", .match_kind = .unchanged },
            .{ .old_idx = 2, .old_sha = "b45c67d", .new_idx = 2, .new_sha = "c90a12e", .subject = "Deglaze pan", .match_kind = .modified, .patch_delta = "+4/-2" },
            .{ .new_idx = 3, .new_sha = "d11b22f", .subject = "Mount cold butter", .match_kind = .added, .patch_delta = "new" },
            .{ .old_idx = 3, .old_sha = "e77f88a", .subject = "Flour roux thickener", .match_kind = .dropped, .patch_delta = "drop" },
        },
    });
}
```

## Reference

From [`src/widget/range_diff_view.zig`](../../src/widget/range_diff_view.zig).

```zig
pub const RangeDiffView = struct {
    title: []const u8 = "Range Diff",
    range_spec: []const u8 = "v1...v2",
    pairs: []const RangeCommitPair = &.{},
    selected: usize = 0,
    inspect_requested: ?usize = null,
    show_patch_delta: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No range diff pairs",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    eq_muted_style: Style = Style.default.withDim(),
    mod_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    add_success_style: Style = Style.default.withFg(.green).withBold(),
    drop_danger_style: Style = Style.default.withFg(.red).withBold(),
    sha_info_style: Style = Style.default.withFg(.cyan),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn changedCount(self: RangeDiffView) usize;

    pub fn takeInspect(self: *RangeDiffView) ?usize;

    pub fn matchSym(k: RangeMatchKind) []const u8;

    pub fn handleKey(self: *RangeDiffView, key: Key) bool;

    pub fn handleMouse(self: *RangeDiffView, event: MouseEvent, area: Rect) bool;

    pub fn render(self: RangeDiffView, area: Rect, buf: *Buffer) void;
};

pub const RangeMatchKind = enum {
    unchanged,
    modified,
    added,
    dropped,
};

pub const RangeCommitPair = struct {
    old_idx: u16 = 0,
    old_sha: []const u8 = "-------",
    new_idx: u16 = 0,
    new_sha: []const u8 = "-------",
    subject: []const u8,
    match_kind: RangeMatchKind = .unchanged,
    patch_delta: []const u8 = "",
};
```
