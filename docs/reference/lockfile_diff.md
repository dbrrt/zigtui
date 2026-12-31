# LockfileDiff

`LockfileDiff`: dependency upgrade table classifying bumped, downgraded,
added, and removed packages with semver risk tags.

![LockfileDiff](../screenshots/lockfile_diff.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawLockfileDiff(s: *Stage) !void {
    try s.widget(zui.code.LockfileDiff{
        .title = "Lockfile Diff",
        .selected = 0,
        .changes = &.{
            .{ .name = "saffron-tls", .old_ver = "1.2.4", .new_ver = "2.0.0", .kind = .bumped, .risk = .major },
            .{ .name = "pantry-toml", .old_ver = "0.4.1", .new_ver = "0.4.3", .kind = .bumped, .risk = .patch },
            .{ .name = "umami-json", .new_ver = "0.9.0", .kind = .added, .risk = .minor },
            .{ .name = "old-ladle", .old_ver = "0.1.9", .kind = .removed, .risk = .breaking },
        },
    });
}
```

## Reference

From [`src/widget/lockfile_diff.zig`](../../src/widget/lockfile_diff.zig).

```zig
pub const LockfileDiff = struct {
    title: []const u8 = "Lockfile Diff",
    changes: []const LockPackageDiff = &.{},
    selected: usize = 0,
    pin_requested: ?usize = null,
    show_risk: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "Lockfile clean",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    add_success_style: Style = Style.default.withFg(.green).withBold(),
    bump_info_style: Style = Style.default.withFg(.cyan).withBold(),
    down_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    rem_danger_style: Style = Style.default.withFg(.red).withBold(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn majorRiskCount(self: LockfileDiff) usize;

    pub fn takePin(self: *LockfileDiff) ?usize;

    pub fn kindTag(k: LockChangeKind) []const u8;

    pub fn riskTag(r: SemverRisk) []const u8;

    pub fn handleKey(self: *LockfileDiff, key: Key) bool;

    pub fn handleMouse(self: *LockfileDiff, event: MouseEvent, area: Rect) bool;

    pub fn render(self: LockfileDiff, area: Rect, buf: *Buffer) void;
};

pub const LockChangeKind = enum {
    bumped,
    downgraded,
    added,
    removed,
};

pub const SemverRisk = enum {
    patch,
    minor,
    major,
    breaking,
};

pub const LockPackageDiff = struct {
    name: []const u8,
    old_ver: []const u8 = "",
    new_ver: []const u8 = "",
    kind: LockChangeKind = .bumped,
    risk: SemverRisk = .patch,
};
```
