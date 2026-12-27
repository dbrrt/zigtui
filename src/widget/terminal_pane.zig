//! `TerminalPane`: another program inside a part of the screen.
//!
//! ```zig
//! var cells: [200 * 1000]zui.Cell = undefined;
//! var emulator: zui.Emulator = .init(&cells, 200, size);
//! var pty: zui.Pty = try .spawn(.{ .argv = &.{"bash"}, .environ = init.minimal.environ, .size = size });
//! // On each tick:
//! _ = pty.pump(&emulator);
//! ```

const Emulator = @import("../emulator.zig").Emulator;
const std = @import("std");
const buffer_mod = @import("../buffer.zig");
const event_mod = @import("../event.zig");
const geometry = @import("../geometry.zig");
const rich = @import("../rich.zig");
const style_mod = @import("../style.zig");
const text = @import("../text.zig");

const Buffer = buffer_mod.Buffer;
const Content = rich.Content;
const Key = event_mod.Key;
const MouseEvent = event_mod.MouseEvent;
const Rect = geometry.Rect;
const Style = style_mod.Style;

pub const TerminalPane = struct {
    emulator: *Emulator,
    /// The first row to show, counted as `Emulator.row` does. Null follows
    /// the program.
    at: ?usize = null,
    focused: bool = false,
    cursor_style: Style = Style.default.withReverse(),

    /// Resizes the emulator to the area it is drawn in. Returns whether that
    /// changed anything, and then `Pty.resize` has to know as well.
    pub fn fit(self: *TerminalPane, area: Rect) bool {
        const before = self.emulator.size;
        self.emulator.resize(.{ .width = area.width, .height = area.height });
        const after = self.emulator.size;
        return before.width != after.width or before.height != after.height;
    }

    fn firstRow(self: *const TerminalPane) usize {
        const top = self.emulator.top;
        const at = self.at orelse return top;
        return if (self.emulator.historyRows() == 0) top else std.math.clamp(at, self.emulator.first, top);
    }

    /// Scrolls by rows, up when negative.
    pub fn scrollBy(self: *TerminalPane, rows: isize) void {
        const from = self.firstRow();
        const distance = @abs(rows);
        const to = if (rows < 0) @max(from -| distance, self.emulator.top - self.emulator.historyRows()) else from +| distance;
        self.at = if (to >= self.emulator.top) null else to;
    }

    /// Shift+PageUp and Shift+PageDown go through the history. Every other
    /// key is for the program. Returns whether the key was consumed: keep
    /// one for yourself, to leave the pane, and look at it first.
    pub fn handleKey(self: *TerminalPane, key: Key) bool {
        if (!self.focused) return false;
        if (key.mods.shift and (key.is(.page_up) or key.is(.page_down))) {
            const page: isize = @max(self.emulator.size.height, 2) - 1;
            self.scrollBy(if (key.is(.page_up)) -page else page);
            return true;
        }
        self.at = null;
        return self.emulator.sendKey(key);
    }

    /// The wheel goes through the history, or moves in a full-screen
    /// program. Programs that ask for the mouse get every event. Returns
    /// whether the event was consumed.
    pub fn handleMouse(self: *TerminalPane, event: MouseEvent, area: Rect) bool {
        if (!area.contains(event.position())) return false;
        var inside = event;
        inside.col -= area.x;
        inside.row -= area.y;
        if (self.at == null and self.emulator.sendMouse(inside)) return true;
        if (event.action != .scroll_up and event.action != .scroll_down) return false;
        const up = event.action == .scroll_up;
        if (self.emulator.main != null) {
            for (0..MouseEvent.scroll_step) |_| _ = self.emulator.sendKey(.{ .code = if (up) .up else .down });
        } else self.scrollBy(if (up) -@as(isize, MouseEvent.scroll_step) else MouseEvent.scroll_step);
        return true;
    }

    pub fn render(self: TerminalPane, area: Rect, buf: *Buffer) void {
        const term = self.emulator;
        const first = self.firstRow();
        const width = @min(area.width, term.size.width);
        for (0..@min(area.height, term.size.height)) |y| {
            for (term.row(first + y)[0..width], 0..) |*cell, x| {
                if (cell.width == 0) continue;
                // Half of a wide character is cut off.
                const symbol = if (x + cell.width > width) " " else cell.bytes();
                _ = buf.setCell(area.x + @as(u16, @intCast(x)), area.y + @as(u16, @intCast(y)), symbol, cell.style);
            }
        }
        const cursor = term.cursor;
        const y = term.top - first + cursor.y;
        if (!self.focused or !term.modes.cursor_visible or cursor.x >= width or y >= area.height) return;
        var x = area.x + cursor.x;
        const row = area.y + @as(u16, @intCast(y));
        if (!buf.area.contains(.{ .x = x, .y = row })) return;
        if (buf.getCell(x, row).width == 0 and x > area.x) x -= 1;
        const under = buf.getCell(x, row).*;
        _ = buf.setCell(x, row, under.bytes(), self.cursor_style.over(under.style));
    }
};

test "a program's screen, its history and its keys" {
    const testing = std.testing;
    const expectRender = @import("../testing.zig").expectRender;
    var cells: [12 * 20]buffer_mod.Cell = undefined;
    var term: Emulator = .init(&cells, 12, .{ .width = 12, .height = 3 });
    var pane: TerminalPane = .{ .emulator = &term, .focused = true };
    term.write("1\r\n2\r\n3\r\n4\r\n\x1b[32m$\x1b[m 世");
    try expectRender(testing.allocator, 12, 3, pane, "3\n4\n$ 世");
    try expectRender(testing.allocator, 3, 3, pane, "3\n4\n$");
    try testing.expect(pane.handleKey(.{ .code = .page_up, .mods = .{ .shift = true } }));
    try expectRender(testing.allocator, 12, 3, pane, "1\n2\n3");
    // New output does not move what is being read.
    term.write("\r\nmore");
    try expectRender(testing.allocator, 12, 3, pane, "1\n2\n3");
    const area: Rect = .init(0, 0, 12, 3);
    try testing.expect(pane.handleMouse(.{ .col = 0, .row = 0, .button = .none, .action = .scroll_down }, area));
    try testing.expectEqual(null, pane.at);
    try testing.expect(pane.handleKey(.{ .code = .{ .char = 'q' } }));
    try testing.expectEqualStrings("q", term.pending());
    try testing.expect(pane.fit(.init(0, 0, 8, 2)));
    try testing.expect(!pane.fit(.init(0, 0, 8, 2)));
    for (0..14) |w| for (0..5) |h| {
        var buf = try Buffer.init(testing.allocator, .init(0, 0, @intCast(w), @intCast(h)));
        defer buf.deinit();
        pane.render(buf.area, &buf);
    };
}
