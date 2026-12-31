# VariableBindings

`VariableBindings`: live prompt-template slot inspector surfacing bound
values, token lengths, truncation warnings, and missing-slot errors.

![VariableBindings](../screenshots/variable_bindings.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawVariableBindings(s: *Stage) !void {
    try s.widget(zui.ai.VariableBindings{
        .title = "Template Slots",
        .selected = 1,
        .slots = &.{
            .{ .name = "dish", .value = "\"Bouillabaisse\"", .tokens = 6, .max_tokens = 32, .status = .bound },
            .{ .name = "pantry_notes", .value = "\"Saffron, fennel, rouille...\"", .tokens = 512, .max_tokens = 512, .status = .truncated },
            .{ .name = "allergies", .status = .missing },
            .{ .name = "servings", .value = "\"4\"", .tokens = 1, .max_tokens = 8, .status = .bound },
        },
    });
}
```

## Reference

From [`src/widget/variable_bindings.zig`](../../src/widget/variable_bindings.zig).

```zig
pub const VariableBindings = struct {
    title: []const u8 = "Variable Bindings",
    slots: []const VariableSlot = &.{},
    selected: usize = 0,
    show_header: bool = true,
    empty_text: []const u8 = "No template variables",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    bound_success_style: Style = Style.default.withFg(.green),
    trunc_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    missing_danger_style: Style = Style.default.withFg(.red).withBold(),
    slot_accent_style: Style = Style.default.withFg(.cyan).withBold(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn missingCount(self: VariableBindings) usize;

    pub fn truncatedCount(self: VariableBindings) usize;

    pub fn totalTokens(self: VariableBindings) u64;

    pub fn handleKey(self: *VariableBindings, key: Key) bool;

    pub fn handleMouse(self: *VariableBindings, event: MouseEvent, area: Rect) bool;

    pub fn render(self: VariableBindings, area: Rect, buf: *Buffer) void;
};

pub const SlotStatus = enum {
    bound,
    truncated,
    missing,
};

pub const VariableSlot = struct {
    name: []const u8,
    value: []const u8 = "",
    tokens: u32 = 0,
    max_tokens: u32 = 0,
    status: SlotStatus = .bound,
};
```
