//! `ConflictQueue`: unmerged paths list showing conflict kind (`both modified`,
//! `deleted by us`, `both added`), hunk progress, and resolution state.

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

pub const ConflictKind = enum {
    both_modified,
    deleted_by_us,
    deleted_by_them,
    both_added,
};

pub const ConflictFileEntry = struct {
    path: []const u8,
    kind: ConflictKind = .both_modified,
    resolved_hunks: u16 = 0,
    total_hunks: u16 = 1,
    resolved: bool = false,
};

pub const ConflictQueue = struct {
    title: []const u8 = "Merge Conflicts",
    files: []const ConflictFileEntry = &.{},
    selected: usize = 0,
    open_requested: ?usize = null,
    show_kind: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No unmerged paths",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    resolved_success_style: Style = Style.default.withFg(.green).withBold(),
    pending_danger_style: Style = Style.default.withFg(.red).withBold(),
    kind_warning_style: Style = Style.default.withFg(.yellow),
    prog_info_style: Style = Style.default.withFg(.cyan),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn unresolvedCount(self: ConflictQueue) usize {
        var count: usize = 0;
        for (self.files) |f| {
            if (!f.resolved) count += 1;
        }
        return count;
    }

    pub fn takeOpen(self: *ConflictQueue) ?usize {
        const o = self.open_requested;
        self.open_requested = null;
        return o;
    }

    pub fn kindLabel(k: ConflictKind) []const u8 {
        return switch (k) {
            .both_modified => "UU both-mod",
            .deleted_by_us => "DU del-us  ",
            .deleted_by_them => "UD del-them",
            .both_added => "AA both-add",
        };
    }

    pub fn handleKey(self: *ConflictQueue, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('t', .{})) {
            self.show_kind = !self.show_kind;
            return true;
        }
        const n = self.files.len;
        if (n == 0) return false;
        const cur: usize = @min(self.selected, n - 1);
        if (key.is(.up) or key.matches('k', .{})) {
            self.selected = cur -| 1;
            return true;
        }
        if (key.is(.down) or key.matches('j', .{})) {
            self.selected = @min(cur + 1, n - 1);
            return true;
        }
        if (key.is(.enter) or key.matches('o', .{})) {
            self.open_requested = cur;
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *ConflictQueue, event: MouseEvent, area: Rect) bool {
        const n = self.files.len;
        if (n == 0 or area.isEmpty() or !area.contains(event.position())) return false;
        const cur: usize = @min(self.selected, n - 1);
        if (event.action == .scroll_up) {
            self.selected = cur -| 1;
            return true;
        }
        if (event.action == .scroll_down) {
            self.selected = @min(cur + 1, n - 1);
            return true;
        }
        if (event.isLeft(.press)) {
            const has_hdr = self.show_header and area.height > 1;
            const body = rows.below(area, @intFromBool(has_hdr));
            if (body.isEmpty() or !body.contains(event.position())) return false;
            const vis: usize = body.height;
            const top: usize = if (cur >= vis) cur - vis + 1 else 0;
            const next = @min(top + (event.row - body.y), n - 1);
            if (next == cur) self.open_requested = cur;
            self.selected = next;
            return true;
        }
        return false;
    }

    pub fn render(self: ConflictQueue, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.files.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, n - 1);
        const res_st = self.resolved_success_style.over(self.style);
        const pnd_st = self.pending_danger_style.over(self.style);
        const knd_st = self.kind_warning_style.over(self.style);
        const prg_st = self.prog_info_style.over(self.style);

        const unres = self.unresolvedCount();
        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "{d}/{d} remaining",
                .{ unres, n },
                if (unres > 0) pnd_st else res_st,
                buf,
            );
            rows.cut(hdr, self.title, self.header_style.over(self.style), buf);
        }

        const body = rows.below(area, @intFromBool(has_hdr));
        if (body.isEmpty()) return;

        const vis: usize = body.height;
        const top: usize = if (sel >= vis) sel - vis + 1 else 0;

        var r: u16 = 0;
        while (r < body.height and top + r < n) : (r += 1) {
            const idx = top + r;
            const f = self.files[idx];
            const is_sel = (idx == sel) and self.focused;
            const y = body.y + r;

            _ = buf.setCell(
                body.x,
                y,
                if (is_sel) "◆" else " ",
                if (is_sel) self.selected_style.over(self.style) else self.style,
            );
            if (body.width <= 2) continue;

            var rem: Rect = .init(body.x + 2, y, body.width - 2, 1);
            rem = rows.rightFmt(
                rem,
                4,
                " {d}/{d} hunks",
                .{ f.resolved_hunks, @max(f.total_hunks, 1) },
                if (f.resolved) res_st else prg_st,
                buf,
            );

            rem = rows.left(
                rem,
                if (f.resolved) "[✓] " else "[!] ",
                if (f.resolved) res_st else pnd_st,
                buf,
            );

            if (self.show_kind) {
                var kbuf: [16]u8 = undefined;
                const ktxt = std.fmt.bufPrint(&kbuf, "{s} ", .{kindLabel(f.kind)}) catch "";
                rem = rows.left(rem, ktxt, knd_st, buf);
            }

            rows.cut(
                rem,
                f.path,
                if (is_sel) self.selected_style.over(self.style) else self.label_style.over(self.style),
                buf,
            );
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "conflict queue tracks unmerged hunk progress and opens conflict editor" {
    var cq: ConflictQueue = .{
        .files = &.{
            .{ .path = "src/hollandaise.zig", .kind = .both_modified, .resolved_hunks = 1, .total_hunks = 3 },
            .{ .path = "src/old_gravy.zig", .kind = .deleted_by_us, .resolved_hunks = 1, .total_hunks = 1, .resolved = true },
        },
    };
    try testing.expectEqual(@as(usize, 1), cq.unresolvedCount());
    try testing.expect(cq.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), cq.selected);
    try testing.expect(cq.handleKey(.{ .code = .enter }));
    try testing.expectEqual(@as(?usize, 1), cq.takeOpen());
    try testing.expect(cq.handleKey(.{ .code = .{ .char = 't' } }));
    try testing.expect(!cq.show_kind);
    try testing.expect(cq.handleMouse(.{ .col = 6, .row = 1, .button = .left, .action = .press }, .init(0, 0, 56, 5)));
    try testing.expectEqual(@as(usize, 0), cq.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 5));
    defer buf.deinit();
    cq.render(.init(0, 0, 56, 5), &buf);
    try expectRender(testing.allocator, 0, 0, cq, "");
    try expectRender(testing.allocator, 1, 1, ConflictQueue{}, "N");
}
