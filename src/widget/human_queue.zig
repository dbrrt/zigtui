//! `HumanQueue`: escalated human-in-the-loop agent questions inbox prioritized
//! by blocking age, risk severity, and quick-reply choice chips.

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

pub const EscalationRisk = enum {
    low,
    medium,
    high,
    critical,
};

pub const HumanQuestion = struct {
    agent: []const u8,
    question: []const u8,
    age_sec: u32 = 0,
    risk: EscalationRisk = .medium,
    choices: []const []const u8 = &.{},
};

pub const HumanReply = struct {
    question_index: usize,
    choice_index: usize,
};

pub const HumanQueue = struct {
    title: []const u8 = "Human Escalations",
    questions: []const HumanQuestion = &.{},
    selected: usize = 0,
    active_choice: usize = 0,
    pending_reply: ?HumanReply = null,
    show_header: bool = true,
    empty_text: []const u8 = "No escalated questions",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    crit_danger_style: Style = Style.default.withFg(.red).withBold(),
    high_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    med_accent_style: Style = Style.default.withFg(.cyan),
    low_success_style: Style = Style.default.withFg(.green),
    choice_info_style: Style = Style.default.withFg(.magenta).withBold(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn takeReply(self: *HumanQueue) ?HumanReply {
        const rep = self.pending_reply;
        self.pending_reply = null;
        return rep;
    }

    pub fn criticalCount(self: HumanQueue) usize {
        var count: usize = 0;
        for (self.questions) |q| {
            if (q.risk == .critical or q.risk == .high) count += 1;
        }
        return count;
    }

    fn riskTag(r: EscalationRisk) []const u8 {
        return switch (r) {
            .low => "LOW",
            .medium => "MED",
            .high => "HIGH",
            .critical => "CRIT",
        };
    }

    fn riskStyle(self: HumanQueue, r: EscalationRisk) Style {
        return switch (r) {
            .low => self.low_success_style.over(self.style),
            .medium => self.med_accent_style.over(self.style),
            .high => self.high_warning_style.over(self.style),
            .critical => self.crit_danger_style.over(self.style),
        };
    }

    pub fn handleKey(self: *HumanQueue, key: Key) bool {
        const n = self.questions.len;
        if (!self.focused or n == 0) return false;
        const cur: usize = @min(self.selected, n - 1);
        const c_len = self.questions[cur].choices.len;
        if (key.is(.up) or key.matches('k', .{})) {
            self.selected = cur -| 1;
            self.active_choice = 0;
            return true;
        }
        if (key.is(.down) or key.matches('j', .{})) {
            self.selected = @min(cur + 1, n - 1);
            self.active_choice = 0;
            return true;
        }
        if (c_len > 0) {
            const c_cur: usize = @min(self.active_choice, c_len - 1);
            if (key.is(.left) or key.matches('h', .{})) {
                self.active_choice = c_cur -| 1;
                return true;
            }
            if (key.is(.right) or key.matches('l', .{})) {
                self.active_choice = @min(c_cur + 1, c_len - 1);
                return true;
            }
        }
        if (key.is(.enter)) {
            const c_idx: usize = if (c_len > 0) @min(self.active_choice, c_len - 1) else 0;
            self.pending_reply = .{ .question_index = cur, .choice_index = c_idx };
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *HumanQueue, event: MouseEvent, area: Rect) bool {
        const n = self.questions.len;
        if (n == 0 or area.isEmpty() or !area.contains(event.position())) return false;
        const cur: usize = @min(self.selected, n - 1);
        if (event.action == .scroll_up) {
            self.selected = cur -| 1;
            self.active_choice = 0;
            return true;
        }
        if (event.action == .scroll_down) {
            self.selected = @min(cur + 1, n - 1);
            self.active_choice = 0;
            return true;
        }
        if (event.isLeft(.press)) {
            const has_hdr = self.show_header and area.height > 1;
            const body = rows.below(area, @intFromBool(has_hdr));
            if (body.isEmpty() or !body.contains(event.position())) return false;
            const q = self.questions[cur];
            const has_bar = body.height >= 3 and q.choices.len > 0;
            const list_h: u16 = if (has_bar) body.height - 1 else body.height;
            if (has_bar and event.row == body.y + list_h and body.width > 0) {
                const c_idx: usize = @min((@as(usize, event.col - body.x) * q.choices.len) / @as(usize, body.width), q.choices.len - 1);
                self.active_choice = c_idx;
                self.pending_reply = .{ .question_index = cur, .choice_index = c_idx };
                return true;
            }
            if (event.row < body.y + list_h) {
                const vis: usize = list_h;
                const top: usize = if (cur >= vis) cur - vis + 1 else 0;
                self.selected = @min(top + (event.row - body.y), n - 1);
                self.active_choice = 0;
                return true;
            }
        }
        return false;
    }

    pub fn render(self: HumanQueue, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.questions.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, n - 1);
        const urgent = self.criticalCount();

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            const hdr_st = if (urgent > 0)
                self.crit_danger_style.over(self.style)
            else
                self.low_success_style.over(self.style);
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(hdr, 6, "{d} blocked !{d}", .{ n, urgent }, hdr_st, buf);
            rows.cut(hdr, self.title, self.header_style.over(self.style), buf);
        }

        const body = rows.below(area, @intFromBool(has_hdr));
        if (body.isEmpty()) return;

        const sq = self.questions[sel];
        const has_bar = body.height >= 3 and sq.choices.len > 0;
        const list_h: u16 = if (has_bar) body.height - 1 else body.height;
        const vis: usize = list_h;
        const top: usize = if (sel >= vis) sel - vis + 1 else 0;

        var r: u16 = 0;
        while (r < list_h and top + r < n) : (r += 1) {
            const idx = top + r;
            const q = self.questions[idx];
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
            const r_st = self.riskStyle(q.risk);
            rem = rows.rightFmt(rem, 4, "{d}s", .{q.age_sec}, meta, buf);

            var rbuf: [16]u8 = undefined;
            const rtxt = std.fmt.bufPrint(&rbuf, "[{s}] ", .{riskTag(q.risk)}) catch "";
            rem = rows.left(rem, rtxt, r_st, buf);

            var abuf: [24]u8 = undefined;
            const atxt = std.fmt.bufPrint(&abuf, "@{s}: ", .{q.agent}) catch q.agent;
            rem = rows.left(rem, atxt, meta, buf);

            rows.cut(
                rem,
                q.question,
                if (is_sel) self.selected_style.over(self.style) else self.label_style.over(self.style),
                buf,
            );
        }

        if (has_bar) {
            var cbar = rows.rowRect(body, list_h);
            cbar = rows.left(cbar, "  Reply: ", meta, buf);
            const act_c: usize = @min(self.active_choice, sq.choices.len - 1);
            const ch_st = self.choice_info_style.over(self.style);
            for (sq.choices, 0..) |ch, cidx| {
                if (cbar.width < 4) break;
                const c_sel = (cidx == act_c) and self.focused;
                var pbuf: [36]u8 = undefined;
                const pill = if (c_sel)
                    std.fmt.bufPrint(&pbuf, "▸[{s}] ", .{ch}) catch ch
                else
                    std.fmt.bufPrint(&pbuf, "[{s}] ", .{ch}) catch ch;
                cbar = rows.left(
                    cbar,
                    pill,
                    if (c_sel) self.selected_style.over(self.style) else ch_st,
                    buf,
                );
            }
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "human queue prioritizes escalated questions and emits quick-reply choices" {
    var hq: HumanQueue = .{
        .title = "Chef Escalations",
        .questions = &.{
            .{ .agent = "purchasing", .question = "Approve EUR 1,420 white truffle PO?", .age_sec = 95, .risk = .critical, .choices = &.{ "Approve", "Cap 800", "Reject" } },
            .{ .agent = "pastry", .question = "Swap Madagascar vanilla for Tahitian?", .age_sec = 32, .risk = .medium, .choices = &.{ "Yes", "Hold" } },
        },
    };
    try testing.expectEqual(@as(usize, 1), hq.criticalCount());
    try testing.expect(hq.handleKey(.{ .code = .right }));
    try testing.expectEqual(@as(usize, 1), hq.active_choice);
    try testing.expect(hq.handleKey(.{ .code = .enter }));
    const rep = hq.takeReply().?;
    try testing.expectEqual(@as(usize, 0), rep.question_index);
    try testing.expectEqual(@as(usize, 1), rep.choice_index);
    try testing.expect(hq.handleMouse(.{ .col = 6, .row = 2, .button = .left, .action = .press }, .init(0, 0, 54, 5)));
    try testing.expectEqual(@as(usize, 1), hq.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 54, 5));
    defer buf.deinit();
    hq.render(.init(0, 0, 54, 5), &buf);
    try expectRender(testing.allocator, 0, 0, hq, "");
    try expectRender(testing.allocator, 1, 1, HumanQueue{}, "N");
}
