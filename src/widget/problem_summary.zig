//! `ProblemSummary`: folder or file error, warning, and hint counts with
//! severity filter toggles.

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

pub const ProblemEntry = struct {
    path: []const u8,
    errors: u32 = 0,
    warnings: u32 = 0,
    hints: u32 = 0,
};

pub const ProblemSummary = struct {
    entries: []const ProblemEntry = &.{},
    only_errors: bool = false,
    show_hints: bool = true,
    show_header: bool = true,
    selected: usize = 0,
    offset: usize = 0,
    picked: ?usize = null,
    empty_text: []const u8 = "No problems",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    danger_style: Style = Style.default.withFg(.red).withBold(),
    warning_style: Style = Style.default.withFg(.yellow),
    info_style: Style = Style.default.withFg(.cyan),
    success_style: Style = Style.default.withFg(.green),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    /// Underlying `entries` index chosen with Enter or double-click, once.
    pub fn takePicked(self: *ProblemSummary) ?usize {
        return rows.take(&self.picked);
    }

    fn matches(self: ProblemSummary, entry: ProblemEntry) bool {
        return !self.only_errors or entry.errors > 0;
    }

    fn matchCount(self: ProblemSummary) usize {
        var n: usize = 0;
        for (self.entries) |e| {
            if (self.matches(e)) n += 1;
        }
        return n;
    }

    fn nthIndex(self: ProblemSummary, rank: usize) ?usize {
        var seen: usize = 0;
        for (self.entries, 0..) |e, idx| {
            if (!self.matches(e)) continue;
            if (seen == rank) return idx;
            seen += 1;
        }
        return null;
    }

    fn bodyArea(self: ProblemSummary, area: Rect) Rect {
        return rows.below(area, @intFromBool(self.show_header and area.height > 1));
    }

    /// `e` toggles `only_errors`, `i` toggles `show_hints`, and Enter picks a path.
    pub fn handleKey(self: *ProblemSummary, key: Key, area: Rect) bool {
        if (!self.focused) return false;
        if (key.matches('e', .{})) {
            self.only_errors = !self.only_errors;
            self.selected = 0;
            self.offset = 0;
            return true;
        }
        if (key.matches('i', .{})) {
            self.show_hints = !self.show_hints;
            return true;
        }
        const total = self.matchCount();
        if (total == 0) return false;
        if (key.is(.enter)) {
            self.picked = self.nthIndex(@min(self.selected, total - 1));
            return true;
        }
        return rows.handleKey(self, key, total, self.bodyArea(area).height);
    }

    pub fn handleMouse(self: *ProblemSummary, event: MouseEvent, area: Rect) bool {
        const total = self.matchCount();
        const hit = rows.handleMouse(self, event, self.bodyArea(area), total);
        if (hit == .row and event.clicks == 2) self.picked = self.nthIndex(hit.row);
        return hit != .none;
    }

    pub fn render(self: ProblemSummary, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        if (self.show_header and area.height > 1) {
            var errs: u64 = 0;
            var warns: u64 = 0;
            var hints: u64 = 0;
            for (self.entries) |e| {
                errs +|= e.errors;
                warns +|= e.warnings;
                hints +|= e.hints;
            }
            var hdr = rows.rowRect(area, 0);
            if (self.show_hints) {
                hdr = rows.rightFmt(hdr, 10, "✗{d} !{d} i{d}", .{ errs, warns, hints }, meta, buf);
            } else {
                hdr = rows.rightFmt(hdr, 10, "✗{d} !{d}", .{ errs, warns }, meta, buf);
            }
            const title = if (self.only_errors) "problems [errors]" else "problems";
            rows.cut(hdr, title, self.header_style.over(self.style), buf);
        }

        const body = self.bodyArea(area);
        if (body.isEmpty()) return;
        const total = self.matchCount();
        if (total == 0) {
            rows.cut(rows.rowRect(body, 0), self.empty_text, meta, buf);
            return;
        }

        var it = rows.visible(self, total, body);
        while (it.next()) |row| {
            const idx = self.nthIndex(row.index) orelse continue;
            const entry = self.entries[idx];
            const current = row.index == @min(self.selected, total - 1);
            const base = rows.start(self, row.rect, current, buf);
            const row_meta = self.meta_style.over(base);

            var rest = row.rect;
            if (self.show_hints) {
                const h_st = if (entry.hints > 0) self.info_style.over(base) else row_meta;
                rest = rows.rightFmt(rest, 8, "i{d}", .{entry.hints}, h_st, buf);
            }
            const w_st = if (entry.warnings > 0) self.warning_style.over(base) else row_meta;
            rest = rows.rightFmt(rest, 8, "!{d}", .{entry.warnings}, w_st, buf);
            const e_st = if (entry.errors > 0) self.danger_style.over(base) else self.success_style.over(base);
            rest = rows.rightFmt(rest, 8, "✗{d}", .{entry.errors}, e_st, buf);
            rows.cut(rest, entry.path, base, buf);
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "problem summary rolls up counts and filters error-only paths" {
    var ps: ProblemSummary = .{
        .entries = &.{
            .{ .path = "src/order.zig", .errors = 2, .warnings = 1, .hints = 0 },
            .{ .path = "src/menu.zig", .errors = 0, .warnings = 3, .hints = 4 },
        },
    };
    try expectRender(
        testing.allocator,
        40,
        3,
        ps,
        \\problems                        ✗2 !4 i4
        \\src/order.zig                   ✗2 !1 i0
        \\src/menu.zig                    ✗0 !3 i4
        ,
    );
    const area: Rect = .init(0, 0, 40, 3);
    try testing.expect(ps.handleKey(.{ .code = .{ .char = 'e' } }, area));
    try testing.expect(ps.only_errors);
    try testing.expect(ps.handleKey(.{ .code = .enter }, area));
    try testing.expectEqual(@as(usize, 0), ps.takePicked().?);
    try expectRender(testing.allocator, 0, 0, ps, "");
    try expectRender(testing.allocator, 1, 1, ProblemSummary{}, "N");
}
