//! `DiskUsage`: what takes the space in a folder, the application steps into
//! the folders and marks what is to go.

const std = @import("std");
const bars = @import("../bars.zig");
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

pub const DiskEntry = struct {
    name: []const u8,
    bytes: u64 = 0,
    is_folder: bool = false,
    /// Files in the folder.
    files: ?u64 = null,
};

pub const DiskUsage = struct {
    /// The folder that is shown.
    path: []const u8 = "",
    /// The largest first.
    entries: []const DiskEntry = &.{},
    /// What is marked. Space turns them on and off.
    marked: []bool = &.{},
    selected: usize = 0,
    offset: usize = 0,
    request: ?Request = null,
    focused: bool = true,
    style: Style = .{},
    folder_style: Style = Style.default.withFg(.blue),
    bar_style: Style = Style.default.withFg(.cyan),
    marked_style: Style = Style.default.withFg(.red),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub const Request = union(enum) { open: usize, up };

    pub fn takeRequest(self: *DiskUsage) ?Request {
        return rows.take(&self.request);
    }

    fn list(area: Rect) Rect {
        return rows.below(area, @intFromBool(area.height > 1));
    }

    fn isMarked(self: DiskUsage, i: usize) bool {
        return i < self.marked.len and self.marked[i];
    }

    /// What the marked entries take together.
    pub fn markedBytes(self: DiskUsage) u64 {
        var sum: u64 = 0;
        for (self.entries, 0..) |entry, i| sum +|= if (self.isMarked(i)) entry.bytes else 0;
        return sum;
    }

    /// Enter and the right key open a folder, the left key and Backspace go
    /// up, and Space marks.
    pub fn handleKey(self: *DiskUsage, key: Key, area: Rect) bool {
        if (!self.focused) return false;
        if (key.is(.left) or key.is(.backspace)) {
            self.request = .up;
            return true;
        }
        const n = self.entries.len;
        if (n == 0) return false;
        const at = @min(self.selected, n - 1);
        if (key.is(.enter) or key.is(.right)) {
            if (!self.entries[at].is_folder) return false;
            self.request = .{ .open = at };
        } else if (key.matches(' ', .{})) {
            if (at >= self.marked.len) return false;
            self.marked[at] = !self.marked[at];
        } else return rows.handleKey(self, key, n, list(area).height);
        return true;
    }

    /// A click selects, a double click opens a folder, and the wheel scrolls.
    pub fn handleMouse(self: *DiskUsage, event: MouseEvent, area: Rect) bool {
        const hit = rows.handleMouse(self, event, list(area), self.entries.len);
        if (hit == .row and event.clicks == 2 and self.entries[hit.row].is_folder) self.request = .{ .open = hit.row };
        return hit != .none;
    }

    pub fn render(self: DiskUsage, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const inside = list(area);
        var total: u64 = 0;
        var most: u64 = 0;
        for (self.entries) |entry| {
            total +|= entry.bytes;
            most = @max(most, entry.bytes);
        }
        var a: [32]u8 = undefined;
        if (inside.height < area.height) {
            var head = rows.right(rows.rowRect(area, 0), format.size(total, &a), 8, self.style.withBold(), buf);
            const marked = self.markedBytes();
            if (marked > 0) head = rows.rightFmt(head, 12, "{s} marked", .{format.size(marked, &a)}, self.marked_style.over(self.style), buf);
            rows.cut(head, self.path, self.style.withBold(), buf);
        }
        if (self.entries.len == 0) return rows.cut(inside, "Empty", self.meta_style.over(self.style), buf);
        const lane = @min(area.width / 4, 16);
        var it = rows.visible(self, self.entries.len, inside);
        while (it.next()) |row| {
            const entry = self.entries[row.index];
            const base = rows.start(self, row.rect, row.index == @min(self.selected, self.entries.len - 1), buf);
            const marked = self.isMarked(row.index);
            var rest = rows.left(row.rect, if (marked) "✗ " else "  ", self.marked_style.over(base), buf);
            rest = rows.number(rest, format.size(entry.bytes, &a), 8, base, buf);
            if (lane > 0 and rest.width > lane) {
                const cells = @as(u32, lane) * 8;
                bars.draw(buf, rows.first(rest, lane), .right, 0, bars.scale(entry.bytes, most, cells), self.bar_style.over(base));
                rest = rows.skip(rest, lane + 1);
            }
            if (entry.files) |files| rest = rows.rightFmt(rest, 16, "{s} files", .{format.compact(@floatFromInt(files), &a)}, self.meta_style.over(base), buf);
            const st = if (marked) self.marked_style.over(base) else if (entry.is_folder) self.folder_style.over(base) else base;
            rest = rows.left(rest, entry.name, st, buf);
            if (entry.is_folder) _ = rows.left(rest, "/", st, buf);
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "sizes, marks and folders" {
    var marked = [_]bool{ false, false };
    var usage: DiskUsage = .{ .path = "~/menu", .marked = &marked, .entries = &.{
        .{ .name = "photos", .bytes = 4096, .is_folder = true },
        .{ .name = "wine.pdf", .bytes = 1024 },
    } };
    const area: Rect = .init(0, 0, 32, 3);
    _ = usage.handleKey(.{ .code = .down }, area);
    try testing.expect(usage.handleKey(.{ .code = .{ .char = ' ' } }, area));
    try testing.expect(!usage.handleKey(.{ .code = .enter }, area));
    try expectRender(testing.allocator, 32, 3, usage,
        \\~/menu                   5.0 KiB
        \\   4.0 KiB ████████ photos/
        \\✗  1.0 KiB ██       wine.pdf
    );
    _ = usage.handleKey(.{ .code = .left }, area);
    try testing.expectEqual(DiskUsage.Request.up, usage.takeRequest().?);
}
