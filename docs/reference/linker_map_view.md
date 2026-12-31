# LinkerMapView

`LinkerMapView`: linker map treemap strip and table attributing final binary
bytes to archives, object files, and ELF/Mach-O sections.

![LinkerMapView](../screenshots/linker_map_view.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawLinkerMapView(s: *Stage) !void {
    try s.widget(zui.dev.LinkerMapView{
        .binary_name = "bistro-daemon",
        .entries = &.{
            .{ .unit_name = "libsauce.a(whisk.o)", .section = ".text", .size_kb = 340, .share_pct = 42 },
            .{ .unit_name = "libmenu.a(brix_lut.o)", .section = ".rodata", .size_kb = 230, .share_pct = 28 },
            .{ .unit_name = "oven_state.o", .section = ".data", .size_kb = 145, .share_pct = 18 },
            .{ .unit_name = "libc.a(printf.o)", .section = ".text", .size_kb = 95, .share_pct = 12 },
        },
    });
}
```

## Reference

From [`src/widget/linker_map_view.zig`](../../src/widget/linker_map_view.zig).

```zig
pub const LinkerMapView = struct {
    binary_name: []const u8 = "a.out",
    entries: []const LinkerSectionEntry = &.{},
    selected: usize = 0,
    inspect_requested: ?usize = null,
    show_strip: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No linker map symbols",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    text_info_style: Style = Style.default.withFg(.cyan).withBold(),
    rodata_accent_style: Style = Style.default.withFg(.magenta),
    data_warning_style: Style = Style.default.withFg(.yellow),
    other_success_style: Style = Style.default.withFg(.green),
    track_style: Style = Style.default.withDim(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn totalSizeKb(self: LinkerMapView) u64;

    pub fn takeInspect(self: *LinkerMapView) ?usize;

    pub fn handleKey(self: *LinkerMapView, key: Key) bool;

    pub fn handleMouse(self: *LinkerMapView, event: MouseEvent, area: Rect) bool;

    pub fn render(self: LinkerMapView, area: Rect, buf: *Buffer) void;
};

pub const LinkerSectionEntry = struct {
    unit_name: []const u8,
    section: []const u8 = ".text",
    size_kb: u32 = 0,
    share_pct: u8 = 0,
};
```
