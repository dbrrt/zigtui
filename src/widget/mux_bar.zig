//! `MuxBar`: terminal multiplexer session and window bar with zoom, bell,
//! activity, last-window, and prefix-key indicators.

const std = @import("std");
const buffer_mod = @import("../buffer.zig");
const event_mod = @import("../event.zig");
const geometry = @import("../geometry.zig");
const rows = @import("../rows.zig");
const style_mod = @import("../style.zig");
const text_mod = @import("../text.zig");

const Buffer = buffer_mod.Buffer;
const Key = event_mod.Key;
const MouseEvent = event_mod.MouseEvent;
const Rect = geometry.Rect;
const Style = style_mod.Style;

pub const MuxWindow = struct {
    index: u16 = 0,
    name: []const u8,
    zoomed: bool = false,
    bell: bool = false,
    activity: bool = false,
    last: bool = false,
};

pub const MuxBar = struct {
    session: []const u8 = "main",
    windows: []const MuxWindow = &.{},
    active: usize = 0,
    prefix_active: bool = false,
    prefix_label: []const u8 = "^B",
    host: []const u8 = "",
    clock: []const u8 = "",
    picked: ?usize = null,
    focused: bool = true,
    style: Style = .{},
    session_accent_style: Style = Style.default.withFg(.cyan).withBold(),
    prefix_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    bell_danger_style: Style = Style.default.withFg(.red).withBold(),
    activity_info_style: Style = Style.default.withFg(.cyan),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    /// Window index activated with Enter or double-click, once.
    pub fn takePicked(self: *MuxBar) ?usize {
        return rows.take(&self.picked);
    }

    fn formatTab(w: MuxWindow, is_active: bool, out: []u8) []const u8 {
        var flags: [6]u8 = undefined;
        var fn_len: usize = 0;
        if (is_active) {
            flags[fn_len] = '*';
            fn_len += 1;
        } else if (w.last) {
            flags[fn_len] = '-';
            fn_len += 1;
        }
        if (w.zoomed) {
            flags[fn_len] = 'Z';
            fn_len += 1;
        }
        if (w.bell) {
            flags[fn_len] = '!';
            fn_len += 1;
        }
        if (w.activity) {
            flags[fn_len] = '#';
            fn_len += 1;
        }
        const idx = @min(w.index, 99);
        const name_clipped = w.name[0..@min(w.name.len, 24)];
        return std.fmt.bufPrint(out, " {d}:{s}{s} ", .{ idx, name_clipped, flags[0..fn_len] }) catch " ? ";
    }

    fn windowsStartCol(self: MuxBar, area: Rect) u16 {
        var x = area.x;
        if (self.prefix_active and self.prefix_label.len > 0) {
            x +|= text_mod.width(self.prefix_label) +| 3;
        }
        if (self.session.len > 0) {
            x +|= text_mod.width(self.session) +| 3;
        }
        return @min(x, area.right());
    }

    /// Left/Right (or `p`/`n`) switches windows; `0`..`9` jumps by window index.
    pub fn handleKey(self: *MuxBar, key: Key) bool {
        const n = self.windows.len;
        if (!self.focused or n == 0) return false;
        const cur = @min(self.active, n - 1);
        if (key.is(.enter)) {
            self.picked = cur;
            return true;
        }
        if (key.is(.left) or key.matches('h', .{}) or key.matches('p', .{})) {
            self.active = if (cur == 0) n - 1 else cur - 1;
            return true;
        }
        if (key.is(.right) or key.matches('l', .{}) or key.matches('n', .{})) {
            self.active = (cur + 1) % n;
            return true;
        }
        if (key.code == .char and @as(u3, @bitCast(key.mods)) == 0) {
            const ch = key.code.char;
            if (ch >= '0' and ch <= '9') {
                const target: u16 = @intCast(ch - '0');
                for (self.windows, 0..) |w, idx| {
                    if (w.index == target) {
                        self.active = idx;
                        return true;
                    }
                }
                if (target < n) {
                    self.active = target;
                    return true;
                }
            }
        }
        return false;
    }

    pub fn handleMouse(self: *MuxBar, event: MouseEvent, area: Rect) bool {
        const n = self.windows.len;
        if (n == 0 or area.isEmpty() or !area.contains(event.position())) return false;
        const cur = @min(self.active, n - 1);
        if (event.action == .scroll_up) {
            self.active = if (cur == 0) n - 1 else cur - 1;
            return true;
        }
        if (event.action == .scroll_down) {
            self.active = (cur + 1) % n;
            return true;
        }
        if (!event.isLeft(.press) or event.row != area.y) return false;

        var x = self.windowsStartCol(area);
        var tbuf: [48]u8 = undefined;
        for (self.windows, 0..) |w, i| {
            const tab = formatTab(w, i == cur, &tbuf);
            const tw = text_mod.width(tab);
            if (x >= area.right()) break;
            const end_x = @min(x +| tw, area.right());
            if (event.col >= x and event.col < end_x) {
                self.active = i;
                if (event.clicks == 2) self.picked = i;
                return true;
            }
            x = end_x;
        }
        return false;
    }

    pub fn render(self: MuxBar, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        var r = rows.rowRect(area, 0);
        if (self.prefix_active and self.prefix_label.len > 0) {
            r = rows.leftFmt(r, "[{s}] ", .{self.prefix_label}, self.prefix_warning_style.over(self.style), buf);
        }
        if (self.session.len > 0) {
            r = rows.leftFmt(r, "[{s}] ", .{self.session}, self.session_accent_style.over(self.style), buf);
        }
        if (self.clock.len > 0) {
            r = rows.right(r, self.clock, 4, meta, buf);
        }
        if (self.host.len > 0) {
            r = rows.right(r, self.host, 4, meta, buf);
        }

        if (self.windows.len == 0 or r.isEmpty()) return;
        const cur = @min(self.active, self.windows.len - 1);
        var tbuf: [48]u8 = undefined;
        for (self.windows, 0..) |w, i| {
            if (r.isEmpty()) break;
            const is_cur = i == cur;
            const tab = formatTab(w, is_cur, &tbuf);
            const st = if (is_cur and self.focused)
                self.selected_style.over(self.style)
            else if (w.bell)
                self.bell_danger_style.over(self.style)
            else if (w.activity)
                self.activity_info_style.over(self.style)
            else
                meta;
            r = rows.left(r, tab, st, buf);
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "mux bar renders prefix badge, session, window flags, host and clock" {
    var mb: MuxBar = .{
        .session = "pos",
        .active = 0,
        .prefix_active = true,
        .prefix_label = "^B",
        .host = "tokyo-1",
        .clock = "19:42",
        .windows = &.{
            .{ .index = 0, .name = "zsh", .zoomed = true },
            .{ .index = 1, .name = "nvim", .last = true },
            .{ .index = 2, .name = "logs", .bell = true, .activity = true },
        },
    };
    try expectRender(
        testing.allocator,
        54,
        1,
        mb,
        "[^B] [pos]  0:zsh*Z  1:nvim-  2:logs!#   tokyo-1 19:42",
    );
    try testing.expect(mb.handleKey(.{ .code = .right }));
    try testing.expectEqual(@as(usize, 1), mb.active);
    try testing.expect(mb.handleKey(.{ .code = .{ .char = '2' } }));
    try testing.expectEqual(@as(usize, 2), mb.active);
    try testing.expect(mb.handleMouse(.{ .col = 14, .row = 0, .button = .left, .action = .press, .clicks = 2 }, .init(0, 0, 54, 1)));
    try testing.expectEqual(@as(usize, 0), mb.active);
    try testing.expectEqual(@as(usize, 0), mb.takePicked().?);
    try expectRender(testing.allocator, 0, 0, mb, "");
    try expectRender(testing.allocator, 1, 1, MuxBar{}, "[");
}
