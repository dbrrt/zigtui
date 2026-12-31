//! `EscalationLadder`: tiered paging policy view showing primary, secondary,
//! and manager steps with notification channels and ack timeout countdowns.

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

pub const EscalationStepState = enum {
    standby,
    ringing,
    acknowledged,
    timed_out,
};

pub const EscalationTierRow = struct {
    tier_label: []const u8,
    target_responder: []const u8,
    channel: []const u8 = "sms+push",
    remaining_secs: u16 = 300,
    timeout_secs: u16 = 300,
    state: EscalationStepState = .standby,
};

pub const EscalationLadder = struct {
    policy_name: []const u8 = "Escalation: Core API",
    tiers: []const EscalationTierRow = &.{},
    selected: usize = 0,
    escalate_now_requested: ?usize = null,
    show_channels: bool = true,
    show_countdowns: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No escalation tiers configured",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    acked_success_style: Style = Style.default.withFg(.green).withBold(),
    ring_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    timeout_danger_style: Style = Style.default.withFg(.red).withBold(),
    tier_info_style: Style = Style.default.withFg(.cyan),
    standby_muted_style: Style = Style.default.withDim(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn stepBadge(s: EscalationStepState) []const u8 {
        return switch (s) {
            .acknowledged => " [✓ACK] ",
            .ringing => " [!RING]",
            .timed_out => " [✕EXP] ",
            .standby => " [·WAIT]",
        };
    }

    pub fn activeTierIndex(self: EscalationLadder) ?usize {
        for (self.tiers, 0..) |tr, idx| {
            if (tr.state == .ringing or tr.state == .acknowledged) return idx;
        }
        return null;
    }

    pub fn takeEscalateNow(self: *EscalationLadder) ?usize {
        const e = self.escalate_now_requested;
        self.escalate_now_requested = null;
        return e;
    }

    pub fn handleKey(self: *EscalationLadder, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('c', .{})) {
            self.show_channels = !self.show_channels;
            return true;
        }
        if (key.matches('t', .{})) {
            self.show_countdowns = !self.show_countdowns;
            return true;
        }
        const n = self.tiers.len;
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
        if (key.is(.enter) or key.matches('e', .{})) {
            self.escalate_now_requested = cur;
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *EscalationLadder, event: MouseEvent, area: Rect) bool {
        const n = self.tiers.len;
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
            if (next == cur) self.escalate_now_requested = cur;
            self.selected = next;
            return true;
        }
        return false;
    }

    pub fn render(self: EscalationLadder, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.tiers.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, n - 1);
        const ack_st = self.acked_success_style.over(self.style);
        const rng_st = self.ring_warning_style.over(self.style);
        const exp_st = self.timeout_danger_style.over(self.style);
        const tr_st = self.tier_info_style.over(self.style);
        const stb_st = self.standby_muted_style.over(self.style);

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            if (self.activeTierIndex()) |ai| {
                hdr = rows.rightFmt(hdr, 6, "active L{d}/{d}", .{ ai + 1, n }, rng_st, buf);
            } else {
                hdr = rows.rightFmt(hdr, 6, "{d} tiers", .{n}, tr_st, buf);
            }
            rows.cut(hdr, self.policy_name, self.header_style.over(self.style), buf);
        }

        const body = rows.below(area, @intFromBool(has_hdr));
        if (body.isEmpty()) return;

        const vis: usize = body.height;
        const top: usize = if (sel >= vis) sel - vis + 1 else 0;

        var r: u16 = 0;
        while (r < body.height and top + r < n) : (r += 1) {
            const idx = top + r;
            const tr = self.tiers[idx];
            const is_sel = (idx == sel) and self.focused;
            const y = body.y + r;

            _ = buf.setCell(
                body.x,
                y,
                if (is_sel) "◆" else " ",
                if (is_sel) self.selected_style.over(self.style) else self.style,
            );
            if (body.width <= 2) continue;

            const s_st = switch (tr.state) {
                .acknowledged => ack_st,
                .ringing => rng_st,
                .timed_out => exp_st,
                .standby => stb_st,
            };

            var rem: Rect = .init(body.x + 2, y, body.width - 2, 1);
            if (self.show_countdowns) {
                rem = rows.rightFmt(rem, 6, " {d}s/{d}s", .{ tr.remaining_secs, tr.timeout_secs }, s_st, buf);
            }
            rem = rows.right(rem, stepBadge(tr.state), 6, s_st, buf);
            if (self.show_channels) {
                rem = rows.rightFmt(rem, 6, " [{s}]", .{tr.channel}, meta, buf);
            }

            var lbuf: [20]u8 = undefined;
            const ltxt = std.fmt.bufPrint(&lbuf, "L{d} {s:<9} ", .{ (idx + 1) % 10, tr.tier_label }) catch tr.tier_label;
            rem = rows.left(rem, ltxt, tr_st, buf);
            rem = rows.left(rem, "@", meta, buf);
            rows.cut(
                rem,
                tr.target_responder,
                if (is_sel) self.selected_style.over(self.style) else self.label_style.over(self.style),
                buf,
            );
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "escalation ladder locates active tier and toggles channels and countdowns" {
    var el: EscalationLadder = .{
        .policy_name = "Escalation: kitchen-pos",
        .tiers = &.{
            .{ .tier_label = "Primary", .target_responder = "kenji", .channel = "push", .remaining_secs = 0, .timeout_secs = 180, .state = .timed_out },
            .{ .tier_label = "Secondary", .target_responder = "camille", .channel = "voice", .remaining_secs = 95, .timeout_secs = 300, .state = .ringing },
            .{ .tier_label = "Manager", .target_responder = "helene", .channel = "voice+sms", .remaining_secs = 600, .timeout_secs = 600, .state = .standby },
        },
    };
    try testing.expectEqual(@as(?usize, 1), el.activeTierIndex());
    try testing.expect(el.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), el.selected);
    try testing.expect(el.handleKey(.{ .code = .{ .char = 'e' } }));
    try testing.expectEqual(@as(?usize, 1), el.takeEscalateNow());
    try testing.expect(el.handleKey(.{ .code = .{ .char = 'c' } }));
    try testing.expect(!el.show_channels);
    try testing.expect(el.handleKey(.{ .code = .{ .char = 't' } }));
    try testing.expect(!el.show_countdowns);
    try testing.expect(el.handleMouse(.{ .col = 6, .row = 1, .button = .left, .action = .press }, .init(0, 0, 56, 5)));
    try testing.expectEqual(@as(usize, 0), el.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 5));
    defer buf.deinit();
    el.render(.init(0, 0, 56, 5), &buf);
    try expectRender(testing.allocator, 0, 0, el, "");
    try expectRender(testing.allocator, 1, 1, EscalationLadder{}, "N");
}
