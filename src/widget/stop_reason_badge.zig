//! `StopReasonBadge`: turn termination card displaying the model stop reason
//! (`end_turn`, `max_tokens`, `tool_use`, `stop_sequence`, `refusal`), output
//! budget fill bar, latency, and stop detail.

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

pub const StopReason = enum {
    end_turn,
    max_tokens,
    tool_use,
    stop_sequence,
    refusal,
};

pub const StopReasonBadge = struct {
    title: []const u8 = "Turn Termination",
    reason: StopReason = .end_turn,
    detail: []const u8 = "",
    output_tokens: u32 = 0,
    limit_tokens: u32 = 4096,
    latency_ms: u32 = 0,
    show_header: bool = true,
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    done_success_style: Style = Style.default.withFg(.green).withBold(),
    trunc_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    tool_accent_style: Style = Style.default.withFg(.cyan).withBold(),
    seq_info_style: Style = Style.default.withFg(.magenta).withBold(),
    refusal_danger_style: Style = Style.default.withFg(.red).withBold(),
    track_style: Style = Style.default.withDim(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn reasonLabel(r: StopReason) []const u8 {
        return switch (r) {
            .end_turn => "✓ END_TURN",
            .max_tokens => "▲ MAX_TOKENS",
            .tool_use => "▸ TOOL_USE",
            .stop_sequence => "■ STOP_SEQUENCE",
            .refusal => "✕ REFUSAL",
        };
    }

    pub fn defaultDetail(r: StopReason) []const u8 {
        return switch (r) {
            .end_turn => "Model completed response naturally",
            .max_tokens => "Hit generation token ceiling",
            .tool_use => "Paused awaiting tool execution",
            .stop_sequence => "Matched configured stop string",
            .refusal => "Blocked by safety policy",
        };
    }

    fn reasonStyle(self: StopReasonBadge) Style {
        return switch (self.reason) {
            .end_turn => self.done_success_style.over(self.style),
            .max_tokens => self.trunc_warning_style.over(self.style),
            .tool_use => self.tool_accent_style.over(self.style),
            .stop_sequence => self.seq_info_style.over(self.style),
            .refusal => self.refusal_danger_style.over(self.style),
        };
    }

    pub fn handleKey(self: *StopReasonBadge, key: Key) bool {
        if (!self.focused) return false;
        const idx: usize = @intFromEnum(self.reason);
        if (key.is(.left) or key.is(.up) or key.matches('h', .{}) or key.matches('k', .{})) {
            self.reason = @enumFromInt(if (idx == 0) 4 else idx - 1);
            return true;
        }
        if (key.is(.right) or key.is(.down) or key.matches('l', .{}) or key.matches('j', .{})) {
            self.reason = @enumFromInt((idx + 1) % 5);
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *StopReasonBadge, event: MouseEvent, area: Rect) bool {
        if (area.isEmpty() or !area.contains(event.position())) return false;
        const idx: usize = @intFromEnum(self.reason);
        if (event.action == .scroll_up) {
            self.reason = @enumFromInt(if (idx == 0) 4 else idx - 1);
            return true;
        }
        if (event.action == .scroll_down or event.isLeft(.press)) {
            self.reason = @enumFromInt((idx + 1) % 5);
            return true;
        }
        return false;
    }

    pub fn render(self: StopReasonBadge, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);
        const r_st = self.reasonStyle();

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(hdr, 6, "{d}ms", .{self.latency_ms}, meta, buf);
            rows.cut(hdr, self.title, self.header_style.over(self.style), buf);
        }

        const body = rows.below(area, @intFromBool(has_hdr));
        if (body.isEmpty()) return;

        // Row 0 of body: prominent stop-reason pill + token count.
        var r0 = rows.rowRect(body, 0);
        const lim: u32 = @max(@as(u32, 1), @max(self.limit_tokens, self.output_tokens));
        r0 = rows.rightFmt(r0, 6, "{d}/{d} tok", .{ self.output_tokens, lim }, meta, buf);

        var pbuf: [40]u8 = undefined;
        const pill = std.fmt.bufPrint(
            &pbuf,
            "{s}[ {s} ]",
            .{ if (self.focused) "◆ " else "  ", reasonLabel(self.reason) },
        ) catch reasonLabel(self.reason);
        rows.cut(r0, pill, if (self.focused) self.selected_style.over(r_st) else r_st, buf);

        if (body.height <= 1) return;

        // Row 1 of body: output token budget bar.
        const bar_y = body.y + 1;
        const trk_st = self.track_style.over(self.style);
        const filled: u16 = @intCast((@as(u64, self.output_tokens) * @as(u64, body.width)) / @as(u64, lim));
        var col: u16 = 0;
        while (col < body.width) : (col += 1) {
            _ = buf.setCell(
                body.x + col,
                bar_y,
                if (col < filled) "█" else "░",
                if (col < filled) r_st else trk_st,
            );
        }

        if (body.height <= 2) return;

        // Row 2 of body: detail string.
        const det = if (self.detail.len > 0) self.detail else defaultDetail(self.reason);
        rows.cut(rows.rowRect(body, 2), det, self.label_style.over(self.style), buf);
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "stop reason badge cycles termination reasons and renders token budget bar" {
    var srb: StopReasonBadge = .{
        .title = "Turn Stop",
        .reason = .tool_use,
        .detail = "tool: lookup_pantry_stock(\"saffron\")",
        .output_tokens = 612,
        .limit_tokens = 2048,
        .latency_ms = 840,
    };
    try testing.expect(srb.handleKey(.{ .code = .right }));
    try testing.expectEqual(StopReason.stop_sequence, srb.reason);
    try testing.expect(srb.handleMouse(.{ .col = 4, .row = 1, .button = .left, .action = .press }, .init(0, 0, 46, 5)));
    try testing.expectEqual(StopReason.refusal, srb.reason);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 46, 5));
    defer buf.deinit();
    srb.render(.init(0, 0, 46, 5), &buf);
    try expectRender(testing.allocator, 0, 0, srb, "");
    try expectRender(testing.allocator, 1, 1, StopReasonBadge{}, "◆");
}
