# DataDictionary

`DataDictionary`: searchable business catalog pairing technical column names,
PII sensitivity classification, data-steward owner, and business glossary note.

![DataDictionary](../screenshots/data_dictionary.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawDataDictionary(s: *Stage) !void {
    try s.widget(zui.db.DataDictionary{
        .catalog_name = "Data Dictionary: bistro_dw",
        .entries = &.{
            .{ .fq_column = "guests.phone_e164", .pii_level = .restricted_pii, .steward_owner = "@privacy", .glossary_note = "SMS booking" },
            .{ .fq_column = "recipes.cost_eur", .pii_level = .confidential, .steward_owner = "@finance", .glossary_note = "COGS unit" },
            .{ .fq_column = "menus.course_slug", .pii_level = .public_data, .steward_owner = "@culinary", .glossary_note = "Web slug" },
        },
    });
}
```

## Reference

From [`src/widget/data_dictionary.zig`](../../src/widget/data_dictionary.zig).

```zig
pub const DataDictionary = struct {
    catalog_name: []const u8 = "Data Dictionary: bistro_dw",
    entries: []const CatalogEntryRow = &.{},
    selected: usize = 0,
    open_requested: ?usize = null,
    show_stewards: bool = true,
    show_glossary: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No catalog entries indexed",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    public_success_style: Style = Style.default.withFg(.green),
    confidential_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    pii_danger_style: Style = Style.default.withFg(.red).withBold(),
    steward_info_style: Style = Style.default.withFg(.cyan),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn piiTag(lvl: PiiSensitivityLevel) []const u8;

    pub fn piiColumnCount(self: DataDictionary) usize;

    pub fn takeOpen(self: *DataDictionary) ?usize;

    pub fn handleKey(self: *DataDictionary, key: Key) bool;

    pub fn handleMouse(self: *DataDictionary, event: MouseEvent, area: Rect) bool;

    pub fn render(self: DataDictionary, area: Rect, buf: *Buffer) void;
};

pub const PiiSensitivityLevel = enum {
    public_data,
    internal,
    confidential,
    restricted_pii,
};

pub const CatalogEntryRow = struct {
    fq_column: []const u8,
    pii_level: PiiSensitivityLevel = .internal,
    steward_owner: []const u8 = "@data-ops",
    glossary_note: []const u8 = "",
};
```
