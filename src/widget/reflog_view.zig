//! `ReflogView`: Git `HEAD@{n}` reflog movements with commit hash, action
//! kind, age, and keys to inspect or restore an earlier tip.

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

pub const ReflogEntry = struct {
    index: u32 = 0,
    hash: []const u8,
    action: enum { commit, checkout, rebase, reset, merge } = .commit,
    message: []const u8,
    age_ms: u64 = 0,
};

pub const ReflogView = struct {
    entries: []const ReflogEntry = &.{},
    selected: usize = 0,
    offset: usize = 0,
    request: ?Request = null,
    empty_text: []const u8 = "Reflog is empty",
    focused: bool = true,
    style: Style = .{},
    hash_style: Style = Style.default.withFg(.yellow),
    commit_style: Style = Style.default.withFg(.green),
    checkout_style: Style = Style.default.withFg(.cyan),
    rebase_style: Style = Style.default.withFg(.magenta),
    danger_style: Style = Style.default.withFg(.red),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub const Request = union(enum) { inspect: usize, restore: usize };

    /// What the user asked to do, once.
    pub fn takeRequest(self: *ReflogView) ?Request {
        return rows.take(&self.request);
    }

    /// Enter inspects a reflog entry, and `r` asks to restore `HEAD` to it.
    pub fn handleKey(self: *ReflogView, key: Key, area: Rect) bool {
        const n = self.entries.len;
        if (!self.focused or n == 0) return false;
        const at = @min(self.selected, n - 1);
        if (key.is(.enter)) {
            self.request = .{ .inspect = at };
        } else if (key.matches('r', .{})) {
            self.request = .{ .restore = at };
        } else return rows.handleKey(self, key, n, area.height);
        return true;
    }

    /// A click selects, a double click inspects, and the wheel scrolls.
    pub fn handleMouse(self: *ReflogView, event: MouseEvent, area: Rect) bool {
        const hit = rows.handleMouse(self, event, area, self.entries.len);
        if (hit == .row and event.clicks == 2) self.request = .{ .inspect = hit.row };
        return hit != .none;
    }

    pub fn render(self: ReflogView, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        if (self.entries.len == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, self.meta_style.over(self.style), buf);
            return;
        }
        var ref_w: u16 = 4;
        for (self.entries) |entry| {
            var tmp: [24]u8 = undefined;
            const s = std.fmt.bufPrint(&tmp, "@{{{d}}}", .{entry.index}) catch "";
            ref_w = @max(ref_w, @as(u16, @intCast(s.len)));
        }

        var it = rows.visible(self, self.entries.len, area);
        while (it.next()) |row| {
            const entry = self.entries[row.index];
            const base = rows.start(self, row.rect, row.index == @min(self.selected, self.entries.len - 1), buf);
            const meta = self.meta_style.over(base);

            var ref_buf: [24]u8 = undefined;
            const ref_str = std.fmt.bufPrint(&ref_buf, "@{{{d}}}", .{entry.index}) catch "";
            var rest = rows.column(row.rect, ref_str, ref_w, meta, buf);
            const short = entry.hash[0..@min(entry.hash.len, 7)];
            rest = rows.column(rest, short, 7, self.hash_style.over(base), buf);

            const act_str, const act_st = switch (entry.action) {
                .commit => .{ "commit", self.commit_style.over(base) },
                .checkout => .{ "checkout", self.checkout_style.over(base) },
                .rebase => .{ "rebase", self.rebase_style.over(base) },
                .reset => .{ "reset", self.danger_style.over(base) },
                .merge => .{ "merge", self.rebase_style.over(base) },
            };
            rest = rows.column(rest, act_str, 8, act_st, buf);
            if (entry.age_ms > 0) {
                var age_buf: [32]u8 = undefined;
                rest = rows.right(rest, format.duration(entry.age_ms, &age_buf), 8, meta, buf);
            }
            rows.cut(rest, entry.message, base, buf);
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "reflog entries, actions and restore requests" {
    var view: ReflogView = .{ .entries = &.{
        .{ .index = 0, .hash = "9c4e1a2", .action = .commit, .message = "plate ramen bowls", .age_ms = 120_000 },
        .{ .index = 1, .hash = "4b7d0f8", .action = .reset, .message = "moving to HEAD~1", .age_ms = 3_600_000 },
    } };
    try expectRender(testing.allocator, 50, 2, view,
        \\@{0} 9c4e1a2 commit   plate ramen bowls     2m 00s
        \\@{1} 4b7d0f8 reset    moving to HEAD~1      1h 00m
    );
    const area: Rect = .init(0, 0, 50, 2);
    try testing.expect(view.handleKey(.{ .code = .{ .char = 'r' } }, area));
    try testing.expectEqual(ReflogView.Request{ .restore = 0 }, view.takeRequest().?);
    try expectRender(testing.allocator, 0, 0, view, "");
    try expectRender(testing.allocator, 1, 1, ReflogView{}, "R");
}
