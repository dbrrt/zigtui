# Dendrogram

`Dendrogram`: hierarchical agglomerative clustering merge tree scaled by
linkage distance with an interactive cut-threshold line and cluster count.

![Dendrogram](../screenshots/dendrogram.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawDendrogram(s: *Stage) !void {
    try s.widget(zui.charts.Dendrogram{
        .title = "Broth Lineage",
        .cut_distance = 0.58,
        .selected = 1,
        .leaves = &.{ "Shoyu", "Shio", "Dashi", "Tonkotsu", "Miso" },
        .merges = &.{
            .{ .left = 0, .right = 1, .distance = 0.22 },
            .{ .left = 5, .right = 2, .distance = 0.42 },
            .{ .left = 3, .right = 4, .distance = 0.48 },
            .{ .left = 6, .right = 7, .distance = 0.92 },
        },
    });
}
```

## Reference

From [`src/widget/dendrogram.zig`](../../src/widget/dendrogram.zig).

```zig
pub const Dendrogram = struct {
    title: []const u8 = "Dendrogram",
    leaves: []const []const u8 = &.{},
    merges: []const DendroMerge = &.{},
    cut_distance: ?f64 = null,
    selected: usize = 0,
    show_header: bool = true,
    empty_text: []const u8 = "No clusters",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    branch_accent_style: Style = Style.default.withFg(.cyan),
    cluster_success_style: Style = Style.default.withFg(.green).withBold(),
    cut_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn clusterCount(self: Dendrogram) usize;

    pub fn handleKey(self: *Dendrogram, key: Key) bool;

    pub fn handleMouse(self: *Dendrogram, event: MouseEvent, area: Rect) bool;

    pub fn render(self: Dendrogram, area: Rect, buf: *Buffer) void;
};

pub const DendroMerge = struct {
    /// `0 .. leaves.len - 1` references a leaf; `leaves.len + i` references `merges[i]`.
    left: usize,
    right: usize,
    distance: f64,
};
```
