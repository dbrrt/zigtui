# ImportWizardCard

`ImportWizardCard`: CSV/JSONL/Parquet table-loader previewing inferred
column types, nullable flags, type-coercion error counts, and sample values.

![ImportWizardCard](../screenshots/import_wizard_card.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawImportWizardCard(s: *Stage) !void {
    try s.widget(zui.db.ImportWizardCard{
        .target_table = "IMPORT -> raw.supplier_invoices",
        .source_format = .csv,
        .columns = &.{
            .{ .source_field = "invoice_no", .target_sql_type = "varchar", .nullable = false, .sample_val = "INV-882" },
            .{ .source_field = "harvest_date", .target_sql_type = "date", .nullable = false, .sample_val = "2026-04-18" },
            .{ .source_field = "kg_rate_eur", .target_sql_type = "numeric", .nullable = true, .coercion_errors = 3, .sample_val = "14.20" },
        },
    });
}
```

## Reference

From [`src/widget/import_wizard_card.zig`](../../src/widget/import_wizard_card.zig).

```zig
pub const ImportWizardCard = struct {
    target_table: []const u8 = "IMPORT -> raw.supplier_invoices",
    source_format: ImportSourceFormat = .csv,
    columns: []const InferredImportColRow = &.{},
    selected: usize = 0,
    override_requested: ?usize = null,
    show_samples: bool = true,
    show_nullable: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No source columns inferred",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    clean_success_style: Style = Style.default.withFg(.green),
    error_danger_style: Style = Style.default.withFg(.red).withBold(),
    type_info_style: Style = Style.default.withFg(.cyan),
    format_accent_style: Style = Style.default.withFg(.magenta).withBold(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn formatBadge(fmt: ImportSourceFormat) []const u8;

    pub fn totalCoercionErrors(self: ImportWizardCard) u64;

    pub fn takeOverride(self: *ImportWizardCard) ?usize;

    pub fn handleKey(self: *ImportWizardCard, key: Key) bool;

    pub fn handleMouse(self: *ImportWizardCard, event: MouseEvent, area: Rect) bool;

    pub fn render(self: ImportWizardCard, area: Rect, buf: *Buffer) void;
};

pub const ImportSourceFormat = enum {
    csv,
    jsonl,
    parquet,
};

pub const InferredImportColRow = struct {
    source_field: []const u8,
    target_sql_type: []const u8 = "text",
    nullable: bool = true,
    coercion_errors: u32 = 0,
    sample_val: []const u8 = "",
};
```
