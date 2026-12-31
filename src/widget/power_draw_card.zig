//! `PowerDrawCard`: package, core, GPU, DRAM, and peripheral wattage breakdown
//! (`RAPL`/`powermetrics`) with power-limit caps and energy sparklines.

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

pub const RaplDomainKind = enum {
    package,
    cpu_core,
    gpu_soc,
    dram,
    peripheral,
};

pub const PowerDomainRow = struct {
    domain: RaplDomainKind = .package,
    name: []const u8,
    watts_mw: u32 = 0,
    cap_mw: u32 = 65000,
    sparkline: []const u8 = "",
    capped: bool = false,
};

pub const PowerDrawCard = struct {
    title: []const u8 = "RAPL Power Domains",
    domains: []const PowerDomainRow = &.{},
    selected: usize = 0,
    reset_energy_requested: ?usize = null,
    show_spark: bool = true,
    show_caps: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No RAPL power domains readable",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    normal_success_style: Style = Style.default.withFg(.green).withBold(),
    near_cap_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    capped_danger_style: Style = Style.default.withFg(.red).withBold(),
    domain_info_style: Style = Style.default.withFg(.cyan),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn domainTag(k: RaplDomainKind) []const u8 {
        return switch (k) {
            .package => "PKG ",
            .cpu_core => "CORE",
            .gpu_soc => "GPU ",
            .dram => "DRAM",
            .peripheral => "PSYS",
        };
    }

    pub fn cappedCount(self: PowerDrawCard) usize {
        var count: usize = 0;
        for (self.domains) |d| {
            if (d.capped or (d.cap_mw > 0 and d.watts_mw >= d.cap_mw)) count += 1;
        }
        return count;
    }

    pub fn totalWattsWhole(self: PowerDrawCard) u32 {
        var total_mw: u32 = 0;
        for (self.domains) |d| {
            if (d.domain != .package) total_mw +|= d.watts_mw;
        }
        if (total_mw == 0) {
            for (self.domains) |d| total_mw +|= d.watts_mw;
        }
        return total_mw / 1000;
    }

    pub fn takeEnergyReset(self: *PowerDrawCard) ?usize {
        const req = self.reset_energy_requested;
        self.reset_energy_requested = null;
        return req;
    }

    pub fn handleKey(self: *PowerDrawCard, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('s', .{})) {
            self.show_spark = !self.show_spark;
            return true;
        }
        if (key.matches('c', .{})) {
            self.show_caps = !self.show_caps;
            return true;
        }
        const n = self.domains.len;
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
            self.reset_energy_requested = cur;
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *PowerDrawCard, event: MouseEvent, area: Rect) bool {
        const n = self.domains.len;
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
            if (next == cur) self.reset_energy_requested = cur;
            self.selected = next;
            return true;
        }
        return false;
    }

    pub fn render(self: PowerDrawCard, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.domains.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, n - 1);
        const ok_st = self.normal_success_style.over(self.style);
        const warn_st = self.near_cap_warning_style.over(self.style);
        const cap_st = self.capped_danger_style.over(self.style);
        const dom_st = self.domain_info_style.over(self.style);
        const caps = self.cappedCount();

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "{d}W ({d} PL1)",
                .{ self.totalWattsWhole(), caps },
                if (caps > 0) cap_st else ok_st,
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
            const d = self.domains[idx];
            const is_sel = (idx == sel) and self.focused;
            const y = body.y + r;

            _ = buf.setCell(
                body.x,
                y,
                if (is_sel) "◆" else " ",
                if (is_sel) self.selected_style.over(self.style) else self.style,
            );
            if (body.width <= 2) continue;

            const cap_max: u32 = @max(d.cap_mw, 1);
            const pct: usize = (@as(usize, @min(d.watts_mw, cap_max)) * 100) / @as(usize, cap_max);
            const p_st = if (d.capped or pct >= 95)
                cap_st
            else if (pct >= 75)
                warn_st
            else
                ok_st;

            var rem: Rect = .init(body.x + 2, y, body.width - 2, 1);

            if (self.show_spark and d.sparkline.len > 0) {
                rem = rows.rightFmt(rem, 6, " {s}", .{d.sparkline}, p_st, buf);
            }

            const whole_w: u32 = d.watts_mw / 1000;
            const tenths_w: u32 = (d.watts_mw % 1000) / 100;
            if (self.show_caps) {
                const cap_w: u32 = d.cap_mw / 1000;
                rem = rows.rightFmt(
                    rem,
                    6,
                    " {d}.{d}/{d}W{s}",
                    .{ whole_w, tenths_w, cap_w, if (d.capped) "!" else " " },
                    p_st,
                    buf,
                );
            } else {
                rem = rows.rightFmt(rem, 6, " {d}.{d}W", .{ whole_w, tenths_w }, p_st, buf);
            }

            rem = rows.left(rem, domainTag(d.domain), dom_st, buf);
            rem = rows.left(rem, " ", meta, buf);

            rows.cut(
                rem,
                d.name,
                if (is_sel) self.selected_style.over(self.style) else self.label_style.over(self.style),
                buf,
            );
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "power draw card aggregates wattage and toggles sparkline and caps" {
    var pdc: PowerDrawCard = .{
        .domains = &.{
            .{ .domain = .package, .name = "package-0", .watts_mw = 64200, .cap_mw = 65000, .sparkline = "░▒▓██", .capped = true },
            .{ .domain = .dram, .name = "dram-ddr5", .watts_mw = 6400, .cap_mw = 15000, .sparkline = "░░▒░░" },
        },
    };
    try testing.expectEqual(@as(usize, 1), pdc.cappedCount());
    try testing.expect(pdc.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), pdc.selected);
    try testing.expect(pdc.handleKey(.{ .code = .enter }));
    try testing.expectEqual(@as(?usize, 1), pdc.takeEnergyReset());
    try testing.expect(pdc.handleKey(.{ .code = .{ .char = 's' } }));
    try testing.expect(!pdc.show_spark);
    try testing.expect(pdc.handleKey(.{ .code = .{ .char = 'c' } }));
    try testing.expect(!pdc.show_caps);
    try testing.expect(pdc.handleMouse(.{ .col = 5, .row = 1, .button = .left, .action = .press }, .init(0, 0, 56, 5)));
    try testing.expectEqual(@as(usize, 0), pdc.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 5));
    defer buf.deinit();
    pdc.render(.init(0, 0, 56, 5), &buf);
    try expectRender(testing.allocator, 0, 0, pdc, "");
    try expectRender(testing.allocator, 1, 1, PowerDrawCard{}, "N");
}
