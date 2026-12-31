//! `PmuCounters`: hardware performance-counter tile set (`IPC`, branch miss `%`,
//! `L1`/`LLC` miss rate, stalled cycles) with utilization bars and targets.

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

pub const PmuCounterHealth = enum {
    healthy,
    elevated,
    bottleneck,
};

pub const PmuCounterTile = struct {
    label: []const u8,
    value_text: []const u8,
    target_text: []const u8 = "",
    fill_pct: u8 = 0,
    health: PmuCounterHealth = .healthy,
};

pub const PmuCounters = struct {
    title: []const u8 = "PMU Hardware Counters",
    cycles_per_sec_mhz: u32 = 3800,
    counters: []const PmuCounterTile = &.{},
    selected: usize = 0,
    reset_requested: ?usize = null,
    show_bars: bool = true,
    show_targets: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No PMU counters sampled",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    ok_success_style: Style = Style.default.withFg(.green).withBold(),
    warn_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    crit_danger_style: Style = Style.default.withFg(.red).withBold(),
    freq_info_style: Style = Style.default.withFg(.cyan),
    track_style: Style = Style.default.withDim(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn healthBadge(h: PmuCounterHealth) []const u8 {
        return switch (h) {
            .healthy => "[✓ OK] ",
            .elevated => "[! WRN]",
            .bottleneck => "[✕ BTL]",
        };
    }

    pub fn bottleneckCount(self: PmuCounters) usize {
        var count: usize = 0;
        for (self.counters) |c| {
            if (c.health == .bottleneck) count += 1;
        }
        return count;
    }

    pub fn takeReset(self: *PmuCounters) ?usize {
        const r = self.reset_requested;
        self.reset_requested = null;
        return r;
    }

    pub fn handleKey(self: *PmuCounters, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('b', .{})) {
            self.show_bars = !self.show_bars;
            return true;
        }
        if (key.matches('t', .{})) {
            self.show_targets = !self.show_targets;
            return true;
        }
        const n = self.counters.len;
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
        if (key.is(.enter) or key.matches('r', .{})) {
            self.reset_requested = cur;
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *PmuCounters, event: MouseEvent, area: Rect) bool {
        const n = self.counters.len;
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
            if (next == cur) self.reset_requested = cur;
            self.selected = next;
            return true;
        }
        return false;
    }

    pub fn render(self: PmuCounters, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.counters.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, n - 1);
        const ok_st = self.ok_success_style.over(self.style);
        const wrn_st = self.warn_warning_style.over(self.style);
        const crt_st = self.crit_danger_style.over(self.style);
        const frq_st = self.freq_info_style.over(self.style);
        const trk_st = self.track_style.over(self.style);

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "{d}MHz · {d} btl",
                .{ self.cycles_per_sec_mhz, self.bottleneckCount() },
                frq_st,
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
            const c = self.counters[idx];
            const is_sel = (idx == sel) and self.focused;
            const y = body.y + r;

            _ = buf.setCell(
                body.x,
                y,
                if (is_sel) "◆" else " ",
                if (is_sel) self.selected_style.over(self.style) else self.style,
            );
            if (body.width <= 2) continue;

            const h_st = switch (c.health) {
                .healthy => ok_st,
                .elevated => wrn_st,
                .bottleneck => crt_st,
            };

            var rem: Rect = .init(body.x + 2, y, body.width - 2, 1);
            if (self.show_bars and rem.width > 12) {
                const bar_cells: u16 = 6;
                const slot_w: u16 = bar_cells + 3;
                const bx: u16 = rem.x + rem.width - slot_w;
                _ = buf.setCell(bx, y, " ", self.style);
                _ = buf.setCell(bx + 1, y, "[", trk_st);
                const pct: u32 = @min(c.fill_pct, 100);
                const filled: u16 = @intCast((pct * bar_cells + 50) / 100);
                var bi: u16 = 0;
                while (bi < bar_cells) : (bi += 1) {
                    _ = buf.setCell(
                        bx + 2 + bi,
                        y,
                        if (bi < filled) "█" else "░",
                        if (bi < filled) h_st else trk_st,
                    );
                }
                _ = buf.setCell(bx + 2 + bar_cells, y, "]", trk_st);
                rem.width -= slot_w;
            }

            if (self.show_targets and c.target_text.len > 0) {
                rem = rows.rightFmt(rem, 6, " ({s})", .{c.target_text}, meta, buf);
            }
            rem = rows.rightFmt(rem, 6, " {s}", .{c.value_text}, h_st, buf);

            rem = rows.left(rem, healthBadge(c.health), h_st, buf);
            rem = rows.left(rem, " ", self.style, buf);
            rows.cut(
                rem,
                c.label,
                if (is_sel) self.selected_style.over(self.style) else self.label_style.over(self.style),
                buf,
            );
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "pmu counters counts bottlenecks and toggles bars and targets" {
    var pmu: PmuCounters = .{
        .title = "PMU: whiskSimd",
        .cycles_per_sec_mhz = 4200,
        .counters = &.{
            .{ .label = "IPC", .value_text = "2.84", .target_text = ">2.0", .fill_pct = 72, .health = .healthy },
            .{ .label = "LLC Miss", .value_text = "18.4%", .target_text = "<5%", .fill_pct = 88, .health = .bottleneck },
        },
    };
    try testing.expectEqual(@as(usize, 1), pmu.bottleneckCount());
    try testing.expect(pmu.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), pmu.selected);
    try testing.expect(pmu.handleKey(.{ .code = .{ .char = 'r' } }));
    try testing.expectEqual(@as(?usize, 1), pmu.takeReset());
    try testing.expect(pmu.handleKey(.{ .code = .{ .char = 'b' } }));
    try testing.expect(!pmu.show_bars);
    try testing.expect(pmu.handleKey(.{ .code = .{ .char = 't' } }));
    try testing.expect(!pmu.show_targets);
    try testing.expect(pmu.handleMouse(.{ .col = 6, .row = 1, .button = .left, .action = .press }, .init(0, 0, 56, 5)));
    try testing.expectEqual(@as(usize, 0), pmu.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 5));
    defer buf.deinit();
    pmu.render(.init(0, 0, 56, 5), &buf);
    try expectRender(testing.allocator, 0, 0, pmu, "");
    try expectRender(testing.allocator, 1, 1, PmuCounters{}, "N");
}
