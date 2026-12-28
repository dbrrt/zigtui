# Accordion

`Accordion`: headings one below the other, with the body of the open ones
between them.

Render each body into `bodyArea`, which is empty for closed sections.

![Accordion](../screenshots/accordion.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawAccordion(s: *Stage) !void {
    const flags = try s.keep([_]bool{ false, true, false });
    const accordion = try s.keep(@as(zui.Accordion, .{
        .sections = &.{ .{ .title = .{ .text = "Mains" } }, .{ .title = .{ .text = "Drinks" } }, .{ .title = .{ .text = "Sweets" } } },
        .open = flags,
        .cursor = 1,
        .focused = true,
    }));
    try s.show(accordion, s.area);
    _ = try s.on(accordion.bodyArea(1, s.area), zui.Paragraph{ .content = "Tea\nWine\nLemonade" });
}
```

## Reference

From [`src/widget/accordion.zig`](../../src/widget/accordion.zig).

```zig
pub const Accordion = struct {
    sections: []const AccordionSection,
    /// Which sections are open, one flag per section, owned by the caller.
    open: []bool,
    /// Section the keys act on.
    cursor: usize = 0,
    /// Allow more than one to be open.
    multiple: bool = false,
    focused: bool = false,
    style: Style = Style.default.withBold(),
    focused_style: Style = Style.default.withReverse(),
    expanded_symbol: []const u8 = "▾ ",
    collapsed_symbol: []const u8 = "▸ ",
    /// Columns the bodies are moved to the right.
    indent: u16 = 2,

    /// Sections past this many are not drawn.
    pub const max_sections = 64;

    pub fn isOpen(self: Accordion, i: usize) bool;

    pub fn toggle(self: *Accordion, i: usize) void;

    pub fn bodyArea(self: Accordion, i: usize, area: Rect) Rect;

    /// Up and Down go through the headings. Enter and Space toggle, Right
    /// opens and Left closes. Returns whether the key was consumed.
    pub fn handleKey(self: *Accordion, key: Key) bool;

    /// A left press on a heading toggles it. Returns whether the event was
    /// consumed. `area` is the one passed to `render`.
    pub fn handleMouse(self: *Accordion, event: MouseEvent, area: Rect) bool;

    /// Draws the headings only.
    pub fn render(self: Accordion, area: Rect, buf: *Buffer) void;
};

pub const AccordionSection = struct {
    title: Content,
    /// Height of the body. `.fill` shares what the headings leave.
    height: geometry.Constraint = .fill,
};
```
