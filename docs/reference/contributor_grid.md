# ContributorGrid

`ContributorGrid`: author commit-activity heatmap and ownership share table
across directories over a sliding time window.

![ContributorGrid](../screenshots/contributor_grid.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawContributorGrid(s: *Stage) !void {
    try s.widget(zui.git.ContributorGrid{
        .title = "Contributors",
        .window_label = "90d",
        .contributors = &.{
            .{ .author = "auguste", .top_dir = "src/sauce/", .commits = 84, .share_pct = 42, .weekly_bins = .{ 4, 8, 14, 9, 11, 16, 12, 10 } },
            .{ .author = "marie", .top_dir = "src/pastry/", .commits = 61, .share_pct = 31, .weekly_bins = .{ 2, 5, 7, 13, 8, 9, 10, 7 } },
            .{ .author = "ferran", .top_dir = "src/gel/", .commits = 34, .share_pct = 17, .weekly_bins = .{ 1, 3, 6, 4, 9, 5, 4, 2 } },
            .{ .author = "claire", .top_dir = "src/cellar/", .commits = 20, .share_pct = 10, .weekly_bins = .{ 0, 2, 4, 2, 3, 5, 2, 2 } },
        },
    });
}
```

## Reference

From [`src/widget/contributor_grid.zig`](../../src/widget/contributor_grid.zig).

```zig
pub const ContributorGrid = struct {
    title: []const u8 = "Contributors",
    window_label: []const u8 = "90d",
    contributors: []const ContributorRow = &.{},
    selected: usize = 0,
    filter_requested: ?usize = null,
    show_heatmap: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No contributor activity",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    hot_success_style: Style = Style.default.withFg(.green).withBold(),
    mid_info_style: Style = Style.default.withFg(.cyan),
    low_muted_style: Style = Style.default.withDim(),
    dir_accent_style: Style = Style.default.withFg(.magenta),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn totalCommits(self: ContributorGrid) u64;

    pub fn takeFilter(self: *ContributorGrid) ?usize;

    pub fn binGlyph(val: u8) []const u8;

    pub fn handleKey(self: *ContributorGrid, key: Key) bool;

    pub fn handleMouse(self: *ContributorGrid, event: MouseEvent, area: Rect) bool;

    pub fn render(self: ContributorGrid, area: Rect, buf: *Buffer) void;
};

pub const ContributorRow = struct {
    author: []const u8,
    top_dir: []const u8 = "",
    commits: u32 = 0,
    share_pct: u8 = 0,
    weekly_bins: [8]u8 = .{ 0, 0, 0, 0, 0, 0, 0, 0 },
};
```
