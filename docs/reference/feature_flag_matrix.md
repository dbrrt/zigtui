# FeatureFlagMatrix

`FeatureFlagMatrix`: build-time package feature toggles and implied
sub-features mapped against enabled target profiles.

![FeatureFlagMatrix](../screenshots/feature_flag_matrix.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawFeatureFlagMatrix(s: *Stage) !void {
    try s.widget(zui.code.FeatureFlagMatrix{
        .title = "Pantry Build Features",
        .features = &.{
            .{ .name = "simd-brix", .implies = "std-math", .profiles = .{ true, false, true, true } },
            .{ .name = "tls-saffron", .implies = "crypto", .profiles = .{ true, false, true, false } },
            .{ .name = "trace-roux", .implies = "ring-log", .profiles = .{ false, false, true, true } },
            .{ .name = "ffi-oven", .implies = "libc", .profiles = .{ false, false, true, false } },
        },
    });
}
```

## Reference

From [`src/widget/feature_flag_matrix.zig`](../../src/widget/feature_flag_matrix.zig).

```zig
pub const FeatureFlagMatrix = struct {
    title: []const u8 = "Feature Flags",
    profile_names: [4][]const u8 = .{ "def", "min", "full", "bnch" },
    features: []const PackageFeatureRow = &.{},
    selected: usize = 0,
    toggle_requested: ?usize = null,
    show_implies: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No package features defined",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    on_success_style: Style = Style.default.withFg(.green).withBold(),
    off_muted_style: Style = Style.default.withDim(),
    implies_info_style: Style = Style.default.withFg(.cyan),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn defaultEnabledCount(self: FeatureFlagMatrix) usize;

    pub fn takeToggle(self: *FeatureFlagMatrix) ?usize;

    pub fn handleKey(self: *FeatureFlagMatrix, key: Key) bool;

    pub fn handleMouse(self: *FeatureFlagMatrix, event: MouseEvent, area: Rect) bool;

    pub fn render(self: FeatureFlagMatrix, area: Rect, buf: *Buffer) void;
};

pub const PackageFeatureRow = struct {
    name: []const u8,
    implies: []const u8 = "",
    profiles: [4]bool = .{ false, false, false, false },
};
```
