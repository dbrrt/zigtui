//! `CpuFreqBars`: per-core clock frequency and P-core/E-core utilization bars
//! with interactive governor cycling (`performance`, `schedutil`, `powersave`).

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

pub const CpuGovernorKind = enum(u8) {
    performance = 0,
    schedutil = 1,
    powersave = 2,
};

pub const CpuCoreTier = enum {
    p_core,
    e_core,
};

pub const CpuCoreFreqRow = struct {
    core_label: []const u8,
    tier: CpuCoreTier = .p_core,
    cur_mhz: u32 = 0,
    max_mhz: u32 = 4000,
    boost_active: bool = false,
};

pub const CpuFreqBars = struct {
    title: []const u8 = "CPU Frequency & Governors",
    governor: CpuGovernorKind = .schedutil,
    cores: []const CpuCoreFreqRow = &.{},
    selected: usize = 0,
    governor_changed: ?CpuGovernorKind = null,
    show_tier: bool = true,
    show_mhz: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No CPU frequency cores reported",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    boost_accent_style: Style = Style.default.withFg(.yellow).withBold(),
    pcore_info_style: Style = Style.default.withFg(.cyan).withBold(),
    ecore_success_style: Style = Style.default.withFg(.green),
    track_style: Style = Style.default.withDim(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn governorLabel(g: CpuGovernorKind) []const u8 {
        return switch (g) {
            .performance => "PERF",
            .schedutil => "SCHED",
            .powersave => "SAVE",
        };
    }

    pub fn tierBadge(t: CpuCoreTier) []const u8 {
        return switch (t) {
            .p_core => "P",
            .e_core => "E",
        };
    }

    pub fn boostedCount(self: CpuFreqBars) usize {
        var count: usize = 0;
        for (self.cores) |c| {
            if (c.boost_active) count += 1;
        }
        return count;
    }

    pub fn takeGovernorChange(self: *CpuFreqBars) ?CpuGovernorKind {
        const req = self.governor_changed;
        self.governor_changed = null;
        return req;
    }

    fn cycleGovernor(self: *CpuFreqBars) void {
        const next_idx: u8 = (@as(u8, @intFromEnum(self.governor)) + 1) % 3;
        self.governor = @enumFromInt(next_idx);
        self.governor_changed = self.governor;
    }

    pub fn handleKey(self: *CpuFreqBars, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('t', .{})) {
            self.show_tier = !self.show_tier;
            return true;
        }
        if (key.matches('m', .{})) {
            self.show_mhz = !self.show_mhz;
            return true;
        }
        if (key.matches('g', .{})) {
            self.cycleGovernor();
            return true;
        }
        const n = self.cores.len;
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
            self.cycleGovernor();
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *CpuFreqBars, event: MouseEvent, area: Rect) bool {
        const n = self.cores.len;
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
            if (has_hdr and event.row == area.y) {
                self.cycleGovernor();
                return true;
            }
            const body = rows.below(area, @intFromBool(has_hdr));
            if (body.isEmpty() or !body.contains(event.position())) return false;
            const vis: usize = body.height;
            const top: usize = if (cur >= vis) cur - vis + 1 else 0;
            const next = @min(top + (event.row - body.y), n - 1);
            if (next == cur) self.cycleGovernor();
            self.selected = next;
            return true;
        }
        return false;
    }

    pub fn render(self: CpuFreqBars, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.cores.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, n - 1);
        const boost_st = self.boost_accent_style.over(self.style);
        const p_st = self.pcore_info_style.over(self.style);
        const e_st = self.ecore_success_style.over(self.style);
        const trk_st = self.track_style.over(self.style);
        const boosts = self.boostedCount();

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "[{s}] {d} turbo",
                .{ governorLabel(self.governor), boosts },
                if (boosts > 0) boost_st else p_st,
                buf,
            );
            rows.cut(hdr, self.title, self.header_style.over(self.style), buf);
        }

        const body = rows.below(area, @intFromBool(has_hdr));
        if (body.isEmpty()) return;

        const vis: usize = body.height;
        const top: usize = if (sel >= vis) sel - vis + 1 else 0;
        const bar_w: usize = 8;

        var r: u16 = 0;
        while (r < body.height and top + r < n) : (r += 1) {
            const idx = top + r;
            const c = self.cores[idx];
            const is_sel = (idx == sel) and self.focused;
            const y = body.y + r;

            _ = buf.setCell(
                body.x,
                y,
                if (is_sel) "◆" else " ",
                if (is_sel) self.selected_style.over(self.style) else self.style,
            );
            if (body.width <= 2) continue;

            const t_st = switch (c.tier) {
                .p_core => p_st,
                .e_core => e_st,
            };
            const fill_st = if (c.boost_active) boost_st else t_st;

            var rem: Rect = .init(body.x + 2, y, body.width - 2, 1);

            if (rem.width > bar_w + 4) {
                const max_m: u32 = @max(c.max_mhz, 1);
                const clamped_m: u32 = @min(c.cur_mhz, max_m);
                const filled: usize = (@as(usize, clamped_m) * bar_w) / @as(usize, max_m);
                const bx: u16 = rem.x + rem.width - @as(u16, @intCast(bar_w));
                var bi: usize = 0;
                while (bi < bar_w) : (bi += 1) {
                    _ = buf.setCell(
                        bx + @as(u16, @intCast(bi)),
                        y,
                        if (bi < filled) "█" else "░",
                        if (bi < filled) fill_st else trk_st,
                    );
                }
                rem.width -= @as(u16, @intCast(bar_w));
            }

            if (self.show_mhz) {
                rem = rows.rightFmt(
                    rem,
                    6,
                    " {d}MHz{s} ",
                    .{ c.cur_mhz, if (c.boost_active) "*" else " " },
                    fill_st,
                    buf,
                );
            }

            if (self.show_tier) {
                rem = rows.left(rem, "[", meta, buf);
                rem = rows.left(rem, tierBadge(c.tier), t_st, buf);
                rem = rows.left(rem, "] ", meta, buf);
            }

            rows.cut(
                rem,
                c.core_label,
                if (is_sel) self.selected_style.over(self.style) else self.label_style.over(self.style),
                buf,
            );
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "cpu freq bars cycles governor and toggles tier and mhz" {
    var cfb: CpuFreqBars = .{
        .cores = &.{
            .{ .core_label = "cpu0", .tier = .p_core, .cur_mhz = 4850, .max_mhz = 5000, .boost_active = true },
            .{ .core_label = "cpu4", .tier = .e_core, .cur_mhz = 1800, .max_mhz = 3200 },
        },
    };
    try testing.expectEqual(@as(usize, 1), cfb.boostedCount());
    try testing.expect(cfb.handleKey(.{ .code = .{ .char = 'g' } }));
    try testing.expectEqual(@as(?CpuGovernorKind, .powersave), cfb.takeGovernorChange());
    try testing.expect(cfb.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), cfb.selected);
    try testing.expect(cfb.handleKey(.{ .code = .{ .char = 't' } }));
    try testing.expect(!cfb.show_tier);
    try testing.expect(cfb.handleKey(.{ .code = .{ .char = 'm' } }));
    try testing.expect(!cfb.show_mhz);
    try testing.expect(cfb.handleMouse(.{ .col = 5, .row = 1, .button = .left, .action = .press }, .init(0, 0, 56, 5)));
    try testing.expectEqual(@as(usize, 0), cfb.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 5));
    defer buf.deinit();
    cfb.render(.init(0, 0, 56, 5), &buf);
    try expectRender(testing.allocator, 0, 0, cfb, "");
    try expectRender(testing.allocator, 1, 1, CpuFreqBars{}, "N");
}
