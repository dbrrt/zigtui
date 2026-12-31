//! `BootBlameChart`: system boot critical-chain waterfall (`systemd-analyze`)
//! ranking firmware, loader, kernel, initrd, and userspace unit durations.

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

pub const BootPhaseKind = enum {
    firmware,
    loader,
    kernel,
    initrd,
    userspace,
};

pub const BootUnitSpanRow = struct {
    phase: BootPhaseKind = .userspace,
    unit_name: []const u8,
    offset_ms: u32 = 0,
    duration_ms: u32 = 0,
    critical_chain: bool = false,
};

pub const BootBlameChart = struct {
    title: []const u8 = "Boot Critical Chain (systemd-analyze)",
    total_boot_ms: u32 = 10000,
    spans: []const BootUnitSpanRow = &.{},
    selected: usize = 0,
    inspect_unit_requested: ?usize = null,
    show_phase: bool = true,
    show_offset: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No boot timing spans recorded",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    crit_danger_style: Style = Style.default.withFg(.red).withBold(),
    slow_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    fast_success_style: Style = Style.default.withFg(.green),
    phase_info_style: Style = Style.default.withFg(.cyan),
    track_style: Style = Style.default.withDim(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn phaseTag(p: BootPhaseKind) []const u8 {
        return switch (p) {
            .firmware => "UEFI",
            .loader => "LOAD",
            .kernel => "KERN",
            .initrd => "INIT",
            .userspace => "USER",
        };
    }

    pub fn criticalCount(self: BootBlameChart) usize {
        var count: usize = 0;
        for (self.spans) |sp| {
            if (sp.critical_chain) count += 1;
        }
        return count;
    }

    pub fn effectiveHorizonMs(self: BootBlameChart) u32 {
        var max_end: u32 = @max(self.total_boot_ms, 1);
        for (self.spans) |sp| {
            const end_ms: u32 = sp.offset_ms +| sp.duration_ms;
            if (end_ms > max_end) max_end = end_ms;
        }
        return max_end;
    }

    pub fn takeInspectUnit(self: *BootBlameChart) ?usize {
        const req = self.inspect_unit_requested;
        self.inspect_unit_requested = null;
        return req;
    }

    pub fn handleKey(self: *BootBlameChart, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('p', .{})) {
            self.show_phase = !self.show_phase;
            return true;
        }
        if (key.matches('o', .{})) {
            self.show_offset = !self.show_offset;
            return true;
        }
        const n = self.spans.len;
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
            self.inspect_unit_requested = cur;
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *BootBlameChart, event: MouseEvent, area: Rect) bool {
        const n = self.spans.len;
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
            if (next == cur) self.inspect_unit_requested = cur;
            self.selected = next;
            return true;
        }
        return false;
    }

    pub fn render(self: BootBlameChart, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.spans.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, n - 1);
        const crit_st = self.crit_danger_style.over(self.style);
        const slow_st = self.slow_warning_style.over(self.style);
        const fast_st = self.fast_success_style.over(self.style);
        const ph_st = self.phase_info_style.over(self.style);
        const trk_st = self.track_style.over(self.style);
        const crits = self.criticalCount();
        const horizon: u32 = self.effectiveHorizonMs();

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            const whole_s: u32 = horizon / 1000;
            const tenths_s: u32 = (horizon % 1000) / 100;
            hdr = rows.rightFmt(
                hdr,
                6,
                "{d}.{d}s ({d} crit)",
                .{ whole_s, tenths_s, crits },
                if (crits > 0) crit_st else fast_st,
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
            const sp = self.spans[idx];
            const is_sel = (idx == sel) and self.focused;
            const y = body.y + r;

            _ = buf.setCell(
                body.x,
                y,
                if (is_sel) "◆" else " ",
                if (is_sel) self.selected_style.over(self.style) else self.style,
            );
            if (body.width <= 2) continue;

            const sp_st = if (sp.critical_chain)
                crit_st
            else if (sp.duration_ms >= 1500)
                slow_st
            else
                fast_st;

            var rem: Rect = .init(body.x + 2, y, body.width - 2, 1);

            if (rem.width > bar_w + 4) {
                const start_clamped: u32 = @min(sp.offset_ms, horizon);
                const end_clamped: u32 = @min(sp.offset_ms +| sp.duration_ms, horizon);
                const c0: usize = (@as(usize, start_clamped) * bar_w) / @as(usize, horizon);
                var c1: usize = (@as(usize, end_clamped) * bar_w) / @as(usize, horizon);
                if (c1 <= c0 and sp.duration_ms > 0) c1 = @min(c0 + 1, bar_w);
                const bx: u16 = rem.x + rem.width - @as(u16, @intCast(bar_w));
                var bi: usize = 0;
                while (bi < bar_w) : (bi += 1) {
                    const active_cell = (bi >= c0 and bi < c1);
                    _ = buf.setCell(
                        bx + @as(u16, @intCast(bi)),
                        y,
                        if (active_cell) "█" else "░",
                        if (active_cell) sp_st else trk_st,
                    );
                }
                rem.width -= @as(u16, @intCast(bar_w));
            }

            if (self.show_offset) {
                rem = rows.rightFmt(
                    rem,
                    6,
                    " @{d}+{d}ms ",
                    .{ sp.offset_ms, sp.duration_ms },
                    sp_st,
                    buf,
                );
            } else {
                rem = rows.rightFmt(rem, 6, " +{d}ms ", .{sp.duration_ms}, sp_st, buf);
            }

            if (self.show_phase) {
                rem = rows.left(rem, phaseTag(sp.phase), ph_st, buf);
                rem = rows.left(rem, " ", meta, buf);
            }

            rows.cut(
                rem,
                sp.unit_name,
                if (is_sel) self.selected_style.over(self.style) else self.label_style.over(self.style),
                buf,
            );
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "boot blame chart computes critical chain and toggles phase and offset" {
    var bbc: BootBlameChart = .{
        .total_boot_ms = 8400,
        .spans = &.{
            .{ .phase = .firmware, .unit_name = "uefi-post", .offset_ms = 0, .duration_ms = 2100, .critical_chain = true },
            .{ .phase = .userspace, .unit_name = "postgresql.service", .offset_ms = 4200, .duration_ms = 2900, .critical_chain = true },
        },
    };
    try testing.expectEqual(@as(usize, 2), bbc.criticalCount());
    try testing.expect(bbc.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), bbc.selected);
    try testing.expect(bbc.handleKey(.{ .code = .enter }));
    try testing.expectEqual(@as(?usize, 1), bbc.takeInspectUnit());
    try testing.expect(bbc.handleKey(.{ .code = .{ .char = 'p' } }));
    try testing.expect(!bbc.show_phase);
    try testing.expect(bbc.handleKey(.{ .code = .{ .char = 'o' } }));
    try testing.expect(!bbc.show_offset);
    try testing.expect(bbc.handleMouse(.{ .col = 5, .row = 1, .button = .left, .action = .press }, .init(0, 0, 56, 5)));
    try testing.expectEqual(@as(usize, 0), bbc.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 5));
    defer buf.deinit();
    bbc.render(.init(0, 0, 56, 5), &buf);
    try expectRender(testing.allocator, 0, 0, bbc, "");
    try expectRender(testing.allocator, 1, 1, BootBlameChart{}, "N");
}
