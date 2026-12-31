//! `MutationScoreCard`: mutation testing summary listing killed, survived, and
//! timed-out mutants with mutation operator tags and unguarded diff preview.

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

pub const MutantOutcome = enum {
    killed,
    survived,
    timed_out,
};

pub const MutantEntry = struct {
    location: []const u8,
    operator: []const u8,
    diff_preview: []const u8 = "",
    outcome: MutantOutcome = .killed,
};

pub const MutationScoreCard = struct {
    target_module: []const u8 = "src/module.zig",
    mutants: []const MutantEntry = &.{},
    selected: usize = 0,
    open_requested: ?usize = null,
    show_diffs: bool = true,
    show_operators: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No mutants evaluated",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    killed_success_style: Style = Style.default.withFg(.green).withBold(),
    survived_danger_style: Style = Style.default.withFg(.red).withBold(),
    timeout_warning_style: Style = Style.default.withFg(.yellow),
    op_info_style: Style = Style.default.withFg(.cyan),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn outcomeBadge(o: MutantOutcome) []const u8 {
        return switch (o) {
            .killed => "[✓KILL] ",
            .survived => "[✕SURV] ",
            .timed_out => "[~T/O]  ",
        };
    }

    pub fn survivedCount(self: MutationScoreCard) usize {
        var count: usize = 0;
        for (self.mutants) |m| {
            if (m.outcome == .survived) count += 1;
        }
        return count;
    }

    pub fn scorePct(self: MutationScoreCard) u8 {
        const n = self.mutants.len;
        if (n == 0) return 0;
        const caught: u64 = n - self.survivedCount();
        return @intCast((caught * 100) / n);
    }

    pub fn takeOpen(self: *MutationScoreCard) ?usize {
        const o = self.open_requested;
        self.open_requested = null;
        return o;
    }

    pub fn handleKey(self: *MutationScoreCard, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('d', .{})) {
            self.show_diffs = !self.show_diffs;
            return true;
        }
        if (key.matches('o', .{})) {
            self.show_operators = !self.show_operators;
            return true;
        }
        const n = self.mutants.len;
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
            self.open_requested = cur;
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *MutationScoreCard, event: MouseEvent, area: Rect) bool {
        const n = self.mutants.len;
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

    pub fn render(self: MutationScoreCard, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.mutants.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, n - 1);
        const kil_st = self.killed_success_style.over(self.style);
        const srv_st = self.survived_danger_style.over(self.style);
        const tmo_st = self.timeout_warning_style.over(self.style);
        const op_st = self.op_info_style.over(self.style);
        const surv = self.survivedCount();

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "score {d}% · {d} survived",
                .{ self.scorePct(), surv },
                if (surv > 0) srv_st else kil_st,
                buf,
            );
            rows.cut(hdr, self.target_module, self.header_style.over(self.style), buf);
        }

        const body = rows.below(area, @intFromBool(has_hdr));
        if (body.isEmpty()) return;

        const vis: usize = body.height;
        const top: usize = if (sel >= vis) sel - vis + 1 else 0;

        var r: u16 = 0;
        while (r < body.height and top + r < n) : (r += 1) {
            const idx = top + r;
            const mt = self.mutants[idx];
            const is_sel = (idx == sel) and self.focused;
            const y = body.y + r;

            _ = buf.setCell(
                body.x,
                y,
                if (is_sel) "◆" else " ",
                if (is_sel) self.selected_style.over(self.style) else self.style,
            );
            if (body.width <= 2) continue;

            const o_st = switch (mt.outcome) {
                .killed => kil_st,
                .survived => srv_st,
                .timed_out => tmo_st,
            };

            var rem: Rect = .init(body.x + 2, y, body.width - 2, 1);
            rem = rows.left(rem, outcomeBadge(mt.outcome), o_st, buf);

            var lbuf: [20]u8 = undefined;
            const ltxt = std.fmt.bufPrint(&lbuf, "{s:<12} ", .{mt.location}) catch mt.location;
            rem = rows.left(
                rem,
                ltxt,
                if (is_sel) self.selected_style.over(self.style) else self.label_style.over(self.style),
                buf,
            );

            if (self.show_operators and mt.operator.len > 0) {
                var obuf: [20]u8 = undefined;
                const otxt = std.fmt.bufPrint(&obuf, "[{s}] ", .{mt.operator}) catch mt.operator;
                rem = rows.left(rem, otxt, op_st, buf);
            }

            if (self.show_diffs and mt.diff_preview.len > 0) {
                rows.cut(rem, mt.diff_preview, if (mt.outcome == .survived) srv_st else meta, buf);
            }
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "mutation score card computes mutation score and toggles operator and diff views" {
    var ms: MutationScoreCard = .{
        .target_module = "Mutations: sauce.zig",
        .mutants = &.{
            .{ .location = "sauce.zig:42", .operator = "boundary", .diff_preview = "< -> <=", .outcome = .survived },
            .{ .location = "sauce.zig:58", .operator = "arith", .diff_preview = "+ -> -", .outcome = .killed },
            .{ .location = "sauce.zig:71", .operator = "negate", .diff_preview = "== -> !=", .outcome = .killed },
            .{ .location = "sauce.zig:94", .operator = "loop", .diff_preview = "i+=1 -> 0", .outcome = .timed_out },
        },
    };
    try testing.expectEqual(@as(usize, 1), ms.survivedCount());
    try testing.expectEqual(@as(u8, 75), ms.scorePct());
    try testing.expect(ms.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), ms.selected);
    try testing.expect(ms.handleKey(.{ .code = .enter }));
    try testing.expectEqual(@as(?usize, 1), ms.takeOpen());
    try testing.expect(ms.handleKey(.{ .code = .{ .char = 'd' } }));
    try testing.expect(!ms.show_diffs);
    try testing.expect(ms.handleKey(.{ .code = .{ .char = 'o' } }));
    try testing.expect(!ms.show_operators);
    try testing.expect(ms.handleMouse(.{ .col = 6, .row = 1, .button = .left, .action = .press }, .init(0, 0, 56, 5)));
    try testing.expectEqual(@as(usize, 0), ms.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 5));
    defer buf.deinit();
    ms.render(.init(0, 0, 56, 5), &buf);
    try expectRender(testing.allocator, 0, 0, ms, "");
    try expectRender(testing.allocator, 1, 1, MutationScoreCard{}, "N");
}
