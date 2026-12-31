# ImportOrganizer

`ImportOrganizer`: grouped import sorter previewing stdlib, external, and
local sections alongside reordered entries and unused-import removals.

![ImportOrganizer](../screenshots/import_organizer.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawImportOrganizer(s: *Stage) !void {
    try s.widget(zui.code.ImportOrganizer{
        .title = "Organize Imports",
        .selected = 1,
        .imports = &.{
            .{ .alias = "std", .path = "std", .group = .stdlib, .change = .keep },
            .{ .alias = "spice", .path = "spice_rack", .group = .external, .change = .reordered },
            .{ .alias = "sauce", .path = "./sauce.zig", .group = .local, .change = .reordered },
            .{ .alias = "old_roux", .path = "./roux_v1.zig", .group = .local, .change = .unused_remove },
        },
    });
}
```

## Reference

From [`src/widget/import_organizer.zig`](../../src/widget/import_organizer.zig).

```zig
pub const ImportOrganizer = struct {
    title: []const u8 = "Organize Imports",
    imports: []const OrganizedImport = &.{},
    selected: usize = 0,
    apply_requested: bool = false,
    show_groups: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No imports in file",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    stdlib_info_style: Style = Style.default.withFg(.cyan),
    ext_accent_style: Style = Style.default.withFg(.magenta),
    local_success_style: Style = Style.default.withFg(.green),
    remove_danger_style: Style = Style.default.withFg(.red).withBold(),
    move_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn removedCount(self: ImportOrganizer) usize;

    pub fn reorderedCount(self: ImportOrganizer) usize;

    pub fn takeApply(self: *ImportOrganizer) bool;

    pub fn groupTag(g: ImportGroup) []const u8;

    pub fn handleKey(self: *ImportOrganizer, key: Key) bool;

    pub fn handleMouse(self: *ImportOrganizer, event: MouseEvent, area: Rect) bool;

    pub fn render(self: ImportOrganizer, area: Rect, buf: *Buffer) void;
};

pub const ImportGroup = enum {
    stdlib,
    external,
    local,
};

pub const ImportChange = enum {
    keep,
    reordered,
    unused_remove,
};

pub const OrganizedImport = struct {
    path: []const u8,
    alias: []const u8 = "",
    group: ImportGroup = .local,
    change: ImportChange = .keep,
};
```
