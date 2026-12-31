//! `LogicAnalyzer`: multi-channel digital timing waveform viewer with protocol
//! decode annotations, trigger edge markers, and delta-time cursor readouts.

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

pub const TriggerEdgeKind = enum {
    rising,
    falling,
    either,
};

pub const LogicChannelRow = struct {
    channel_name: []const u8,
    samples_bits: []const u8,
    decode_tag: []const u8 = "",
    trigger_sample: u16 = 0,
    has_trigger: bool = false,
};

pub const LogicAnalyzer = struct {
    title: []const u8 = "Logic Analyzer (24MHz)",
    delta_cursor_us: u32 = 42,
    trigger_edge: TriggerEdgeKind = .rising,
    channels: []const LogicChannelRow = &.{},
    selected: usize = 0,
    arm_trigger_requested: ?usize = null,
    show_decode: bool = true,
    show_triggers: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No logic analyzer channels captured",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    high_success_style: Style = Style.default.withFg(.green).withBold(),
    low_muted_style: Style = Style.default.withDim(),
    trigger_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    decode_info_style: Style = Style.default.withFg(.cyan),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn edgeGlyph(e: TriggerEdgeKind) []const u8 {
        return switch (e) {
            .rising => "▲",
            .falling => "▼",
            .either => "┼",
        };
    }

    pub fn triggeredCount(self: LogicAnalyzer) usize {
        var count: usize = 0;
        for (self.channels) |ch| {
            if (ch.has_trigger) count += 1;
        }
        return count;
    }

    pub fn takeArmTrigger(self: *LogicAnalyzer) ?usize {
        const req = self.arm_trigger_requested;
        self.arm_trigger_requested = null;
        return req;
    }

    pub fn handleKey(self: *LogicAnalyzer, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('d', .{})) {
            self.show_decode = !self.show_decode;
            return true;
        }
        if (key.matches('t', .{})) {
            self.show_triggers = !self.show_triggers;
            return true;
        }
        const n = self.channels.len;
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
        if (key.is(.enter) or key.matches('a', .{})) {
            self.arm_trigger_requested = cur;
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *LogicAnalyzer, event: MouseEvent, area: Rect) bool {
        const n = self.channels.len;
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
            if (next == cur) self.arm_trigger_requested = cur;
            self.selected = next;
            return true;
        }
        return false;
    }

    pub fn render(self: LogicAnalyzer, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.channels.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, n - 1);
        const hi_st = self.high_success_style.over(self.style);
        const lo_st = self.low_muted_style.over(self.style);
        const trg_st = self.trigger_warning_style.over(self.style);
        const dec_st = self.decode_info_style.over(self.style);
        const trgs = self.triggeredCount();

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "dt={d}us {s}{d}",
                .{ self.delta_cursor_us, edgeGlyph(self.trigger_edge), trgs },
                if (trgs > 0) trg_st else dec_st,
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
            const ch = self.channels[idx];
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

            if (self.show_decode and ch.decode_tag.len > 0) {
                rem = rows.rightFmt(rem, 6, " [{s}]", .{ch.decode_tag}, dec_st, buf);
            }

            const lbl_w: u16 = @min(@as(u16, 8), rem.width / 2);
            const lbl_rect: Rect = .init(rem.x, y, lbl_w, 1);
            rows.cut(
                lbl_rect,
                ch.channel_name,
                if (is_sel) self.selected_style.over(self.style) else self.label_style.over(self.style),
                buf,
            );
            rem = .init(rem.x + lbl_w, y, rem.width - lbl_w, 1);
            rem = rows.left(rem, " ", meta, buf);

            var si: usize = 0;
            while (si < rem.width and si < ch.samples_bits.len) : (si += 1) {
                const bit = ch.samples_bits[si];
                const is_high = (bit == '1' or bit == 'H' or bit == 'h');
                const is_trg = self.show_triggers and ch.has_trigger and (si == @as(usize, ch.trigger_sample));
                const glyph: []const u8 = if (is_trg)
                    edgeGlyph(self.trigger_edge)
                else if (is_high)
                    "█"
                else
                    "_";
                const cell_st = if (is_trg) trg_st else if (is_high) hi_st else lo_st;
                _ = buf.setCell(rem.x + @as(u16, @intCast(si)), y, glyph, cell_st);
            }
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "logic analyzer renders digital waveforms and toggles decode and triggers" {
    var la: LogicAnalyzer = .{
        .channels = &.{
            .{ .channel_name = "SCL", .samples_bits = "1101010101011", .decode_tag = "400k", .trigger_sample = 2, .has_trigger = true },
            .{ .channel_name = "SDA", .samples_bits = "1001101001001", .decode_tag = "0x48+A" },
        },
    };
    try testing.expectEqual(@as(usize, 1), la.triggeredCount());
    try testing.expect(la.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), la.selected);
    try testing.expect(la.handleKey(.{ .code = .enter }));
    try testing.expectEqual(@as(?usize, 1), la.takeArmTrigger());
    try testing.expect(la.handleKey(.{ .code = .{ .char = 'd' } }));
    try testing.expect(!la.show_decode);
    try testing.expect(la.handleKey(.{ .code = .{ .char = 't' } }));
    try testing.expect(!la.show_triggers);
    try testing.expect(la.handleMouse(.{ .col = 5, .row = 1, .button = .left, .action = .press }, .init(0, 0, 56, 5)));
    try testing.expectEqual(@as(usize, 0), la.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 5));
    defer buf.deinit();
    la.render(.init(0, 0, 56, 5), &buf);
    try expectRender(testing.allocator, 0, 0, la, "");
    try expectRender(testing.allocator, 1, 1, LogicAnalyzer{}, "N");
}
