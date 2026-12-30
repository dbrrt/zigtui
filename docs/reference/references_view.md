# ReferencesView

`ReferencesView`: symbol usages grouped or filtered by declaration, read,
and write access with `file:line` locations and Enter to jump.

![ReferencesView](../screenshots/references_view.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawReferencesView(s: *Stage) !void {
    try s.widget(zui.code.ReferencesView{
        .symbol = "Ticket.total_cents",
        .selected = 1,
        .items = &.{
            .{ .kind = .decl, .file = "ticket.zig", .line = 18, .preview = "total_cents: u64 = 0," },
            .{ .kind = .write, .file = "order.zig", .line = 74, .preview = "ticket.total_cents += line.subtotal();" },
            .{ .kind = .write, .file = "discount.zig", .line = 31, .preview = "ticket.total_cents -|= coupon.off;" },
            .{ .kind = .read, .file = "receipt.zig", .line = 112, .preview = "formatMoney(ticket.total_cents)" },
        },
    });
}
```

## Reference

From [`src/widget/references_view.zig`](../../src/widget/references_view.zig).

```zig
pub const ReferencesView = struct {
    symbol: []const u8 = "",
    items: []const SymbolReference = &.{},
    filter: ReferenceFilter = .all,
    show_header: bool = true,
    selected: usize = 0,
    offset: usize = 0,
    picked: ?usize = null,
    empty_text: []const u8 = "No references",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    decl_accent_style: Style = Style.default.withFg(.magenta).withBold(),
    read_info_style: Style = Style.default.withFg(.cyan),
    write_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    /// Index into `items` chosen with Enter or double-click, once.
    pub fn takePicked(self: *ReferencesView) ?usize;

    /// `f` or Tab cycles the kind filter; Enter jumps to the selected usage.
    pub fn handleKey(self: *ReferencesView, key: Key, area: Rect) bool;

    pub fn handleMouse(self: *ReferencesView, event: MouseEvent, area: Rect) bool;

    pub fn render(self: ReferencesView, area: Rect, buf: *Buffer) void;
};

pub const ReferenceKind = enum { decl, read, write };

pub const ReferenceFilter = enum {
    all,
    decl,
    read,
    write,

    pub fn next(self: ReferenceFilter) ReferenceFilter;

    pub fn matches(self: ReferenceFilter, kind: ReferenceKind) bool;
};

pub const SymbolReference = struct {
    kind: ReferenceKind = .read,
    file: []const u8,
    line: u32 = 1,
    preview: []const u8 = "",
};
```
