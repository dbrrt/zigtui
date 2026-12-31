//! `WatchdogCard`: hardware watchdog (`IWDG`/`WWDG`) and brownout-reset card
//! tracking last reset cause, timeout window, kick age, and panic counter.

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

pub const WatchdogResetCause = enum {
    power_on_clean,
    wdt_timeout,
    brownout_bor,
    hardfault_panic,
};

pub const WatchdogChannelRow = struct {
    wdt_name: []const u8,
    kick_age_ms: u32 = 0,
    timeout_ms: u32 = 5000,
    last_reset: WatchdogResetCause = .power_on_clean,
    panic_count: u16 = 0,
    armed: bool = true,
};

pub const WatchdogCard = struct {
    mcu_title: []const u8 = "Hardware Watchdogs & Reset",
    channels: []const WatchdogChannelRow = &.{},
    selected: usize = 0,
    kick_now_requested: ?usize = null,
    show_reset_cause: bool = true,
    show_panics: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No hardware watchdog timers configured",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    healthy_success_style: Style = Style.default.withFg(.green).withBold(),
    late_kick_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    fault_danger_style: Style = Style.default.withFg(.red).withBold(),
    cause_info_style: Style = Style.default.withFg(.cyan),
    track_style: Style = Style.default.withDim(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn causeBadge(c: WatchdogResetCause) []const u8 {
        return switch (c) {
            .power_on_clean => "POR ",
            .wdt_timeout => "WDTR",
            .brownout_bor => "BOR ",
            .hardfault_panic => "PANC",
        };
    }

    pub fn faultedCount(self: WatchdogCard) usize {
        var count: usize = 0;
        for (self.channels) |ch| {
            if (ch.last_reset != .power_on_clean or ch.panic_count > 0 or ch.kick_age_ms >= ch.timeout_ms) {
                count += 1;
            }
        }
        return count;
    }

    pub fn takeKickNow(self: *WatchdogCard) ?usize {
        const req = self.kick_now_requested;
        self.kick_now_requested = null;
        return req;
    }

    pub fn handleKey(self: *WatchdogCard, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('r', .{})) {
            self.show_reset_cause = !self.show_reset_cause;
            return true;
        }
        if (key.matches('p', .{})) {
            self.show_panics = !self.show_panics;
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
        if (key.is(.enter) or key.matches('w', .{})) {
            self.kick_now_requested = cur;
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *WatchdogCard, event: MouseEvent, area: Rect) bool {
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
            if (next == cur) self.kick_now_requested = cur;
            self.selected = next;
            return true;
        }
        return false;
    }

    pub fn render(self: WatchdogCard, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.channels.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, n - 1);
        const ok_st = self.healthy_success_style.over(self.style);
        const wrn_st = self.late_kick_warning_style.over(self.style);
        const flt_st = self.fault_danger_style.over(self.style);
        const cs_st = self.cause_info_style.over(self.style);
        const trk_st = self.track_style.over(self.style);
        const faults = self.faultedCount();

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "{d}/{d} clean",
                .{ n -| faults, n },
                if (faults > 0) flt_st else ok_st,
                buf,
            );
            rows.cut(hdr, self.mcu_title, self.header_style.over(self.style), buf);
        }

        const body = rows.below(area, @intFromBool(has_hdr));
        if (body.isEmpty()) return;

        const vis: usize = body.height;
        const top: usize = if (sel >= vis) sel - vis + 1 else 0;
        const bar_w: usize = 6;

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

            const win_ms: u32 = @max(ch.timeout_ms, 1);
            const age_pct: usize = (@as(usize, @min(ch.kick_age_ms, win_ms)) * 100) / @as(usize, win_ms);
            const w_st = if (ch.last_reset != .power_on_clean or ch.panic_count > 0 or age_pct >= 90)
                flt_st
            else if (age_pct >= 65)
                wrn_st
            else
                ok_st;

            var rem: Rect = .init(body.x + 2, y, body.width - 2, 1);

            if (rem.width > bar_w + 8) {
                const filled: usize = (age_pct * bar_w) / 100;
                const bx: u16 = rem.x + rem.width - @as(u16, @intCast(bar_w));
                var bi: usize = 0;
                while (bi < bar_w) : (bi += 1) {
                    _ = buf.setCell(
                        bx + @as(u16, @intCast(bi)),
                        y,
                        if (bi < filled) "█" else "░",
                        if (bi < filled) w_st else trk_st,
                    );
                }
                rem.width -= @as(u16, @intCast(bar_w));
            }

            if (self.show_panics) {
                rem = rows.rightFmt(
                    rem,
                    6,
                    " p={d} ",
                    .{ch.panic_count},
                    if (ch.panic_count > 0) flt_st else meta,
                    buf,
                );
            }

            rem = rows.rightFmt(rem, 6, " {d}/{d}ms", .{ ch.kick_age_ms, win_ms }, w_st, buf);

            if (self.show_reset_cause) {
                rem = rows.left(
                    rem,
                    causeBadge(ch.last_reset),
                    if (ch.last_reset == .power_on_clean) cs_st else flt_st,
                    buf,
                );
                rem = rows.left(rem, " ", meta, buf);
            }

            rem = rows.left(rem, if (ch.armed) "● " else "• ", w_st, buf);

            rows.cut(
                rem,
                ch.wdt_name,
                if (is_sel) self.selected_style.over(self.style) else self.label_style.over(self.style),
                buf,
            );
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "watchdog card flags non-clean resets and toggles reset cause and panics" {
    var wc: WatchdogCard = .{
        .channels = &.{
            .{ .wdt_name = "iwdg0", .kick_age_ms = 420, .timeout_ms = 2000, .last_reset = .power_on_clean },
            .{ .wdt_name = "task_wdt", .kick_age_ms = 4600, .timeout_ms = 5000, .last_reset = .wdt_timeout, .panic_count = 2 },
        },
    };
    try testing.expectEqual(@as(usize, 1), wc.faultedCount());
    try testing.expect(wc.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), wc.selected);
    try testing.expect(wc.handleKey(.{ .code = .enter }));
    try testing.expectEqual(@as(?usize, 1), wc.takeKickNow());
    try testing.expect(wc.handleKey(.{ .code = .{ .char = 'r' } }));
    try testing.expect(!wc.show_reset_cause);
    try testing.expect(wc.handleKey(.{ .code = .{ .char = 'p' } }));
    try testing.expect(!wc.show_panics);
    try testing.expect(wc.handleMouse(.{ .col = 5, .row = 1, .button = .left, .action = .press }, .init(0, 0, 56, 5)));
    try testing.expectEqual(@as(usize, 0), wc.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 5));
    defer buf.deinit();
    wc.render(.init(0, 0, 56, 5), &buf);
    try expectRender(testing.allocator, 0, 0, wc, "");
    try expectRender(testing.allocator, 1, 1, WatchdogCard{}, "N");
}
