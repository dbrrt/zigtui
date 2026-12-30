# AvatarGroup

`AvatarGroup`: compact monogram tiles with presence badges and `+N`
overflow count.

![AvatarGroup](../screenshots/avatar_group.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawAvatarGroup(s: *Stage) !void {
    try s.widget(zui.AvatarGroup{
        .max_visible = 4,
        .selected = 0,
        .avatars = &.{
            .{ .initials = "KM", .name = "ken", .status = .online },
            .{ .initials = "MO", .name = "mio", .status = .busy },
            .{ .initials = "RN", .name = "ren", .status = .away },
            .{ .initials = "YU", .name = "yuki", .status = .offline },
            .{ .initials = "TA", .name = "taro", .status = .online },
            .{ .initials = "HN", .name = "hana", .status = .online },
        },
    });
}
```

## Reference

From [`src/widget/avatar_group.zig`](../../src/widget/avatar_group.zig).

```zig
pub const AvatarGroup = struct {
    avatars: []const Avatar = &.{},
    max_visible: u16 = 4,
    gap: u16 = 1,
    show_status: bool = true,
    show_names: bool = false,
    selected: usize = 0,
    picked: ?usize = null,
    empty_text: []const u8 = "Nobody active",
    focused: bool = true,
    style: Style = .{},
    tile_accent_style: Style = Style.default.withFg(.cyan).withBold(),
    online_success_style: Style = Style.default.withFg(.green),
    busy_danger_style: Style = Style.default.withFg(.red).withBold(),
    away_warning_style: Style = Style.default.withFg(.yellow),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    /// Avatar index chosen with Enter or click, once.
    pub fn takePicked(self: *AvatarGroup) ?usize;

    pub fn handleKey(self: *AvatarGroup, key: Key) bool;

    pub fn handleMouse(self: *AvatarGroup, event: MouseEvent, area: Rect) bool;

    pub fn render(self: AvatarGroup, area: Rect, buf: *Buffer) void;
};

pub const AvatarStatus = enum {
    online,
    busy,
    away,
    offline,

    pub fn symbol(self: AvatarStatus) []const u8;
};

pub const Avatar = struct {
    initials: []const u8,
    name: []const u8 = "",
    status: AvatarStatus = .online,
};
```
