# ExportFormatBar

`ExportFormatBar`: SQL result export configurator (`CSV`, `JSONL`,
`SQL INSERT`, `Markdown`, `Parquet`) with delimiter, null-token, and row-limit controls.

![ExportFormatBar](../screenshots/export_format_bar.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawExportFormatBar(s: *Stage) !void {
    try s.widget(zui.db.ExportFormatBar{
        .title = "Export Result (4,820 rows)",
        .presets = &.{
            .{ .preset_label = "Sommelier CSV", .format = .csv, .delimiter = ";", .null_token = "NA", .row_limit = 10_000, .gzip = true },
            .{ .preset_label = "Audit JSONL", .format = .jsonl, .delimiter = "\\n", .null_token = "null", .row_limit = 50_000 },
            .{ .preset_label = "Fixture SQL", .format = .sql_insert, .delimiter = ",", .null_token = "NULL", .row_limit = 500 },
        },
    });
}
```

## Reference

From [`src/widget/export_format_bar.zig`](../../src/widget/export_format_bar.zig).

```zig
pub const ExportFormatBar = struct {
    title: []const u8 = "Export Result Set",
    presets: []const ExportPresetOption = &.{},
    selected: usize = 0,
    export_requested: ?usize = null,
    show_tokens: bool = true,
    show_limits: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No export presets configured",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    active_success_style: Style = Style.default.withFg(.green).withBold(),
    compressed_info_style: Style = Style.default.withFg(.cyan),
    format_accent_style: Style = Style.default.withFg(.magenta).withBold(),
    limit_warning_style: Style = Style.default.withFg(.yellow),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn formatTag(fmt: ResultExportFormat) []const u8;

    pub fn compressedPresetCount(self: ExportFormatBar) usize;

    pub fn takeExport(self: *ExportFormatBar) ?usize;

    pub fn handleKey(self: *ExportFormatBar, key: Key) bool;

    pub fn handleMouse(self: *ExportFormatBar, event: MouseEvent, area: Rect) bool;

    pub fn render(self: ExportFormatBar, area: Rect, buf: *Buffer) void;
};

pub const ResultExportFormat = enum {
    csv,
    jsonl,
    sql_insert,
    markdown,
    parquet,
};

pub const ExportPresetOption = struct {
    preset_label: []const u8,
    format: ResultExportFormat = .csv,
    delimiter: []const u8 = ",",
    null_token: []const u8 = "\\N",
    row_limit: u32 = 10_000,
    gzip: bool = false,
};
```
