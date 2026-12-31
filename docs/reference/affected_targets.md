# AffectedTargets

`AffectedTargets`: changed-files impact tree highlighting affected
monorepo libraries, binaries, and test suites to rebuild.

![AffectedTargets](../screenshots/affected_targets.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawAffectedTargets(s: *Stage) !void {
    try s.widget(zui.code.AffectedTargets{
        .title = "Affected Targets",
        .targets = &.{
            .{ .name = "pantry-core", .kind = .library, .depth = 0, .direct = true, .reason_file = "stock.zig" },
            .{ .name = "bistro-cli", .kind = .binary, .depth = 1, .direct = false, .reason_file = "pantry-core" },
            .{ .name = "menu-sync", .kind = .binary, .depth = 1, .direct = false, .reason_file = "pantry-core" },
            .{ .name = "stock-tests", .kind = .test_suite, .depth = 1, .direct = true, .reason_file = "stock.zig" },
        },
    });
}
```

## Reference

From [`src/widget/affected_targets.zig`](../../src/widget/affected_targets.zig).

```zig
pub const AffectedTargets = struct {
    title: []const u8 = "Affected Targets",
    targets: []const AffectedTargetNode = &.{},
    selected: usize = 0,
    rebuild_requested: ?usize = null,
    show_reasons: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No targets affected",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    direct_danger_style: Style = Style.default.withFg(.red).withBold(),
    trans_warning_style: Style = Style.default.withFg(.yellow),
    kind_info_style: Style = Style.default.withFg(.cyan),
    reason_muted_style: Style = Style.default.withDim(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn directCount(self: AffectedTargets) usize;

    pub fn takeRebuild(self: *AffectedTargets) ?usize;

    pub fn kindTag(k: AffectedTargetKind) []const u8;

    pub fn handleKey(self: *AffectedTargets, key: Key) bool;

    pub fn handleMouse(self: *AffectedTargets, event: MouseEvent, area: Rect) bool;

    pub fn render(self: AffectedTargets, area: Rect, buf: *Buffer) void;
};

pub const AffectedTargetKind = enum {
    library,
    binary,
    test_suite,
};

pub const AffectedTargetNode = struct {
    name: []const u8,
    kind: AffectedTargetKind = .library,
    depth: u8 = 0,
    direct: bool = true,
    reason_file: []const u8 = "",
};
```
