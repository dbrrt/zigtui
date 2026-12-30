//! `CostBreakdown`: cloud and service spend table comparing month-to-date cost
//! and forecast against budget with spike alerts.

const bars = @import("../bars.zig");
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

pub const ServiceCost = struct {
    service: []const u8,
    mtd_usd: f64 = 0,
    forecast_usd: f64 = 0,
    budget_usd: f64 = 0,
};

pub const CostBreakdown = struct {
    items: []const ServiceCost = &.{},
    show_header: bool = true,
    show_forecast: bool = true,
    selected: usize = 0,
    offset: usize = 0,
    picked: ?usize = null,
    empty_text: []const u8 = "No cost entries",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    ok_success_style: Style = Style.default.withFg(.green),
    near_warning_style: Style = Style.default.withFg(.yellow),
    over_danger_style: Style = Style.default.withFg(.red).withBold(),
    unfilled_style: Style = Style.default.withDim(),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    /// Service row picked with Enter or double-click, once.
    pub fn takePicked(self: *CostBreakdown) ?usize {
        return rows.take(&self.picked);
    }

    fn bodyArea(self: CostBreakdown, area: Rect) Rect {
        return rows.below(area, @intFromBool(self.show_header and area.height > 1));
    }

    pub fn handleKey(self: *CostBreakdown, key: Key, area: Rect) bool {
        return rows.pickKey(self, key, "picked", self.items.len, self.bodyArea(area).height);
    }

    pub fn handleMouse(self: *CostBreakdown, event: MouseEvent, area: Rect) bool {
        return rows.pickMouse(self, event, "picked", self.bodyArea(area), self.items.len);
    }

    fn cleanUsd(v: f64) f64 {
        return if (std.math.isFinite(v) and v > 0) @min(v, 1e11) else 0;
    }

    pub fn render(self: CostBreakdown, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        var total_mtd: f64 = 0;
        var total_budget: f64 = 0;
        for (self.items) |it| {
            total_mtd += cleanUsd(it.mtd_usd);
            total_budget += cleanUsd(it.budget_usd);
        }

        if (self.show_header and area.height > 1) {
            var m_buf: [32]u8 = undefined;
            var b_buf: [32]u8 = undefined;
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                8,
                "${s} / ${s}",
                .{ format.compact(total_mtd, &m_buf), format.compact(total_budget, &b_buf) },
                meta,
                buf,
            );
            rows.cut(hdr, "cost breakdown", self.header_style.over(self.style), buf);
        }

        const body = self.bodyArea(area);
        if (body.isEmpty()) return;
        if (self.items.len == 0) {
            rows.cut(rows.rowRect(body, 0), self.empty_text, meta, buf);
            return;
        }

        const svc_w = @max(@as(u16, 6), rows.widest(self.items, "service", @min(@as(u16, 14), body.width / 3)));
        var it = rows.visible(self, self.items.len, body);
        while (it.next()) |row| {
            const item = self.items[row.index];
            const current = row.index == @min(self.selected, self.items.len - 1);
            const base = rows.start(self, row.rect, current, buf);
            const row_meta = self.meta_style.over(base);
            const track = self.unfilled_style.over(base);

            const mtd = cleanUsd(item.mtd_usd);
            const fc = cleanUsd(item.forecast_usd);
            const bgt = cleanUsd(item.budget_usd);
            const over = bgt > 0 and (fc > bgt or mtd > bgt);
            const near = !over and bgt > 0 and (fc >= bgt * 0.85 or mtd >= bgt * 0.85);

            const flag: []const u8 = if (over) "! " else if (near) "~ " else "  ";
            const bar_st = if (over)
                self.over_danger_style.over(base)
            else if (near)
                self.near_warning_style.over(base)
            else
                self.ok_success_style.over(base);

            var rest = rows.left(row.rect, flag, bar_st, buf);
            rest = rows.column(rest, item.service, @min(svc_w, rest.width), base, buf);

            if (self.show_forecast and fc > 0) {
                var f_buf: [32]u8 = undefined;
                rest = rows.rightFmt(rest, 8, "→${s}", .{format.compact(fc, &f_buf)}, if (over) bar_st else row_meta, buf);
            }
            var m_buf: [32]u8 = undefined;
            rest = rows.rightFmt(rest, 6, "${s}", .{format.compact(mtd, &m_buf)}, base, buf);

            if (!rest.isEmpty() and bgt > 0) {
                buf.fill(rest, "·", track);
                const share = std.math.clamp(mtd / bgt, 0, 1);
                const eighths: u32 = @as(u32, rest.width) * 8;
                const fill: u32 = @intFromFloat(@round(share * @as(f64, @floatFromInt(eighths))));
                if (fill > 0) bars.draw(buf, rest, .right, 0, fill, bar_st);
            }
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "cost breakdown renders spend bars, forecasts and budget spike markers" {
    const cb: CostBreakdown = .{
        .focused = false,
        .items = &.{
            .{ .service = "orders-db", .mtd_usd = 400, .forecast_usd = 750, .budget_usd = 800 },
            .{ .service = "llm-eval", .mtd_usd = 600, .forecast_usd = 1100, .budget_usd = 800 },
        },
    };
    try expectRender(
        testing.allocator,
        42,
        3,
        cb,
        \\cost breakdown                 $1k / $1.6k
        \\~ orders-db █████████▌········· $400 →$750
        \\! llm-eval  █████████████▌···· $600 →$1.1k
        ,
    );
    try expectRender(testing.allocator, 0, 0, cb, "");
    try expectRender(testing.allocator, 1, 1, CostBreakdown{}, "N");
}
