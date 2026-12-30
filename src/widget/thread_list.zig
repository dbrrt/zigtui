//! `ThreadList`: threads of a debugged process with their state, top stack
//! frame, stop reason, and Enter to switch the active thread.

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

pub const ThreadInfo = struct {
    id: u32,
    name: []const u8 = "",
    state: enum { paused, running, waiting, crashed } = .paused,
    frame: []const u8 = "",
    reason: []const u8 = "",
    is_current: bool = false,
};

pub const ThreadList = struct {
    threads: []const ThreadInfo = &.{},
    selected: usize = 0,
    offset: usize = 0,
    request: ?Request = null,
    focused: bool = true,
    style: Style = .{},
    current_style: Style = Style.default.withFg(.yellow).withBold(),
    running_style: Style = Style.default.withFg(.green),
    paused_style: Style = Style.default.withFg(.cyan),
    danger_style: Style = Style.default.withFg(.red),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub const Request = union(enum) { select: usize, toggle_pause: usize };

    /// What the user asked to do, once.
    pub fn takeRequest(self: *ThreadList) ?Request {
        return rows.take(&self.request);
    }

    /// Enter switches the active thread, and Space pauses or resumes it.
    pub fn handleKey(self: *ThreadList, key: Key, area: Rect) bool {
        const n = self.threads.len;
        if (!self.focused or n == 0) return false;
        const at = @min(self.selected, n - 1);
        if (key.is(.enter)) {
            self.request = .{ .select = at };
        } else if (key.matches(' ', .{})) {
            self.request = .{ .toggle_pause = at };
        } else return rows.handleKey(self, key, n, area.height);
        return true;
    }

    /// A click moves the cursor, a double click switches the active thread,
    /// and the wheel scrolls.
    pub fn handleMouse(self: *ThreadList, event: MouseEvent, area: Rect) bool {
        const hit = rows.handleMouse(self, event, area, self.threads.len);
        if (hit == .row and event.clicks == 2) self.request = .{ .select = hit.row };
        return hit != .none;
    }

    pub fn render(self: ThreadList, area: Rect, buf: *Buffer) void {
        if (area.isEmpty() or self.threads.len == 0) return;
        buf.fill(area, " ", self.style);
        const names = rows.widest(self.threads, "name", area.width / 4);
        var id_w: u16 = 2;
        for (self.threads) |t| {
            var tmp: [20]u8 = undefined;
            const s = std.fmt.bufPrint(&tmp, "#{d}", .{t.id}) catch continue;
            id_w = @max(id_w, @as(u16, @intCast(s.len)));
        }
        id_w = @min(id_w, 8);

        var it = rows.visible(self, self.threads.len, area);
        while (it.next()) |row| {
            const t = self.threads[row.index];
            const base = rows.start(self, row.rect, row.index == @min(self.selected, self.threads.len - 1), buf);
            const meta = self.meta_style.over(base);
            var rest = rows.left(
                row.rect,
                if (t.is_current) "▸ " else "  ",
                if (t.is_current) self.current_style.over(base) else meta,
                buf,
            );
            const glyph, const glyph_st = switch (t.state) {
                .paused => .{ "‖ ", self.paused_style.over(base) },
                .running => .{ "● ", self.running_style.over(base) },
                .waiting => .{ "○ ", meta },
                .crashed => .{ "✗ ", self.danger_style.over(base) },
            };
            rest = rows.left(rest, glyph, glyph_st, buf);
            var id_buf: [20]u8 = undefined;
            const id_str = std.fmt.bufPrint(&id_buf, "#{d}", .{t.id}) catch "";
            rest = rows.column(rest, id_str, id_w, meta, buf);
            if (names > 0) rest = rows.column(rest, t.name, names, if (t.is_current) self.current_style.over(base) else base, buf);
            if (t.reason.len > 0) {
                const reason_st = if (t.state == .crashed) self.danger_style.over(base) else meta;
                rest = rows.right(rest, t.reason, 8, reason_st, buf);
            }
            rows.cut(rest, t.frame, meta, buf);
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "debugger threads, active mark and pause toggle" {
    var list: ThreadList = .{ .threads = &.{
        .{ .id = 1, .name = "main", .state = .paused, .frame = "pay.closeTable", .reason = "breakpoint", .is_current = true },
        .{ .id = 4, .name = "printer", .state = .running, .frame = "io.poll" },
        .{ .id = 7, .name = "orders", .state = .crashed, .frame = "parseTicket", .reason = "SIGSEGV" },
    } };
    try expectRender(testing.allocator, 48, 3, list,
        \\▸ ‖ #1 main    pay.closeTable         breakpoint
        \\  ● #4 printer io.poll
        \\  ✗ #7 orders  parseTicket               SIGSEGV
    );
    const area: Rect = .init(0, 0, 48, 3);
    try testing.expect(list.handleKey(.{ .code = .down }, area));
    try testing.expect(list.handleKey(.{ .code = .{ .char = ' ' } }, area));
    try testing.expectEqual(ThreadList.Request{ .toggle_pause = 1 }, list.takeRequest().?);
    try testing.expect(list.handleKey(.{ .code = .enter }, area));
    try testing.expectEqual(ThreadList.Request{ .select = 1 }, list.takeRequest().?);
    try expectRender(testing.allocator, 0, 0, list, "");
    try expectRender(testing.allocator, 1, 1, list, "▸");
}
