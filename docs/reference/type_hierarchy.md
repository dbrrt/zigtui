# TypeHierarchy

`TypeHierarchy`: supertypes or subtypes of a symbol, indented by depth with
their kind and definition site.

![TypeHierarchy](../screenshots/type_hierarchy.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawTypeHierarchy(s: *Stage) !void {
    try s.widget(zui.code.TypeHierarchy{
        .root = "MenuItem",
        .selected = 1,
        .nodes = &.{
            .{ .name = "HotDish", .kind = .trait, .file = "menu.zig", .line = 18 },
            .{ .name = "MisoRamen", .kind = .@"struct", .file = "ramen.zig", .line = 42, .depth = 1 },
            .{ .name = "SpicyTonkotsu", .kind = .@"struct", .file = "ramen.zig", .line = 96, .depth = 1 },
            .{ .name = "ColdSide", .kind = .@"enum", .file = "sides.zig", .line = 11 },
        },
    });
}
```

## Reference

From [`src/widget/type_hierarchy.zig`](../../src/widget/type_hierarchy.zig).

```zig
pub const TypeHierarchy = struct {
    root: []const u8 = "",
    direction: enum { supertypes, subtypes } = .subtypes,
    nodes: []const TypeNode = &.{},
    selected: usize = 0,
    offset: usize = 0,
    request: ?Request = null,
    focused: bool = true,
    style: Style = .{},
    root_style: Style = Style.default.withFg(.yellow).withBold(),
    type_style: Style = Style.default.withFg(.cyan),
    kind_style: Style = Style.default.withFg(.magenta),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub const Request = union(enum) { jump: usize, flip_direction };

    /// What the user asked for, once.
    pub fn takeRequest(self: *TypeHierarchy) ?Request;

    /// Tab or `m` flips between supertypes and subtypes, and Enter jumps to
    /// the selected type.
    pub fn handleKey(self: *TypeHierarchy, key: Key, area: Rect) bool;

    /// Clicking the header flips direction, a double click jumps to a type,
    /// and the wheel scrolls.
    pub fn handleMouse(self: *TypeHierarchy, event: MouseEvent, area: Rect) bool;

    pub fn render(self: TypeHierarchy, area: Rect, buf: *Buffer) void;
};

pub const TypeNode = struct {
    name: []const u8,
    kind: enum { trait, @"struct", @"enum", class } = .@"struct",
    file: []const u8 = "",
    line: u32 = 0,
    depth: u8 = 0,
};
```
