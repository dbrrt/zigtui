# RerereList

`RerereList`: recorded conflict-resolution cache (`git rerere`) listing
fingerprint, matched path, recorded age, and apply/forget actions.

![RerereList](../screenshots/rerere_list.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawRerereList(s: *Stage) !void {
    try s.widget(zui.git.RerereList{
        .title = "Rerere Cache",
        .entries = &.{
            .{ .id = "8c2f91a", .path = "src/hollandaise.zig", .age_days = 4, .applied_count = 3 },
            .{ .id = "19e0b4d", .path = "src/roux_table.zig", .age_days = 42, .applied_count = 1 },
            .{ .id = "5a71c3e", .path = "recipes/tasting.toml", .age_days = 11, .applied_count = 5 },
            .{ .id = "f3028ab", .path = "src/saffron_glaze.zig", .age_days = 1, .applied_count = 2 },
        },
    });
}
```

## Reference

From [`src/widget/rerere_list.zig`](../../src/widget/rerere_list.zig).

```zig
pub const RerereList = struct {
    title: []const u8 = "Rerere Cache",
    entries: []const RerereCacheEntry = &.{},
    selected: usize = 0,
    request: ?RerereRequest = null,
    show_age: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No recorded resolutions",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    id_accent_style: Style = Style.default.withFg(.magenta).withBold(),
    hit_success_style: Style = Style.default.withFg(.green).withBold(),
    stale_warning_style: Style = Style.default.withFg(.yellow),
    path_info_style: Style = Style.default.withFg(.cyan),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn takeRequest(self: *RerereList) ?RerereRequest;

    pub fn handleKey(self: *RerereList, key: Key) bool;

    pub fn handleMouse(self: *RerereList, event: MouseEvent, area: Rect) bool;

    pub fn render(self: RerereList, area: Rect, buf: *Buffer) void;
};

pub const RerereAction = enum {
    apply,
    forget,
};

pub const RerereCacheEntry = struct {
    id: []const u8,
    path: []const u8,
    age_days: u16 = 0,
    applied_count: u16 = 1,
};

pub const RerereRequest = struct {
    index: usize,
    action: RerereAction,
};
```
