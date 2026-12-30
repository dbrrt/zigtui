//! `RenamePreview`: occurrences of a symbol about to be renamed, with Space to
//! skip individual sites and Enter to apply the rest.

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

pub const RenameEdit = struct {
    file: []const u8,
    line: u32 = 1,
    snippet: []const u8 = "",
};

pub const RenamePreview = struct {
    from: []const u8 = "",
    to: []const u8 = "",
    edits: []const RenameEdit = &.{},
    /// Sites to change; all of them when empty.
    checked: []bool = &.{},
    selected: usize = 0,
    offset: usize = 0,
    decision: ?Decision = null,
    focused: bool = true,
    style: Style = .{},
    old_style: Style = Style.default.withFg(.red),
    new_style: Style = Style.default.withFg(.green).withBold(),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub const Decision = enum { apply, cancel };

    /// Whether the user applied or cancelled the rename, once.
    pub fn takeDecision(self: *RenamePreview) ?Decision {
        return rows.take(&self.decision);
    }

    fn isChecked(self: RenamePreview, i: usize) bool {
        if (self.checked.len == 0) return true;
        return i < self.checked.len and self.checked[i];
    }

    /// How many occurrences will be changed.
    pub fn activeCount(self: RenamePreview) usize {
        var n: usize = 0;
        for (0..self.edits.len) |i| n += @intFromBool(self.isChecked(i));
        return n;
    }

    fn listRect(area: Rect) Rect {
        if (area.height <= 1) return area;
        return .init(area.x, area.y + 1, area.width, area.height - 1);
    }

    /// Space toggles an occurrence, `a` toggles all of them, Enter applies,
    /// and Escape cancels.
    pub fn handleKey(self: *RenamePreview, key: Key, area: Rect) bool {
        if (!self.focused) return false;
        if (key.is(.escape)) {
            self.decision = .cancel;
            return true;
        }
        const n = self.edits.len;
        if (n == 0) return false;
        const at = @min(self.selected, n - 1);
        if (key.is(.enter)) {
            self.decision = .apply;
        } else if (key.matches(' ', .{})) {
            if (at >= self.checked.len) return false;
            self.checked[at] = !self.checked[at];
        } else if (key.matches('a', .{})) {
            const m = @min(n, self.checked.len);
            if (m == 0) return false;
            const turn_on = self.activeCount() < m;
            for (self.checked[0..m]) |*c| c.* = turn_on;
        } else return rows.handleKey(self, key, n, listRect(area).height);
        return true;
    }

    /// Clicking the check mark toggles a site, a double click applies, and the
    /// wheel scrolls.
    pub fn handleMouse(self: *RenamePreview, event: MouseEvent, area: Rect) bool {
        const list = listRect(area);
        const hit = rows.handleMouse(self, event, list, self.edits.len);
        if (hit == .row) {
            if (event.col < list.x +| 3 and hit.row < self.checked.len) {
                self.checked[hit.row] = !self.checked[hit.row];
            } else if (event.clicks == 2) {
                self.decision = .apply;
            }
        }
        return hit != .none;
    }

    fn drawReplaced(area: Rect, snippet: []const u8, from: []const u8, to: []const u8, on: bool, base: Style, old_st: Style, new_st: Style, buf: *Buffer) void {
        if (area.isEmpty()) return;
        if (from.len > 0) {
            if (std.mem.indexOf(u8, snippet, from)) |at| {
                var rest = rows.left(area, snippet[0..at], base, buf);
                rest = rows.left(rest, if (on) to else from, if (on) new_st else old_st, buf);
                rows.cut(rest, snippet[at + from.len ..], base, buf);
                return;
            }
        }
        rows.cut(area, snippet, base, buf);
    }

    pub fn render(self: RenamePreview, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);
        if (area.height > 1) {
            const head = rows.rowRect(area, 0);
            var rest = rows.left(head, "rename ", meta, buf);
            rest = rows.left(rest, self.from, self.old_style.over(self.style), buf);
            rest = rows.left(rest, " → ", meta, buf);
            rest = rows.left(rest, self.to, self.new_style.over(self.style), buf);
            _ = rows.rightFmt(rest, 4, "{d}/{d}", .{ self.activeCount(), self.edits.len }, meta, buf);
        }
        if (self.edits.len == 0) return;

        const list = listRect(area);
        var places: u16 = 0;
        for (self.edits) |e| {
            var loc_buf: [128]u8 = undefined;
            const loc = std.fmt.bufPrint(&loc_buf, "{s}:{d}", .{ e.file, e.line }) catch e.file;
            places = @max(places, @import("../text.zig").width(loc));
        }
        places = @min(places, list.width / 3);

        var it = rows.visible(self, self.edits.len, list);
        while (it.next()) |row| {
            const e = self.edits[row.index];
            const on = self.isChecked(row.index);
            const base = rows.start(self, row.rect, row.index == @min(self.selected, self.edits.len - 1), buf);
            const row_meta = self.meta_style.over(base);
            var rest = row.rect;
            if (self.checked.len > 0) {
                rest = rows.left(rest, if (on) "[✓] " else "[ ] ", if (on) self.new_style.over(base) else row_meta, buf);
            }
            var loc_buf: [128]u8 = undefined;
            const loc = std.fmt.bufPrint(&loc_buf, "{s}:{d}", .{ e.file, e.line }) catch e.file;
            rest = rows.column(rest, loc, places, row_meta, buf);
            drawReplaced(rest, e.snippet, self.from, self.to, on, if (on) base else row_meta, self.old_style.over(base), self.new_style.over(base), buf);
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "rename preview replaces checked sites" {
    var checked = [_]bool{ true, false };
    var preview: RenamePreview = .{
        .from = "dish",
        .to = "course",
        .checked = &checked,
        .edits = &.{
            .{ .file = "menu.zig", .line = 12, .snippet = "const dish = .soup;" },
            .{ .file = "bill.zig", .line = 44, .snippet = "total += dish.price;" },
        },
    };
    try expectRender(testing.allocator, 42, 3, preview,
        \\rename dish → course                   1/2
        \\[✓] menu.zig:12 const course = .soup;
        \\[ ] bill.zig:44 total += dish.price;
    );
    const area: Rect = .init(0, 0, 42, 3);
    try testing.expect(preview.handleKey(.{ .code = .{ .char = 'a' } }, area));
    try testing.expectEqual(@as(usize, 2), preview.activeCount());
    try testing.expect(preview.handleKey(.{ .code = .enter }, area));
    try testing.expectEqual(RenamePreview.Decision.apply, preview.takeDecision().?);
    try expectRender(testing.allocator, 0, 0, preview, "");
    try expectRender(testing.allocator, 1, 1, preview, "[");
}
