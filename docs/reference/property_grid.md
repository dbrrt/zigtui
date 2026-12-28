# PropertyGrid

`PropertyGrid`: names with a value each, edited in the way that suits it.

The values live in your model. The grid changes them through pointers.

![PropertyGrid](../screenshots/property_grid.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawPropertyGrid(s: *Stage) !void {
    const name = try s.once(@as(zui.TextInput, .init(s.arena)));
    if (s.first) try name.setText("Kim");
    const window = try s.keep(true);
    const seats = try s.keep(@as(i64, 4));
    const menu = try s.keep(@as(usize, 1));
    try s.widget(zui.PropertyGrid{
        .properties = &.{
            .{ .name = "Booking", .value = .heading },
            .{ .name = "Name", .value = .{ .text = name } },
            .{ .name = "Seats", .value = .{ .number = .{ .value = seats, .min = 1, .max = 12 } }, .help = "Left and Right change it" },
            .{ .name = "By the window", .value = .{ .flag = window } },
            .{ .name = "Menu", .value = .{ .choice = .{ .selected = menu, .options = &.{ "lunch", "dinner" } } } },
            .{ .name = "Number", .value = .{ .fixed = "42" } },
        },
        .selected = 2,
        .focused = true,
    });
}
```

## Reference

From [`src/widget/property_grid.zig`](../../src/widget/property_grid.zig).

```zig
pub const PropertyGrid = struct {
    properties: []const Property,
    selected: usize = 0,
    offset: usize = 0,
    /// Typing into a text.
    editing: bool = false,
    focused: bool = false,
    name_width: u16 = 16,
    show_help: bool = true,
    label_style: Style = .{},
    value_style: Style = Style.default.withFg(.blue),
    heading_style: Style = Style.default.withBold(),
    disabled_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),
    input_style: Style = Style.default.withUnderline(),
    help_style: Style = Style.default.withDim(),

    /// Up, Down and paging go through the properties, Left and Right change
    /// the value. Enter flips a flag, takes the next choice, or starts and
    /// ends typing. Returns whether the key was consumed.
    pub fn handleKey(self: *PropertyGrid, key: Key, area: Rect) !bool;

    /// A left press selects, and one on the value of the selected property
    /// changes it as Enter does. The wheel scrolls. Returns whether the
    /// event was consumed.
    pub fn handleMouse(self: *PropertyGrid, event: MouseEvent, area: Rect) bool;

    pub fn cursorPosition(self: *const PropertyGrid, area: Rect) ?geometry.Position;

    pub fn render(self: PropertyGrid, area: Rect, buf: *Buffer) void;
};

pub const Property = struct {
    name: []const u8,
    value: Value,
    /// Shown under the grid while it is selected.
    help: []const u8 = "",

    pub const Value = union(enum) {
        /// Only shown.
        fixed: []const u8,
        text: *TextInput,
        flag: *bool,
        number: Number,
        choice: Choice,
        /// Starts a group. It cannot be selected.
        heading,
    };

    pub const Number = struct {
        value: *i64,
        min: i64 = std.math.minInt(i64),
        max: i64 = std.math.maxInt(i64),
        step: i64 = 1,
        unit: []const u8 = "",
    };

    pub const Choice = struct { selected: *usize, options: []const []const u8 };
};
```
