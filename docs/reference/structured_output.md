# StructuredOutput

`StructuredOutput`: live structured-response inspector matching incoming
JSON/tool fields against an expected schema as tokens stream in.

![StructuredOutput](../screenshots/structured_output.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawStructuredOutput(s: *Stage) !void {
    try s.widget(zui.ai.StructuredOutput{
        .title = "Schema",
        .schema_name = "DishSpec",
        .selected = 2,
        .fields = &.{
            .{ .name = "dish", .expected_type = "str", .value = "\"Saffron Risotto\"", .state = .matched },
            .{ .name = "prep_min", .expected_type = "u16", .value = "35", .state = .matched },
            .{ .name = "steps", .expected_type = "str[]", .value = "[\"Toast rice\", \"Ladle...", .state = .streaming },
            .{ .name = "kcal", .expected_type = "u16", .value = "\"rich\"", .state = .invalid },
            .{ .name = "pairing", .expected_type = "str", .required = false, .state = .pending },
        },
    });
}
```

## Reference

From [`src/widget/structured_output.zig`](../../src/widget/structured_output.zig).

```zig
pub const StructuredOutput = struct {
    title: []const u8 = "Structured Output",
    schema_name: []const u8 = "RecipeSpec",
    fields: []const StructuredField = &.{},
    selected: usize = 0,
    show_header: bool = true,
    empty_text: []const u8 = "No schema fields",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    valid_success_style: Style = Style.default.withFg(.green),
    stream_accent_style: Style = Style.default.withFg(.cyan).withBold(),
    invalid_danger_style: Style = Style.default.withFg(.red).withBold(),
    pending_muted_style: Style = Style.default.withDim(),
    type_info_style: Style = Style.default.withFg(.magenta),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn matchedCount(self: StructuredOutput) usize;

    pub fn hasErrors(self: StructuredOutput) bool;

    pub fn handleKey(self: *StructuredOutput, key: Key) bool;

    pub fn handleMouse(self: *StructuredOutput, event: MouseEvent, area: Rect) bool;

    pub fn render(self: StructuredOutput, area: Rect, buf: *Buffer) void;
};

pub const OutputFieldState = enum {
    matched,
    streaming,
    pending,
    invalid,
};

pub const StructuredField = struct {
    name: []const u8,
    expected_type: []const u8,
    value: []const u8 = "",
    required: bool = true,
    state: OutputFieldState = .pending,
};
```
