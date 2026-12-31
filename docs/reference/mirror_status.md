# MirrorStatus

`MirrorStatus`: upstream and downstream Git remotes table tracking
push/fetch URLs, last sync age, and ref divergence.

![MirrorStatus](../screenshots/mirror_status.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawMirrorStatus(s: *Stage) !void {
    try s.widget(zui.git.MirrorStatus{
        .title = "Repository Mirrors",
        .remotes = &.{
            .{ .name = "origin", .url = "git@bistro.dev:core.git", .role = .upstream, .sync_age_mins = 2 },
            .{ .name = "paris-ro", .url = "git@eu.bistro.dev:core", .role = .downstream, .sync_age_mins = 8, .behind = 2 },
            .{ .name = "tokyo-ro", .url = "git@ap.bistro.dev:core", .role = .downstream, .sync_age_mins = 19, .behind = 4 },
            .{ .name = "cold-vault", .url = "s3://cellar-git/core", .role = .backup, .sync_age_mins = 65, .behind = 12 },
        },
    });
}
```

## Reference

From [`src/widget/mirror_status.zig`](../../src/widget/mirror_status.zig).

```zig
pub const MirrorStatus = struct {
    title: []const u8 = "Repository Mirrors",
    remotes: []const MirrorRemoteRow = &.{},
    selected: usize = 0,
    sync_requested: ?usize = null,
    show_urls: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No Git remotes configured",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    synced_success_style: Style = Style.default.withFg(.green).withBold(),
    drift_warning_style: Style = Style.default.withFg(.yellow),
    stale_danger_style: Style = Style.default.withFg(.red).withBold(),
    role_info_style: Style = Style.default.withFg(.cyan),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn roleTag(r: MirrorRole) []const u8;

    pub fn divergedCount(self: MirrorStatus) usize;

    pub fn takeSync(self: *MirrorStatus) ?usize;

    pub fn handleKey(self: *MirrorStatus, key: Key) bool;

    pub fn handleMouse(self: *MirrorStatus, event: MouseEvent, area: Rect) bool;

    pub fn render(self: MirrorStatus, area: Rect, buf: *Buffer) void;
};

pub const MirrorRole = enum {
    upstream,
    downstream,
    backup,
};

pub const MirrorRemoteRow = struct {
    name: []const u8,
    url: []const u8 = "",
    role: MirrorRole = .upstream,
    sync_age_mins: u32 = 0,
    ahead: u16 = 0,
    behind: u16 = 0,
};
```
