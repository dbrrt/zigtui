# SchemaRegistryBrowser

`SchemaRegistryBrowser`: versioned topic schemas (`Avro` / `Protobuf` /
`JSON`) showing compatibility mode, revision number, and field delta count.

![SchemaRegistryBrowser](../screenshots/schema_registry_browser.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawSchemaRegistryBrowser(s: *Stage) !void {
    try s.widget(zui.db.SchemaRegistryBrowser{
        .registry_title = "Schema Registry: kafka-bistro",
        .subjects = &.{
            .{ .subject_name = "orders.placed-value", .format = .avro, .version = 12, .compatibility = "FULL", .delta_summary = "+1f" },
            .{ .subject_name = "kds.ticket-value", .format = .protobuf, .version = 5, .compatibility = "BACKWARD", .delta_summary = "-1f", .breaking_draft = true },
            .{ .subject_name = "menu.price-value", .format = .json_schema, .version = 3, .compatibility = "FORWARD", .delta_summary = "+2f" },
        },
    });
}
```

## Reference

From [`src/widget/schema_registry_browser.zig`](../../src/widget/schema_registry_browser.zig).

```zig
pub const SchemaRegistryBrowser = struct {
    registry_title: []const u8 = "Schema Registry: kafka-bistro",
    subjects: []const SchemaSubjectRow = &.{},
    selected: usize = 0,
    diff_requested: ?usize = null,
    show_compatibility: bool = true,
    show_deltas: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No schema subjects registered",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    compat_success_style: Style = Style.default.withFg(.green),
    breaking_danger_style: Style = Style.default.withFg(.red).withBold(),
    format_info_style: Style = Style.default.withFg(.cyan).withBold(),
    version_accent_style: Style = Style.default.withFg(.magenta),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn formatTag(f: SchemaWireFormat) []const u8;

    pub fn breakingCount(self: SchemaRegistryBrowser) usize;

    pub fn takeDiff(self: *SchemaRegistryBrowser) ?usize;

    pub fn handleKey(self: *SchemaRegistryBrowser, key: Key) bool;

    pub fn handleMouse(self: *SchemaRegistryBrowser, event: MouseEvent, area: Rect) bool;

    pub fn render(self: SchemaRegistryBrowser, area: Rect, buf: *Buffer) void;
};

pub const SchemaWireFormat = enum {
    avro,
    protobuf,
    json_schema,
};

pub const SchemaSubjectRow = struct {
    subject_name: []const u8,
    format: SchemaWireFormat = .avro,
    version: u16 = 1,
    compatibility: []const u8 = "BACKWARD",
    delta_summary: []const u8 = "+1f",
    breaking_draft: bool = false,
};
```
