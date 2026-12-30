# SymbolBreadcrumb

`SymbolBreadcrumb`: file, container, and symbol path bar (`src/order.zig ›
Order › totalCents`) with an expandable sibling picker at each step.

![SymbolBreadcrumb](../screenshots/symbol_breadcrumb.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawSymbolBreadcrumb(s: *Stage) !void {
    try s.widget(zui.code.SymbolBreadcrumb{
        .active_step = 2,
        .open = true,
        .selected = 1,
        .steps = &.{
            .{ .kind = "file", .name = "ticket.zig" },
            .{ .kind = "struct", .name = "Ticket", .siblings = &.{ "Course", "Ticket", "SeatSplit" } },
            .{ .kind = "fn", .name = "totalYen", .siblings = &.{ "fireCourse", "totalYen", "applyTax", "voidLine" } },
        },
    });
}
```

## Reference

From [`src/widget/symbol_breadcrumb.zig`](../../src/widget/symbol_breadcrumb.zig).

```zig
pub const SymbolBreadcrumb = struct {
    steps: []const BreadcrumbCrumb = &.{},
    active_step: usize = 0,
    open: bool = false,
    selected: usize = 0,
    offset: usize = 0,
    picked: ?BreadcrumbTarget = null,
    separator: []const u8 = " › ",
    empty_text: []const u8 = "No symbol path",
    focused: bool = true,
    style: Style = .{},
    kind_accent_style: Style = Style.default.withFg(.cyan),
    title_style: Style = Style.default.withBold(),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    /// Target step and sibling chosen with Enter or click, once.
    pub fn takePicked(self: *SymbolBreadcrumb) ?BreadcrumbTarget;

    pub fn handleKey(self: *SymbolBreadcrumb, key: Key, area: Rect) bool;

    pub fn handleMouse(self: *SymbolBreadcrumb, event: MouseEvent, area: Rect) bool;

    pub fn render(self: SymbolBreadcrumb, area: Rect, buf: *Buffer) void;
};

pub const BreadcrumbCrumb = struct {
    kind: []const u8 = "",
    name: []const u8,
    siblings: []const []const u8 = &.{},
};

pub const BreadcrumbTarget = struct {
    step: usize,
    sibling: usize,
};
```
