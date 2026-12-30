# TextArea

`TextArea`: a multi-line editable field.

Like `TextInput` it owns its text, reports which keys it consumed, and
has the same selection, clipboard and undo. It also moves across lines,
scrolls, and can wrap long lines and number them.

![TextArea](../screenshots/text_area.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawTextArea(s: *Stage) !void {
    const area = try s.once(zui.TextArea.init(s.arena));
    if (s.first) {
        try area.setText("no coriander, extra broth please\nfor two");
        area.line_numbers = true;
        area.wrap = true;
        area.fit(s.area);
    }
    try s.show(area, s.area);
}
```

## Reference

From [`src/widget/text_area.zig`](../../src/widget/text_area.zig).

```zig
pub const TextArea = struct {
    value: std.ArrayList(u8) = .empty,
    allocator: std.mem.Allocator,
    /// Cursor as a byte offset into `value`, always on a codepoint
    /// boundary.
    cursor: usize = 0,
    /// First visible row.
    scroll: u16 = 0,
    /// First visible column. Stays 0 with `wrap`.
    scroll_x: u16 = 0,
    placeholder: []const u8 = "",
    style: Style = .{},
    placeholder_style: Style = Style.default.withDim(),
    /// Colors the text as code. See `syntax.Language.named`.
    language: ?*const syntax.Language = null,
    colors: syntax.Colors = .{},
    focused: bool = true,
    /// Enter inserts a newline when true; when false it is left for the
    /// caller, which is what you want for a submit-on-enter form.
    accepts_newlines: bool = true,
    /// Continue long lines on the next row. Needs `fit` before `render`.
    wrap: bool = false,
    /// Number the lines at the left.
    line_numbers: bool = false,
    /// Signs at the left of some lines, such as errors or breakpoints.
    markers: []const Marker = &.{},
    gutter_style: Style = Style.default.withDim(),
    /// Start a new line with the blanks of the one before.
    auto_indent: bool = false,
    /// Columns between tab stops.
    tab_width: u16 = 4,
    /// What Tab inserts. By default it is left for moving the focus.
    tab_key: enum { none, spaces, tab } = .none,
    /// Other end of the selection, or null for none.
    anchor: ?usize = null,
    selection_style: Style = Style.default.withReverse(),
    history: edit.History = .{},
    clipboard: std.ArrayList(u8) = .empty,
    copied: bool = false,
    dragging: bool = false,
    /// Size of the text on screen, set by `fit`.
    columns: u16 = 0,
    page: u16 = 10,
    /// Where some of the rows start, to find the others from there. `fit`
    /// fills this in. After changing bytes of `value` yourself, without
    /// changing how many there are, call `textChanges(0, value.items.len)`.
    marks: Marks = .{},

    pub const Marker = struct {
        /// Counted from zero.
        line: usize,
        symbol: []const u8 = "●",
        style: Style = .{},
    };

    pub fn init(allocator: std.mem.Allocator) TextArea;

    pub fn deinit(self: *TextArea) void;

    pub fn text(self: *const TextArea) []const u8;

    /// Replaces the text. This cannot be undone.
    pub fn setText(self: *TextArea, new_text: []const u8) !void;

    pub fn clear(self: *TextArea) void;

    /// The selected text, empty when nothing is selected.
    pub fn selected(self: *const TextArea) []const u8;

    pub fn selectAll(self: *TextArea) void;

    /// Text that was just copied or cut, once. Valid until the next key.
    pub fn takeCopied(self: *TextArea) ?[]const u8;

    /// Inserts text from a `.paste` event.
    pub fn paste(self: *TextArea, pasted: []const u8) !void;

    /// Number of lines in the value; always at least one.
    pub fn lineCount(self: *const TextArea) u16;

    /// Cursor position as a (line, column) pair, both zero-based. The
    /// column is measured in display columns, not bytes.
    pub fn cursorRowCol(self: *const TextArea) struct { row: u16, col: u16 };

    /// Call it before changing `value` from the byte `at` on. The functions
    /// of this widget do so themselves.
    pub fn textChanges(self: *TextArea, at: usize, new_len: usize) void;

    /// The part of `area` the text goes in, right of the gutter.
    /// The part of `area` with the text, next to the numbers and signs.
    pub fn body(self: *const TextArea, area: Rect) Rect;

    /// Handles one key, returning whether it was consumed.
    pub fn handleKey(self: *TextArea, key: Key) !bool;

    /// A left press moves the cursor, a drag selects, a double click selects
    /// a word, and the wheel scrolls. Returns whether the event was consumed.
    /// `area` is the one passed to `render`.
    ///
    /// The wheel moves `scroll` and leaves the cursor alone, so call `fit`
    /// when a key was handled, not every frame.
    pub fn handleMouse(self: *TextArea, event: MouseEvent, area: Rect) bool;

    /// Rows the text takes. With `wrap` that is for the size given to `fit`.
    pub fn rowCount(self: *const TextArea) usize;

    /// Scrolls so the cursor line is visible in a field `height` rows tall.
    /// `fit` also scrolls sideways, and is needed for `wrap`.
    pub fn scrollToCursor(self: *TextArea, height: u16) void;

    /// Takes on the size of `area` and scrolls so the cursor is visible.
    pub fn fit(self: *TextArea, area: Rect) void;

    /// Where the terminal cursor belongs. Returns null when unfocused or
    /// when the cursor has scrolled out of view.
    pub fn cursorPosition(self: *const TextArea, area: Rect) ?Position;

    pub fn render(self: TextArea, area: Rect, buf: *Buffer) void;
};
```
