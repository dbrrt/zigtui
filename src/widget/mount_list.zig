//! `MountList`: mounted file systems with how full each is and whether it is
//! read-only.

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

pub const MountPoint = struct {
    mount: []const u8,
    device: []const u8 = "",
    fs_type: []const u8 = "",
    used_bytes: u64 = 0,
    total_bytes: u64 = 0,
    read_only: bool = false,
};

pub const MountList = struct {
    mounts: []const MountPoint = &.{},
    selected: usize = 0,
    offset: usize = 0,
    request: ?Request = null,
    /// Fullness from which a mount is marked with `!`.
    warn_percent: u8 = 85,
    bar_width: u16 = 8,
    focused: bool = true,
    style: Style = .{},
    bar_style: Style = Style.default.withFg(.green),
    warning_style: Style = Style.default.withFg(.yellow),
    danger_style: Style = Style.default.withFg(.red),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub const Request = union(enum) { open: usize, unmount: usize };

    /// What the user asked to do, once.
    pub fn takeRequest(self: *MountList) ?Request {
        return rows.take(&self.request);
    }

    /// Enter opens a mount point, and `u` asks to unmount it.
    pub fn handleKey(self: *MountList, key: Key, area: Rect) bool {
        const n = self.mounts.len;
        if (!self.focused or n == 0) return false;
        const at = @min(self.selected, n - 1);
        if (key.is(.enter)) {
            self.request = .{ .open = at };
        } else if (key.matches('u', .{})) {
            self.request = .{ .unmount = at };
        } else return rows.handleKey(self, key, n, area.height);
        return true;
    }

    /// A click selects, a double click opens, and the wheel scrolls.
    pub fn handleMouse(self: *MountList, event: MouseEvent, area: Rect) bool {
        const hit = rows.handleMouse(self, event, area, self.mounts.len);
        if (hit == .row and event.clicks == 2) self.request = .{ .open = hit.row };
        return hit != .none;
    }

    pub fn render(self: MountList, area: Rect, buf: *Buffer) void {
        if (area.isEmpty() or self.mounts.len == 0) return;
        buf.fill(area, " ", self.style);
        const places = rows.widest(self.mounts, "mount", area.width / 3);
        const types = rows.widest(self.mounts, "fs_type", 6);
        const bw = @min(self.bar_width, area.width / 4);
        var it = rows.visible(self, self.mounts.len, area);
        while (it.next()) |row| {
            const m = self.mounts[row.index];
            const base = rows.start(self, row.rect, row.index == @min(self.selected, self.mounts.len - 1), buf);
            const meta = self.meta_style.over(base);
            const share = if (m.total_bytes > 0) @min(@as(f64, @floatFromInt(m.used_bytes)) / @as(f64, @floatFromInt(m.total_bytes)), 1) else 0;
            const pct: u8 = @intFromFloat(@round(share * 100));
            const warn = pct >= @min(self.warn_percent, 100);
            const bar_st = (if (pct >= 95) self.danger_style else if (warn) self.warning_style else self.bar_style).over(base);

            var rest = rows.column(row.rect, m.mount, places, base, buf);
            if (types > 0) rest = rows.column(rest, m.fs_type, types, meta, buf);
            if (bw > 0 and rest.width > bw + 6) {
                rows.bar(rows.first(rest, bw), share, bar_st, meta, buf);
                rest = rows.skip(rest, bw + 1);
            }
            var pct_buf: [16]u8 = undefined;
            const pct_txt = std.fmt.bufPrint(&pct_buf, "{s}{d:>3}%", .{ if (warn) "!" else " ", pct }) catch "";
            rest = rows.column(rest, pct_txt, 5, if (warn) bar_st else base, buf);
            if (m.read_only) rest = rows.right(rest, "ro", 6, self.warning_style.over(base), buf);
            var u_buf: [32]u8 = undefined;
            var t_buf: [32]u8 = undefined;
            var sz_buf: [68]u8 = undefined;
            const sizes = std.fmt.bufPrint(&sz_buf, "{s}/{s}", .{ format.size(m.used_bytes, &u_buf), format.size(m.total_bytes, &t_buf) }) catch "";
            rest = rows.right(rest, sizes, 4, meta, buf);
            rows.cut(rest, m.device, meta, buf);
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "fullness warning and read-only mark" {
    var list: MountList = .{
        .bar_width = 6,
        .mounts = &.{
            .{ .mount = "/", .fs_type = "apfs", .device = "disk3s1", .used_bytes = 50 * 1024 * 1024 * 1024, .total_bytes = 100 * 1024 * 1024 * 1024 },
            .{ .mount = "/backups", .fs_type = "nfs", .device = "nas:/kitchen", .used_bytes = 90 * 1024 * 1024 * 1024, .total_bytes = 100 * 1024 * 1024 * 1024, .read_only = true },
        },
    };
    try expectRender(testing.allocator, 52, 2, list,
        \\/        apfs ━━━───   50% disk3s1    50 GiB/100 GiB
        \\/backups nfs  ━━━━━─ ! 90% nas:/k… 90 GiB/100 GiB ro
    );
    const area: Rect = .init(0, 0, 52, 2);
    try testing.expect(list.handleKey(.{ .code = .{ .char = 'u' } }, area));
    try testing.expectEqual(MountList.Request{ .unmount = 0 }, list.takeRequest().?);
    try expectRender(testing.allocator, 0, 0, list, "");
    try expectRender(testing.allocator, 1, 1, list, "");
}
