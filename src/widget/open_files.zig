//! `OpenFiles`: open file descriptors of a process with descriptor number,
//! access mode, type (`reg`, `sock`, `pipe`, `dir`, `dev`), target, and offset.

const std = @import("std");
const buffer_mod = @import("../buffer.zig");
const event_mod = @import("../event.zig");
const format = @import("../format.zig");
const geometry = @import("../geometry.zig");
const rows = @import("../rows.zig");
const style_mod = @import("../style.zig");

const Buffer = buffer_mod.Buffer;
const Key = event_mod.Key;
const MouseEvent = event_mod.MouseEvent;
const Rect = geometry.Rect;
const Style = style_mod.Style;

pub const OpenFile = struct {
    fd: u32,
    kind: enum { reg, sock, pipe, dir, dev } = .reg,
    mode: enum { r, w, rw } = .r,
    target: []const u8,
    offset_bytes: u64 = 0,
};

pub const OpenFiles = struct {
    files: []const OpenFile = &.{},
    selected: usize = 0,
    offset: usize = 0,
    request: ?Request = null,
    empty_text: []const u8 = "No open descriptors",
    focused: bool = true,
    style: Style = .{},
    fd_style: Style = Style.default.withFg(.yellow),
    sock_style: Style = Style.default.withFg(.cyan),
    write_style: Style = Style.default.withFg(.green),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub const Request = union(enum) { inspect: usize, close: usize };

    /// What the user asked to do, once.
    pub fn takeRequest(self: *OpenFiles) ?Request {
        return rows.take(&self.request);
    }

    /// Enter inspects a descriptor, and `x` asks to close it.
    pub fn handleKey(self: *OpenFiles, key: Key, area: Rect) bool {
        const n = self.files.len;
        if (!self.focused or n == 0) return false;
        const at = @min(self.selected, n - 1);
        if (key.is(.enter)) {
            self.request = .{ .inspect = at };
        } else if (key.matches('x', .{})) {
            self.request = .{ .close = at };
        } else return rows.handleKey(self, key, n, area.height);
        return true;
    }

    /// A click selects, a double click inspects, and the wheel scrolls.
    pub fn handleMouse(self: *OpenFiles, event: MouseEvent, area: Rect) bool {
        const hit = rows.handleMouse(self, event, area, self.files.len);
        if (hit == .row and event.clicks == 2) self.request = .{ .inspect = hit.row };
        return hit != .none;
    }

    pub fn render(self: OpenFiles, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        if (self.files.len == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, self.meta_style.over(self.style), buf);
            return;
        }
        var fd_w: u16 = 2;
        for (self.files) |f| {
            var tmp: [16]u8 = undefined;
            const s = std.fmt.bufPrint(&tmp, "{d}", .{f.fd}) catch "";
            fd_w = @max(fd_w, @min(@as(u16, @intCast(s.len)), 6));
        }

        var it = rows.visible(self, self.files.len, area);
        while (it.next()) |row| {
            const f = self.files[row.index];
            const base = rows.start(self, row.rect, row.index == @min(self.selected, self.files.len - 1), buf);
            const meta = self.meta_style.over(base);

            var fd_buf: [16]u8 = undefined;
            const fd_str = std.fmt.bufPrint(&fd_buf, "{d}", .{f.fd}) catch "";
            const mode_str, const mode_st = switch (f.mode) {
                .r => .{ "r", meta },
                .w => .{ "w", self.write_style.over(base) },
                .rw => .{ "rw", self.write_style.over(base) },
            };
            const kind_str, const kind_st = switch (f.kind) {
                .reg => .{ "reg", meta },
                .sock => .{ "sock", self.sock_style.over(base) },
                .pipe => .{ "pipe", self.sock_style.over(base) },
                .dir => .{ "dir", meta },
                .dev => .{ "dev", meta },
            };

            var rest = rows.number(row.rect, fd_str, fd_w, self.fd_style.over(base), buf);
            rest = rows.column(rest, mode_str, 2, mode_st, buf);
            rest = rows.column(rest, kind_str, 4, kind_st, buf);
            if (f.offset_bytes > 0) {
                var off_buf: [32]u8 = undefined;
                rest = rows.right(rest, format.size(f.offset_bytes, &off_buf), 8, meta, buf);
            }
            rows.cut(rest, f.target, base, buf);
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "open file descriptors, socket targets and close requests" {
    var fds: OpenFiles = .{ .files = &.{
        .{ .fd = 3, .kind = .sock, .mode = .rw, .target = "127.0.0.1:5432 → pg" },
        .{ .fd = 12, .kind = .reg, .mode = .w, .target = "/var/log/orders.log", .offset_bytes = 4 * 1024 * 1024 },
    } };
    try expectRender(testing.allocator, 46, 2, fds,
        \\ 3 rw sock 127.0.0.1:5432 → pg
        \\12 w  reg  /var/log/orders.log         4.0 MiB
    );
    const area: Rect = .init(0, 0, 46, 2);
    try testing.expect(fds.handleKey(.{ .code = .{ .char = 'x' } }, area));
    try testing.expectEqual(OpenFiles.Request{ .close = 0 }, fds.takeRequest().?);
    try expectRender(testing.allocator, 0, 0, fds, "");
    try expectRender(testing.allocator, 1, 1, OpenFiles{}, "N");
}
