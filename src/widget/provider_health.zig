//! `ProviderHealth`: multi-provider API status matrix (`Anthropic`, `OpenAI`,
//! `Bedrock`, `Local`) displaying operational state, error rate, and RPM.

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

pub const ProviderStatus = enum {
    operational,
    degraded,
    outage,
};

pub const ProviderRow = struct {
    name: []const u8,
    status: ProviderStatus = .operational,
    error_rate_pct: f64 = 0.0,
    rpm: u32 = 0,
    p95_ms: u32 = 0,
};

pub const ProviderHealth = struct {
    title: []const u8 = "Provider Health Matrix",
    providers: []const ProviderRow = &.{},
    selected: usize = 0,
    show_header: bool = true,
    empty_text: []const u8 = "No inference providers",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    up_success_style: Style = Style.default.withFg(.green).withBold(),
    deg_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    down_danger_style: Style = Style.default.withFg(.red).withBold(),
    rpm_info_style: Style = Style.default.withFg(.cyan),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    fn cleanPct(v: f64) f64 {
        return if (std.math.isFinite(v)) std.math.clamp(v, 0.0, 100.0) else 0.0;
    }

    pub fn operationalCount(self: ProviderHealth) usize {
        var count: usize = 0;
        for (self.providers) |p| {
            if (p.status == .operational) count += 1;
        }
        return count;
    }

    pub fn totalRpm(self: ProviderHealth) u64 {
        var sum: u64 = 0;
        for (self.providers) |p| sum += p.rpm;
        return sum;
    }

    pub fn statusBadge(s: ProviderStatus) []const u8 {
        return switch (s) {
            .operational => "[✓ UP  ]",
            .degraded => "[~ DEG ]",
            .outage => "[✕ DOWN]",
        };
    }

    pub fn handleKey(self: *ProviderHealth, key: Key) bool {
        const n = self.providers.len;
        if (!self.focused or n == 0) return false;
        const cur: usize = @min(self.selected, n - 1);
        if (key.is(.up) or key.matches('k', .{})) {
            self.selected = cur -| 1;
            return true;
        }
        if (key.is(.down) or key.matches('j', .{})) {
            self.selected = @min(cur + 1, n - 1);
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *ProviderHealth, event: MouseEvent, area: Rect) bool {
        const n = self.providers.len;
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
            self.selected = @min(top + (event.row - body.y), n - 1);
            return true;
        }
        return false;
    }

    pub fn render(self: ProviderHealth, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.providers.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, n - 1);
        const up_n = self.operationalCount();
        const up_st = self.up_success_style.over(self.style);
        const deg_st = self.deg_warning_style.over(self.style);
        const dn_st = self.down_danger_style.over(self.style);
        const rpm_st = self.rpm_info_style.over(self.style);

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "{d}/{d} up  {d} RPM",
                .{ up_n, n, self.totalRpm() },
                if (up_n == n) up_st else if (up_n > 0) deg_st else dn_st,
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
            const pr = self.providers[idx];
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
            const err_pct = cleanPct(pr.error_rate_pct);
            var ebuf: [16]u8 = undefined;

            rem = rows.rightFmt(rem, 4, " {d:>4}ms", .{pr.p95_ms}, meta, buf);
            rem = rows.rightFmt(rem, 4, " {d:>4}rpm", .{pr.rpm}, rpm_st, buf);
            rem = rows.rightFmt(
                rem,
                4,
                " err:{s}%",
                .{format.compact(err_pct, &ebuf)},
                if (err_pct >= 5.0) dn_st else if (err_pct >= 1.0) deg_st else meta,
                buf,
            );

            const st_style = switch (pr.status) {
                .operational => up_st,
                .degraded => deg_st,
                .outage => dn_st,
            };
            var sbuf: [16]u8 = undefined;
            const stxt = std.fmt.bufPrint(&sbuf, "{s} ", .{statusBadge(pr.status)}) catch "";
            rem = rows.left(rem, stxt, st_style, buf);

            rows.cut(
                rem,
                pr.name,
                if (is_sel) self.selected_style.over(self.style) else self.label_style.over(self.style),
                buf,
            );
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "provider health counts operational backends and aggregates rpm" {
    var ph: ProviderHealth = .{
        .title = "Provider Health",
        .providers = &.{
            .{ .name = "Anthropic", .status = .operational, .error_rate_pct = 0.2, .rpm = 840, .p95_ms = 620 },
            .{ .name = "OpenAI", .status = .degraded, .error_rate_pct = 3.4, .rpm = 510, .p95_ms = 1480 },
            .{ .name = "Local vLLM", .status = .operational, .error_rate_pct = 0.0, .rpm = 1220, .p95_ms = 210 },
        },
    };
    try testing.expectEqual(@as(usize, 2), ph.operationalCount());
    try testing.expectEqual(@as(u64, 2570), ph.totalRpm());
    try testing.expect(ph.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), ph.selected);
    try testing.expect(ph.handleMouse(.{ .col = 8, .row = 3, .button = .left, .action = .press }, .init(0, 0, 56, 5)));
    try testing.expectEqual(@as(usize, 2), ph.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 5));
    defer buf.deinit();
    ph.render(.init(0, 0, 56, 5), &buf);
    try expectRender(testing.allocator, 0, 0, ph, "");
    try expectRender(testing.allocator, 1, 1, ProviderHealth{}, "N");
}
