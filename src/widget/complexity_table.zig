//! `ComplexityTable`: functions ranked by cyclomatic and cognitive complexity,
//! maximum nesting depth, line count, and maintainability risk badge.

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

pub const ComplexityRisk = enum {
    low,
    moderate,
    high,
    critical,
};

pub const FunctionComplexity = struct {
    name: []const u8,
    cyclomatic: u16 = 1,
    cognitive: u16 = 0,
    max_depth: u8 = 1,
    lines: u16 = 1,
    risk: ComplexityRisk = .low,
};

pub const ComplexityTable = struct {
    title: []const u8 = "Complexity Hotspots",
    functions: []const FunctionComplexity = &.{},
    selected: usize = 0,
    inspect_requested: ?usize = null,
    show_depth: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No functions analyzed",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    low_success_style: Style = Style.default.withFg(.green),
    mod_info_style: Style = Style.default.withFg(.cyan),
    high_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    crit_danger_style: Style = Style.default.withFg(.red).withBold(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn hotspotCount(self: ComplexityTable) usize {
        var count: usize = 0;
        for (self.functions) |fn_item| {
            if (fn_item.risk == .high or fn_item.risk == .critical) count += 1;
        }
        return count;
    }

    pub fn takeInspect(self: *ComplexityTable) ?usize {
        const i = self.inspect_requested;
        self.inspect_requested = null;
        return i;
    }

    pub fn riskBadge(r: ComplexityRisk) []const u8 {
        return switch (r) {
            .low => "LOW ",
            .moderate => "MOD ",
            .high => "HIGH",
            .critical => "CRIT",
        };
    }

    pub fn handleKey(self: *ComplexityTable, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('d', .{})) {
            self.show_depth = !self.show_depth;
            return true;
        }
        const n = self.functions.len;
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
        if (key.is(.enter)) {
            self.inspect_requested = cur;
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *ComplexityTable, event: MouseEvent, area: Rect) bool {
        const n = self.functions.len;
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
            if (next == cur) self.inspect_requested = cur;
            self.selected = next;
            return true;
        }
        return false;
    }

    pub fn render(self: ComplexityTable, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.functions.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, n - 1);
        const low_st = self.low_success_style.over(self.style);
        const mod_st = self.mod_info_style.over(self.style);
        const hgh_st = self.high_warning_style.over(self.style);
        const crt_st = self.crit_danger_style.over(self.style);

        const hot = self.hotspotCount();
        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "{d} hotspots / {d}",
                .{ hot, n },
                if (hot > 0) hgh_st else low_st,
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
            const fc = self.functions[idx];
            const is_sel = (idx == sel) and self.focused;
            const y = body.y + r;

            _ = buf.setCell(
                body.x,
                y,
                if (is_sel) "◆" else " ",
                if (is_sel) self.selected_style.over(self.style) else self.style,
            );
            if (body.width <= 2) continue;

            const r_st = switch (fc.risk) {
                .low => low_st,
                .moderate => mod_st,
                .high => hgh_st,
                .critical => crt_st,
            };

            var rem: Rect = .init(body.x + 2, y, body.width - 2, 1);
            if (self.show_depth) {
                rem = rows.rightFmt(
                    rem,
                    6,
                    " cyc:{d:>2} cog:{d:>2} d:{d} {d:>3}L",
                    .{ fc.cyclomatic, fc.cognitive, fc.max_depth, fc.lines },
                    meta,
                    buf,
                );
            } else {
                rem = rows.rightFmt(
                    rem,
                    6,
                    " cyc:{d:>2} cog:{d:>2} {d:>3}L",
                    .{ fc.cyclomatic, fc.cognitive, fc.lines },
                    meta,
                    buf,
                );
            }

            var bbuf: [12]u8 = undefined;
            const btxt = std.fmt.bufPrint(&bbuf, "[{s}] ", .{riskBadge(fc.risk)}) catch "";
            rem = rows.left(rem, btxt, r_st, buf);

            rows.cut(
                rem,
                fc.name,
                if (is_sel) self.selected_style.over(self.style) else self.label_style.over(self.style),
                buf,
            );
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "complexity table counts high-risk hotspots and toggles nesting depth" {
    var ct: ComplexityTable = .{
        .functions = &.{
            .{ .name = "reconcileExpediter", .cyclomatic = 21, .cognitive = 34, .max_depth = 6, .lines = 142, .risk = .critical },
            .{ .name = "balanceMenuCourses", .cyclomatic = 13, .cognitive = 18, .max_depth = 4, .lines = 84, .risk = .high },
            .{ .name = "whiskEmulsion", .cyclomatic = 4, .cognitive = 3, .max_depth = 2, .lines = 26, .risk = .low },
        },
    };
    try testing.expectEqual(@as(usize, 2), ct.hotspotCount());
    try testing.expect(ct.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), ct.selected);
    try testing.expect(ct.handleKey(.{ .code = .enter }));
    try testing.expectEqual(@as(?usize, 1), ct.takeInspect());
    try testing.expect(ct.handleKey(.{ .code = .{ .char = 'd' } }));
    try testing.expect(!ct.show_depth);
    try testing.expect(ct.handleMouse(.{ .col = 6, .row = 3, .button = .left, .action = .press }, .init(0, 0, 56, 5)));
    try testing.expectEqual(@as(usize, 2), ct.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 5));
    defer buf.deinit();
    ct.render(.init(0, 0, 56, 5), &buf);
    try expectRender(testing.allocator, 0, 0, ct, "");
    try expectRender(testing.allocator, 1, 1, ComplexityTable{}, "N");
}
