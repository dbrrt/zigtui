//! `TemperatureDial`: compact sampling-parameter strip (`temperature`, `top_p`,
//! `top_k`, `max_tokens`, and `seed`) with interactive keyboard/mouse tuning.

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

pub const TemperatureDial = struct {
    title: []const u8 = "Sampling Controls",
    temperature: f64 = 0.7,
    top_p: f64 = 0.95,
    top_k: u32 = 40,
    max_tokens: u32 = 2048,
    seed: u32 = 42,
    selected_param: usize = 0,
    show_header: bool = true,
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    deterministic_info_style: Style = Style.default.withFg(.cyan).withBold(),
    balanced_success_style: Style = Style.default.withFg(.green).withBold(),
    creative_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    param_accent_style: Style = Style.default.withFg(.magenta),
    track_style: Style = Style.default.withDim(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    fn cleanTemp(v: f64) f64 {
        return if (std.math.isFinite(v)) std.math.clamp(v, 0.0, 2.0) else 0.7;
    }

    fn cleanTopP(v: f64) f64 {
        return if (std.math.isFinite(v)) std.math.clamp(v, 0.0, 1.0) else 0.95;
    }

    pub fn regimeLabel(self: TemperatureDial) []const u8 {
        const t = cleanTemp(self.temperature);
        if (t <= 0.15) return "GREEDY";
        if (t <= 0.85) return "BALANCED";
        return "CREATIVE";
    }

    fn regimeStyle(self: TemperatureDial) Style {
        const t = cleanTemp(self.temperature);
        if (t <= 0.15) return self.deterministic_info_style.over(self.style);
        if (t <= 0.85) return self.balanced_success_style.over(self.style);
        return self.creative_warning_style.over(self.style);
    }

    fn stepParam(self: *TemperatureDial, dir: i32) void {
        const sel: usize = @min(self.selected_param, 4);
        switch (sel) {
            0 => self.temperature = std.math.clamp(cleanTemp(self.temperature) + @as(f64, @floatFromInt(dir)) * 0.05, 0.0, 2.0),
            1 => self.top_p = std.math.clamp(cleanTopP(self.top_p) + @as(f64, @floatFromInt(dir)) * 0.05, 0.05, 1.0),
            2 => {
                if (dir < 0) self.top_k = @max(@as(u32, 1), self.top_k -| 5) else self.top_k = @min(@as(u32, 500), self.top_k +| 5);
            },
            3 => {
                if (dir < 0) self.max_tokens = @max(@as(u32, 64), self.max_tokens -| 128) else self.max_tokens = @min(@as(u32, 32768), self.max_tokens +| 128);
            },
            else => {
                if (dir < 0) self.seed -|= 1 else self.seed +|= 1;
            },
        }
    }

    pub fn handleKey(self: *TemperatureDial, key: Key) bool {
        if (!self.focused) return false;
        const cur: usize = @min(self.selected_param, 4);
        if (key.is(.up) or key.matches('k', .{})) {
            self.selected_param = cur -| 1;
            return true;
        }
        if (key.is(.down) or key.matches('j', .{})) {
            self.selected_param = @min(cur + 1, 4);
            return true;
        }
        if (key.is(.left) or key.matches('h', .{})) {
            self.stepParam(-1);
            return true;
        }
        if (key.is(.right) or key.matches('l', .{})) {
            self.stepParam(1);
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *TemperatureDial, event: MouseEvent, area: Rect) bool {
        if (area.isEmpty() or !area.contains(event.position())) return false;
        const cur: usize = @min(self.selected_param, 4);
        if (event.action == .scroll_up) {
            self.selected_param = cur -| 1;
            return true;
        }
        if (event.action == .scroll_down) {
            self.selected_param = @min(cur + 1, 4);
            return true;
        }
        if (event.isLeft(.press)) {
            const has_hdr = self.show_header and area.height > 1;
            const body = rows.below(area, @intFromBool(has_hdr));
            if (body.isEmpty() or !body.contains(event.position())) return false;
            const vis: usize = body.height;
            const top: usize = if (cur >= vis) cur - vis + 1 else 0;
            self.selected_param = @min(top + (event.row - body.y), 4);
            return true;
        }
        return false;
    }

    pub fn render(self: TemperatureDial, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);
        const reg_st = self.regimeStyle();

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(hdr, 6, "[{s}]", .{self.regimeLabel()}, reg_st, buf);
            rows.cut(hdr, self.title, self.header_style.over(self.style), buf);
        }

        const body = rows.below(area, @intFromBool(has_hdr));
        if (body.isEmpty()) return;

        const sel: usize = @min(self.selected_param, 4);
        const vis: usize = body.height;
        const top: usize = if (sel >= vis) sel - vis + 1 else 0;
        const names = [5][]const u8{ "temperature", "top_p", "top_k", "max_tokens", "seed" };
        const ratios = [5]f64{
            cleanTemp(self.temperature) / 2.0,
            cleanTopP(self.top_p),
            std.math.clamp(@as(f64, @floatFromInt(self.top_k)) / 100.0, 0.0, 1.0),
            std.math.clamp(@as(f64, @floatFromInt(self.max_tokens)) / 8192.0, 0.0, 1.0),
            std.math.clamp(@as(f64, @floatFromInt(self.seed % 100)) / 100.0, 0.0, 1.0),
        };
        const trk_st = self.track_style.over(self.style);
        const acc_st = self.param_accent_style.over(self.style);

        var r: u16 = 0;
        while (r < body.height and top + r < 5) : (r += 1) {
            const idx = top + r;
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
            var vbuf: [20]u8 = undefined;
            var fbuf: [16]u8 = undefined;
            const val_txt = switch (idx) {
                0 => format.compact(cleanTemp(self.temperature), &fbuf),
                1 => format.compact(cleanTopP(self.top_p), &fbuf),
                2 => std.fmt.bufPrint(&vbuf, "{d}", .{self.top_k}) catch "",
                3 => std.fmt.bufPrint(&vbuf, "{d}", .{self.max_tokens}) catch "",
                else => std.fmt.bufPrint(&vbuf, "#{d}", .{self.seed}) catch "",
            };
            const val_st = if (idx == 0) reg_st else if (idx == 4) meta else acc_st;
            rem = rows.right(rem, val_txt, 8, val_st, buf);

            var nbuf: [20]u8 = undefined;
            const ntxt = std.fmt.bufPrint(&nbuf, "{s:<12} ", .{names[idx]}) catch names[idx];
            rem = rows.left(
                rem,
                ntxt,
                if (is_sel) self.selected_style.over(self.style) else self.label_style.over(self.style),
                buf,
            );

            if (rem.width >= 4) {
                const bar_w: u16 = @min(rem.width, 18);
                const filled: u16 = @intFromFloat(@round(ratios[idx] * @as(f64, @floatFromInt(bar_w))));
                var c: u16 = 0;
                while (c < bar_w) : (c += 1) {
                    _ = buf.setCell(
                        rem.x + c,
                        y,
                        if (c < filled) "█" else "░",
                        if (c < filled) val_st else trk_st,
                    );
                }
            }
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "temperature dial steps sampling parameters and classifies regime" {
    var td: TemperatureDial = .{
        .temperature = 0.1,
        .top_p = 0.9,
        .top_k = 40,
        .max_tokens = 1024,
        .seed = 7,
    };
    try testing.expectEqualStrings("GREEDY", td.regimeLabel());
    try testing.expect(td.handleKey(.{ .code = .right }));
    try testing.expect(td.handleKey(.{ .code = .right }));
    try testing.expectEqualStrings("BALANCED", td.regimeLabel());
    try testing.expect(td.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), td.selected_param);
    try testing.expect(td.handleMouse(.{ .col = 6, .row = 3, .button = .left, .action = .press }, .init(0, 0, 46, 6)));
    try testing.expectEqual(@as(usize, 2), td.selected_param);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 46, 6));
    defer buf.deinit();
    td.render(.init(0, 0, 46, 6), &buf);
    try expectRender(testing.allocator, 0, 0, td, "");
    try expectRender(testing.allocator, 1, 1, TemperatureDial{}, "◆");
}
