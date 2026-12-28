# FilterBar

`FilterBar`: a line such as `status:open price>10 -late`, taken apart
into terms.

```zig
var terms = self.bar.terms();
while (terms.next()) |term| {
    const value = if (std.mem.eql(u8, term.field, "price")) order.price else ...;
    if (!term.matches(value)) return false;
}
```

![FilterBar](../screenshots/filter_bar.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawFilterBar(s: *Stage) !void {
    const input = try s.once(@as(zui.TextInput, .init(s.arena)));
    if (s.first) try input.setText("status:open price>10 -late cost:3");
    try s.widget(zui.FilterBar{ .input = input, .fields = &.{ "status", "price" }, .focused = true });
}
```

## Reference

From [`src/widget/filter_bar.zig`](../../src/widget/filter_bar.zig).

```zig
pub const FilterBar = struct {
    input: *TextInput,
    /// The fields there are. Others are marked. Empty for any.
    fields: []const []const u8 = &.{},
    focused: bool = false,
    prompt: []const u8 = "/ ",
    style: Style = .{},
    prompt_style: Style = Style.default.withDim(),
    field_style: Style = Style.default.withFg(.blue),
    value_style: Style = Style.default.withFg(.green),
    error_style: Style = Style.default.withFg(.red).withUnderline(),

    pub fn terms(self: *const FilterBar) FilterTerms;

    /// The first field that is not one of `fields`.
    pub fn unknownField(self: *const FilterBar) ?[]const u8;

    /// Edits the query. Returns whether the key was consumed.
    pub fn handleKey(self: *FilterBar, key: Key) !bool;

    pub fn handleMouse(self: *FilterBar, event: MouseEvent, area: Rect) bool;

    pub fn cursorPosition(self: *const FilterBar, area: Rect) ?geometry.Position;

    pub fn render(self: FilterBar, area: Rect, buf: *Buffer) void;
};

/// One condition of a query. All of them must hold.
pub const FilterTerm = struct {
    /// Empty for a word on its own.
    field: []const u8 = "",
    operator: Operator = .contains,
    /// Without its quotes.
    value: []const u8,
    /// Written with a `-` in front.
    negated: bool = false,
    /// Where it is in the query.
    start: usize = 0,
    end: usize = 0,

    /// `:`, `=`, `!=`, `<`, `<=`, `>` and `>=`.
    pub const Operator = enum { contains, equal, not_equal, less, less_or_equal, greater, greater_or_equal };

    /// Whether a value of the field meets it. Numbers compare as numbers,
    /// the rest as text, ignoring the case of ASCII letters.
    pub fn matches(self: FilterTerm, actual: []const u8) bool;
};

/// Steps through the terms of a query. Text that makes no sense as a
/// condition is taken as a word.
pub const FilterTerms = struct {
    query: []const u8,
    i: usize = 0,

    pub fn next(self: *FilterTerms) ?FilterTerm;
};
```
