# TerminalPane

`TerminalPane`: another program inside a part of the screen.

```zig
var cells: [200 * 1000]zui.Cell = undefined;
var emulator: zui.Emulator = .init(&cells, 200, size);
var pty: zui.Pty = try .spawn(.{ .argv = &.{"bash"}, .environ = init.minimal.environ, .size = size });
// On each tick:
_ = pty.pump(&emulator);
```

![TerminalPane](../screenshots/terminal_pane.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawTerminalPane(s: *Stage) !void {
    const cells = try s.once(@as([44 * 20]zui.Cell, undefined));
    const emulator = try s.once(@as(zui.Emulator, if (s.first) .init(cells, 44, .{ .width = 42, .height = 5 }) else undefined));
    if (s.first) emulator.write("\x1b[1;32m~/menu\x1b[m $ zig build test\r\n\x1b[32m✓\x1b[m 512 tests passed\r\n\x1b[1;32m~/menu\x1b[m $ git status -s\r\n\x1b[31m M\x1b[m soups.md\r\n\x1b[1;32m~/menu\x1b[m $ ");
    const box = try s.keep(@as(zui.Block, .{ .title = " zsh ", .style = zui.Style.default.withDim() }));
    try s.show(box, s.area);
    _ = try s.on(box.innerArea(s.area), zui.TerminalPane{ .emulator = emulator, .focused = true });
}
```

## Reference

From [`src/widget/terminal_pane.zig`](../../src/widget/terminal_pane.zig).

```zig
pub const TerminalPane = struct {
    emulator: *Emulator,
    /// The first row to show, counted as `Emulator.row` does. Null follows
    /// the program.
    at: ?usize = null,
    focused: bool = false,
    cursor_style: Style = Style.default.withReverse(),

    /// Resizes the emulator to the area it is drawn in. Returns whether that
    /// changed anything, and then `Pty.resize` has to know as well.
    pub fn fit(self: *TerminalPane, area: Rect) bool;

    /// Scrolls by rows, up when negative.
    pub fn scrollBy(self: *TerminalPane, rows: isize) void;

    /// Shift+PageUp and Shift+PageDown go through the history. Every other
    /// key is for the program. Returns whether the key was consumed: keep
    /// one for yourself, to leave the pane, and look at it first.
    pub fn handleKey(self: *TerminalPane, key: Key) bool;

    /// The wheel goes through the history, or moves in a full-screen
    /// program. Programs that ask for the mouse get every event. Returns
    /// whether the event was consumed.
    pub fn handleMouse(self: *TerminalPane, event: MouseEvent, area: Rect) bool;

    pub fn render(self: TerminalPane, area: Rect, buf: *Buffer) void;
};
```
