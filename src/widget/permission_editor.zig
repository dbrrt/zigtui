//! `PermissionEditor`: who may read, write and run a file, as boxes to check.
//! The number and the letters are below.

const std = @import("std");
const buffer_mod = @import("../buffer.zig");
const event_mod = @import("../event.zig");
const geometry = @import("../geometry.zig");
const rows = @import("../rows.zig");
const style_mod = @import("../style.zig");

const Buffer = buffer_mod.Buffer;
const Key = event_mod.Key;
const MouseEvent = event_mod.MouseEvent;
const Rect = geometry.Rect;
const Style = style_mod.Style;

pub const PermissionEditor = struct {
    /// The nine bits, such as 0o755.
    mode: u9 = 0o644,
    /// The box under the cursor, 0 to 8 from the top left.
    cursor: u8 = 0,
    focused: bool = true,
    style: Style = .{},
    on_style: Style = Style.default.withFg(.green),
    title_style: Style = Style.default.withDim(),
    /// Everybody may write.
    warning_style: Style = Style.default.withFg(.yellow),
    selected_style: Style = Style.default.withReverse(),

    const who = [_][]const u8{ "owner", "group", "others" };
    const what = [_][]const u8{ "read", "write", "run" };

    fn bit(at: u8) u9 {
        return @as(u9, 1) << @intCast(8 - @min(at, 8));
    }

    /// Such as `rwxr-xr-x`.
    pub fn letters(self: PermissionEditor) [9]u8 {
        var out = "rwxrwxrwx".*;
        for (&out, 0..) |*c, i| {
            if (self.mode & bit(@intCast(i)) == 0) c.* = '-';
        }
        return out;
    }

    /// The arrow keys move, Space and Enter change a box, and three digits
    /// from 0 to 7 change a row each.
    pub fn handleKey(self: *PermissionEditor, key: Key) bool {
        if (!self.focused) return false;
        const at = @min(self.cursor, 8);
        if (key.is(.enter) or key.matches(' ', .{})) {
            self.mode ^= bit(at);
            return true;
        }
        if (key.code == .char and !key.mods.ctrl and !key.mods.alt and key.code.char >= '0' and key.code.char <= '7') {
            const shift: u4 = @intCast(6 - at / 3 * 3);
            const digit: u9 = @intCast(key.code.char - '0');
            self.mode = self.mode & ~(@as(u9, 7) << shift) | digit << shift;
            self.cursor = (at / 3 * 3 + 3) % 9;
            return true;
        }
        self.cursor = switch (key.code) {
            .up => if (at >= 3) at - 3 else return false,
            .down => if (at < 6) at + 3 else return false,
            .left => if (at % 3 > 0) at - 1 else return false,
            .right => if (at % 3 < 2) at + 1 else return false,
            else => return false,
        };
        return true;
    }

    fn boxRect(area: Rect, at: usize) Rect {
        const row = rows.rowRect(area, @min(at / 3 + 1, area.height));
        return rows.first(rows.skip(row, 8 + at % 3 * 7), 3);
    }

    /// A click changes a box.
    pub fn handleMouse(self: *PermissionEditor, event: MouseEvent, area: Rect) bool {
        if (!event.isLeft(.press)) return false;
        for (0..9) |at| {
            if (at / 3 + 1 >= area.height or !boxRect(area, at).contains(event.position())) continue;
            self.cursor = @intCast(at);
            self.mode ^= bit(self.cursor);
            return true;
        }
        return false;
    }

    pub fn render(self: PermissionEditor, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const title = self.title_style.over(self.style);
        for (what, 0..) |name, i| _ = rows.left(rows.first(rows.skip(rows.rowRect(area, 0), 8 + i * 7), 6), name, title, buf);
        for (0..9) |at| {
            if (at / 3 + 1 >= area.height) break;
            if (at % 3 == 0) rows.cut(rows.first(rows.rowRect(area, at / 3 + 1), 7), who[at / 3], self.style, buf);
            const on = self.mode & bit(@intCast(at)) != 0;
            var st = if (on) self.on_style.over(self.style) else title;
            if (on and at == 7) st = self.warning_style.over(self.style);
            if (self.focused and at == @min(self.cursor, 8)) st = self.selected_style.over(st);
            _ = rows.left(boxRect(area, at), if (on) "[✓]" else "[ ]", st, buf);
        }
        if (area.height < 5) return;
        const line = rows.skip(rows.leftFmt(rows.rowRect(area, 4), "{o:0>3}", .{self.mode}, self.style.withBold(), buf), 5);
        const rest = rows.skip(rows.left(line, &self.letters(), self.style, buf), 2);
        if (self.mode & 0o002 != 0) rows.cut(rest, "! all may write", self.warning_style.over(self.style), buf);
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "boxes, digits and letters" {
    var editor: PermissionEditor = .{};
    try expectRender(testing.allocator, 28, 5, editor,
        \\        read   write  run
        \\owner   [✓]    [✓]    [ ]
        \\group   [✓]    [ ]    [ ]
        \\others  [✓]    [ ]    [ ]
        \\644     rw-r--r--
    );
    for ("755") |c| try testing.expect(editor.handleKey(.{ .code = .{ .char = c } }));
    try testing.expectEqual(0o755, editor.mode);
    try testing.expectEqual(0, editor.cursor);
    _ = editor.handleKey(.{ .code = .right });
    _ = editor.handleKey(.{ .code = .{ .char = ' ' } });
    try testing.expectEqualStrings("r-xr-xr-x", &editor.letters());
}
