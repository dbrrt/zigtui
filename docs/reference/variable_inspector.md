# VariableInspector

`VariableInspector`: values of a paused program as a tree, with what
changed since the last step marked.

![VariableInspector](../screenshots/variable_inspector.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawVariableInspector(s: *Stage) !void {
    try s.widget(zui.dev.VariableInspector{
        .selected = 2,
        .variables = &.{
            .{ .name = "order", .type = "*Order", .is_open = true },
            .{ .name = "id", .value = "214", .type = "u32", .depth = 1 },
            .{ .name = "table", .value = "7", .type = "?u8", .depth = 1, .changed = true },
            .{ .name = "dishes", .value = "3 items", .type = "[]Dish", .depth = 1, .is_open = true },
            .{ .name = "[0]", .value = ".ramen", .type = "Dish", .depth = 2 },
            .{ .name = "[1]", .value = ".green_tea", .type = "Dish", .depth = 2 },
            .{ .name = "[2]", .value = ".rice", .type = "Dish", .depth = 2 },
            .{ .name = "kitchen", .type = "Kitchen", .is_open = false },
            .{ .name = "waited_ms", .value = "18250", .type = "u64", .changed = true },
        },
    });
}
```

## Reference

From [`src/widget/variable_inspector.zig`](../../src/widget/variable_inspector.zig).

```zig
pub const VariableInspector = struct {
    /// Only those that are shown, as a tree from the top down.
    variables: []const Variable = &.{},
    selected: usize = 0,
    offset: usize = 0,
    toggled: ?usize = null,
    edited: ?usize = null,
    show_types: bool = true,
    focused: bool = true,
    style: Style = .{},
    name_style: Style = Style.default.withFg(.cyan),
    type_style: Style = Style.default.withDim(),
    changed_style: Style = Style.default.withFg(.yellow).withBold(),
    selected_style: Style = Style.default.withReverse(),

    /// The variable to open or close, once. The caller changes the list, so
    /// that values are read only when they are looked at.
    pub fn takeToggled(self: *VariableInspector) ?usize;

    /// The variable to change, once.
    pub fn takeEdited(self: *VariableInspector) ?usize;

    /// Right and Left open and close, and Left on a part goes to what it is
    /// in. Enter asks to change a value.
    pub fn handleKey(self: *VariableInspector, key: Key, area: Rect) bool;

    /// A click selects, and opens or closes at the sign before the name. A
    /// double click asks to change a value.
    pub fn handleMouse(self: *VariableInspector, event: MouseEvent, area: Rect) bool;

    pub fn render(self: VariableInspector, area: Rect, buf: *Buffer) void;
};

pub const Variable = struct {
    name: []const u8,
    value: []const u8 = "",
    type: []const u8 = "",
    /// How deep it is, 0 for the outermost.
    depth: u16 = 0,
    /// Whether its parts can be shown. Null when it has none. The parts are
    /// the next variables, one deeper.
    is_open: ?bool = null,
    changed: bool = false,
};
```
