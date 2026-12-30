# FacetFilter

`FacetFilter`: collapsible attribute groups with value counts and
multi-select checkboxes for faceted search sidebars.

![FacetFilter](../screenshots/facet_filter.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawFacetFilter(s: *Stage) !void {
    const folded = try s.once([_]bool{ false, false });
    try s.widget(zui.FacetFilter{
        .selected = 1,
        .folded = folded,
        .groups = &.{
            .{ .name = "Course", .items = &.{
                .{ .label = "Broth", .count = 14, .checked = true },
                .{ .label = "Grill", .count = 9 },
                .{ .label = "Sweets", .count = 5 },
            } },
            .{ .name = "Dietary", .items = &.{
                .{ .label = "Vegan", .count = 8, .checked = true },
                .{ .label = "Gluten-free", .count = 6 },
            } },
        },
    });
}
```

## Reference

From [`src/widget/facet_filter.zig`](../../src/widget/facet_filter.zig).

```zig
pub const FacetFilter = struct {
    groups: []const FacetGroup = &.{},
    /// Optional caller-owned fold flags, one per group.
    folded: []bool = &.{},
    show_counts: bool = true,
    selected: usize = 0,
    offset: usize = 0,
    request: ?Request = null,
    empty_text: []const u8 = "No facets",
    focused: bool = true,
    style: Style = .{},
    heading_style: Style = Style.default.withBold(),
    checked_accent_style: Style = Style.default.withFg(.cyan).withBold(),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub const Request = union(enum) {
        toggle: struct { group: usize, item: usize },
        fold: usize,
    };

    /// Pending checkbox toggle or group fold request, once.
    pub fn takeRequest(self: *FacetFilter) ?Request;

    /// Up/Down navigates headings and values; Space/Enter toggles or folds.
    pub fn handleKey(self: *FacetFilter, key: Key, area: Rect) bool;

    pub fn handleMouse(self: *FacetFilter, event: MouseEvent, area: Rect) bool;

    pub fn render(self: FacetFilter, area: Rect, buf: *Buffer) void;
};

pub const FacetItem = struct {
    label: []const u8,
    count: u32 = 0,
    checked: bool = false,
};

pub const FacetGroup = struct {
    name: []const u8,
    items: []const FacetItem = &.{},
};
```
