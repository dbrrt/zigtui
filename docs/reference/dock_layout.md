# DockLayout

`DockLayout`: panes that can be split, stacked as tabs, moved by their
tab, and saved.

A pane is a number, which is also its place in `titles`:

```zig
var dock: zui.DockLayout = .init(&.{ "Files", "Editor", "Log" }, 0);
dock.add(1, 0, .right);
dock.add(2, 1, .below);
dock.render(area, buf);
if (dock.paneArea(1, area)) |inside| self.editor.render(inside, buf);
```

![DockLayout](../screenshots/dock_layout.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawDockLayout(s: *Stage) !void {
    const dock = try s.keep(@as(zui.DockLayout, .init(&.{ "Files", "menu.md", "soups.md", "Log" }, 0)));
    if (s.first) {
        dock.add(1, 0, .right);
        dock.add(2, 1, .tab);
        dock.add(3, 2, .below);
        dock.focus(2);
        dock.nodes[0].split.pane.ratio = 0.3;
    }
    try s.show(dock, s.area);
    if (dock.paneArea(0, s.area)) |pane| _ = try s.on(pane, zui.Paragraph{ .content = "menu.md\nsoups.md" });
    if (dock.paneArea(2, s.area)) |pane| _ = try s.on(pane, zui.Paragraph{ .content = "# Soups\nramen 12" });
    if (dock.paneArea(3, s.area)) |pane| _ = try s.on(pane, zui.Paragraph{ .content = "saved soups.md" });
}
```

## Reference

From [`src/widget/dock_layout.zig`](../../src/widget/dock_layout.zig).

```zig
pub const DockLayout = struct {
    titles: []const []const u8,
    nodes: [max_nodes]Node = @splat(.free),
    /// The pane that has the focus.
    active: usize = 0,
    /// The divider being moved, and the tab.
    resizing: ?usize = null,
    dragging: ?usize = null,
    pointer: geometry.Position = .{ .x = 0, .y = 0 },
    style: Style = .{},
    selected_style: Style = Style.default.withReverse(),
    active_style: Style = Style.default.withBold(),
    border_style: Style = Style.default.withDim(),
    marker_style: Style = Style.default.withBg(.blue),

    pub const max_panes = 16;

    /// Where a pane goes, seen from another one.
    pub const Side = enum { tab, left, right, above, below };

    /// Starts with one pane.
    pub fn init(titles: []const []const u8, pane: usize) DockLayout;

    pub fn contains(self: *const DockLayout, pane: usize) bool;

    /// Puts a pane next to `target`, or behind the same tabs. One that is
    /// already there moves. It gets the focus. Does nothing without a target,
    /// or with more than `max_panes`.
    pub fn add(self: *DockLayout, pane: usize, target: usize, side: Side) void;

    /// Takes a pane away. The last one stays.
    pub fn remove(self: *DockLayout, pane: usize) void;

    /// Gives a pane the focus, and brings its tab to the front.
    pub fn focus(self: *DockLayout, pane: usize) void;

    /// Where to draw a pane, under its tab. Null when another tab covers it.
    pub fn paneArea(self: *const DockLayout, pane: usize, area: Rect) ?Rect;

    /// Alt with an arrow goes to the pane on that side, and Ctrl+PageUp and
    /// Ctrl+PageDown go through the tabs. Returns whether the key was
    /// consumed. `area` is the one passed to `render`.
    pub fn handleKey(self: *DockLayout, key: Key, area: Rect) bool;

    /// A press on a tab or in a pane gives it the focus. Dividers and tabs
    /// can be dragged. Returns whether the event was consumed: a press in a
    /// pane is not, so pass it on to what is there.
    pub fn handleMouse(self: *DockLayout, event: MouseEvent, area: Rect) bool;

    /// Draws the tabs and the dividers. Draw the panes after it, and then
    /// `renderDrop`.
    pub fn render(self: DockLayout, area: Rect, buf: *Buffer) void;

    /// Shows where the tab being dragged would go.
    pub fn renderDrop(self: DockLayout, area: Rect, buf: *Buffer) void;

    /// Writes the arrangement as text, for `load`: `h500([0*],[1,2*])` has
    /// pane 0 at the left with half of the width, and at the right the tabs 1
    /// and 2, of which 2 is shown.
    pub fn save(self: *const DockLayout, w: *std.Io.Writer) std.Io.Writer.Error!void;

    /// Takes an arrangement that `save` wrote. Changes nothing when it is
    /// damaged or names a pane that does not exist.
    pub fn load(self: *DockLayout, saved: []const u8) error{InvalidLayout}!void;
};
```
