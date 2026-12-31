# FormatDiffCard

`FormatDiffCard`: style-rule preview comparing unformatted and formatted
code side-by-side as line width, indent spaces, or wrap mode toggle.

![FormatDiffCard](../screenshots/format_diff_card.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawFormatDiffCard(s: *Stage) !void {
    try s.widget(zui.code.FormatDiffCard{
        .title = "Formatter Preview",
        .line_width = 100,
        .indent_spaces = 4,
        .wrap_mode = .compact,
        .selected = 0,
        .lines = &.{
            .{ .before = "const r={.salt=2,.butter=18};", .after = "const r = .{ .salt = 2, .butter = 18 };", .changed = true },
            .{ .before = "if(t>62){return error.Split;}", .after = "if (t > 62) return error.Split;", .changed = true },
            .{ .before = "return whisk(r);", .after = "return whisk(r);", .changed = false },
        },
    });
}
```

## Reference

From [`src/widget/format_diff_card.zig`](../../src/widget/format_diff_card.zig).

```zig
pub const FormatDiffCard = struct {
    title: []const u8 = "Formatter Preview",
    line_width: u16 = 100,
    indent_spaces: u8 = 4,
    wrap_mode: FormatWrapMode = .compact,
    lines: []const FormatPairLine = &.{},
    selected: usize = 0,
    apply_requested: bool = false,
    show_options: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No code sample to format",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    opt_info_style: Style = Style.default.withFg(.cyan),
    before_danger_style: Style = Style.default.withFg(.red),
    after_success_style: Style = Style.default.withFg(.green),
    wrap_accent_style: Style = Style.default.withFg(.magenta).withBold(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn changedCount(self: FormatDiffCard) usize;

    pub fn takeApply(self: *FormatDiffCard) bool;

    pub fn wrapLabel(m: FormatWrapMode) []const u8;

    pub fn handleKey(self: *FormatDiffCard, key: Key) bool;

    pub fn handleMouse(self: *FormatDiffCard, event: MouseEvent, area: Rect) bool;

    pub fn render(self: FormatDiffCard, area: Rect, buf: *Buffer) void;
};

pub const FormatWrapMode = enum {
    preserve,
    compact,
    tall,
};

pub const FormatPairLine = struct {
    before: []const u8,
    after: []const u8,
    changed: bool = false,
};
```
