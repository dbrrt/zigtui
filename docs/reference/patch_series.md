# PatchSeries

`PatchSeries`: numbered `format-patch` / mailing-list stack (`[PATCH 0/N]`
.. `N/N`) with cover-letter status, Acked-by count, and version tag.

![PatchSeries](../screenshots/patch_series.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawPatchSeries(s: *Stage) !void {
    try s.widget(zui.git.PatchSeries{
        .title = "Patch Series",
        .version = 2,
        .patches = &.{
            .{ .index = 0, .subject = "cover: Sauce reduction pipeline", .state = .sent, .acks = 1, .is_cover = true },
            .{ .index = 1, .subject = "sauce: add brix refractometer", .state = .acked, .acks = 2 },
            .{ .index = 2, .subject = "sauce: clamp hollandaise heat", .state = .needs_revision, .acks = 0 },
            .{ .index = 3, .subject = "sauce: strain chinois mesh", .state = .acked, .acks = 3 },
        },
    });
}
```

## Reference

From [`src/widget/patch_series.zig`](../../src/widget/patch_series.zig).

```zig
pub const PatchSeries = struct {
    title: []const u8 = "Patch Series",
    version: u8 = 1,
    patches: []const PatchMailItem = &.{},
    selected: usize = 0,
    send_requested: ?usize = null,
    show_acks: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No patches in series",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    ack_success_style: Style = Style.default.withFg(.green).withBold(),
    sent_info_style: Style = Style.default.withFg(.cyan),
    rev_danger_style: Style = Style.default.withFg(.red).withBold(),
    draft_warning_style: Style = Style.default.withFg(.yellow),
    tag_accent_style: Style = Style.default.withFg(.magenta).withBold(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn ackedCount(self: PatchSeries) usize;

    pub fn totalCodePatches(self: PatchSeries) usize;

    pub fn takeSend(self: *PatchSeries) ?usize;

    pub fn stateTag(st: PatchMailState) []const u8;

    pub fn handleKey(self: *PatchSeries, key: Key) bool;

    pub fn handleMouse(self: *PatchSeries, event: MouseEvent, area: Rect) bool;

    pub fn render(self: PatchSeries, area: Rect, buf: *Buffer) void;
};

pub const PatchMailState = enum {
    draft,
    sent,
    acked,
    needs_revision,
};

pub const PatchMailItem = struct {
    index: u16 = 0,
    subject: []const u8,
    state: PatchMailState = .draft,
    acks: u8 = 0,
    is_cover: bool = false,
};
```
