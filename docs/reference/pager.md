# Pager

`Pager`: long text on a whole screen, with search, marks and the
position, like `less`.

The text may have colors, see `AnsiText`.

![Pager](../screenshots/pager.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawPager(s: *Stage) !void {
    const pager = try s.keep(@as(zui.Pager, .{
        .content = "Ramen is a noodle soup.\nIt has broth, noodles, a sauce\nand toppings.\n\nThe noodles are made of wheat.\nTsukemen has cold noodles.\nAbura soba has no soup.\n",
        .title = "ramen.txt",
    }));
    if (s.first) {
        for ("noodles") |c| _ = pager.search.handleKey(.{ .code = .{ .char = c } });
    }
    try s.show(pager, s.area);
}
```

## Reference

From [`src/widget/pager.zig`](../../src/widget/pager.zig).

```zig
pub const Pager = struct {
    content: []const u8,
    title: []const u8 = "",
    scroll: usize = 0,
    wrap: bool = true,
    search: Filter = .{},
    /// What the next key is for: a letter of the search, or the name of a
    /// mark.
    pending: enum { none, search, set_mark, go_to_mark } = .none,
    /// Row of each mark, a to z.
    marks: [26]?usize = @splat(null),
    /// The last search found nothing.
    not_found: bool = false,
    focused: bool = true,
    style: Style = .{},
    match_style: Style = Style.default.withReverse(),
    status_style: Style = Style.default.withReverse(),

    /// How much of the text is above the end of the window, 0 to 100.
    pub fn percentage(self: *const Pager, area: Rect) u8;

    /// Goes to the next row with a match, or the previous one.
    pub fn findNext(self: *Pager, direction: enum { forward, back }, area: Rect) void;

    /// - Arrows, j, k, paging, Space and b, g and G scroll.
    /// - `/` searches, n and N go to the next and previous match.
    /// - m and a letter set a mark, ' and the letter go back to it.
    /// - Escape ends the search.
    ///
    /// Returns whether the key was consumed. `area` is the one passed to
    /// `render`.
    pub fn handleKey(self: *Pager, key: Key, area: Rect) bool;

    /// The wheel scrolls. Returns whether the event was consumed.
    pub fn handleMouse(self: *Pager, event: MouseEvent, area: Rect) bool;

    pub fn render(self: Pager, area: Rect, buf: *Buffer) void;
};
```
