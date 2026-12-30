//! `GpuMeter`: accelerator cards with compute utilization bar, VRAM footprint,
//! core temperature, and optional power draw.

const std = @import("std");
const buffer_mod = @import("../buffer.zig");
const format = @import("../format.zig");
const geometry = @import("../geometry.zig");
const rows = @import("../rows.zig");
const style_mod = @import("../style.zig");

const Buffer = buffer_mod.Buffer;
const Rect = geometry.Rect;
const Style = style_mod.Style;

pub const GpuDevice = struct {
    name: []const u8,
    /// Compute utilization from `0` to `1`.
    utilization: f64 = 0,
    vram_used: u64 = 0,
    vram_total: u64 = 0,
    temp_c: u16 = 0,
    watts: u16 = 0,
};

pub const GpuMeter = struct {
    devices: []const GpuDevice = &.{},
    show_power: bool = true,
    style: Style = .{},
    compute_style: Style = Style.default.withFg(.green),
    vram_style: Style = Style.default.withFg(.cyan),
    hot_style: Style = Style.default.withFg(.red).withBold(),
    track_style: Style = Style.default.withDim(),
    meta_style: Style = Style.default.withDim(),

    fn clean(v: f64) f64 {
        return if (std.math.isFinite(v)) std.math.clamp(v, 0, 1) else 0;
    }

    pub fn render(self: GpuMeter, area: Rect, buf: *Buffer) void {
        if (area.isEmpty() or self.devices.len == 0) return;
        buf.fill(area, " ", self.style);
        const names = rows.widest(self.devices, "name", area.width / 4);
        const track = self.track_style.over(self.style);
        const meta = self.meta_style.over(self.style);

        for (self.devices[0..@min(self.devices.len, area.height)], 0..) |dev, i| {
            const util = clean(dev.utilization);
            const hot = dev.temp_c >= 80 or util >= 0.95;
            const comp_st = (if (hot) self.hot_style else self.compute_style).over(self.style);

            var rest = rows.column(rows.rowRect(area, i), dev.name, names, self.style, buf);
            if (self.show_power and dev.watts > 0) {
                rest = rows.rightFmt(rest, 8, "{d}W", .{dev.watts}, meta, buf);
            }
            if (dev.temp_c > 0) {
                const temp_st = if (dev.temp_c >= 80) self.hot_style.over(self.style) else meta;
                rest = rows.rightFmt(rest, 8, "{d}°C", .{dev.temp_c}, temp_st, buf);
            }
            if (dev.vram_total > 0) {
                var u_buf: [32]u8 = undefined;
                var t_buf: [32]u8 = undefined;
                rest = rows.rightFmt(
                    rest,
                    8,
                    "{s}/{s}",
                    .{ format.size(dev.vram_used, &u_buf), format.size(dev.vram_total, &t_buf) },
                    self.vram_style.over(self.style),
                    buf,
                );
            }
            var pct_buf: [16]u8 = undefined;
            const pct_str = std.fmt.bufPrint(&pct_buf, "{d:.0}%", .{util * 100}) catch "";
            rest = rows.number(rest, pct_str, 4, comp_st, buf);
            if (!rest.isEmpty()) rows.bar(rest, util, comp_st, track, buf);
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "gpu utilization bars, vram ratios and temperatures" {
    const meter: GpuMeter = .{ .devices = &.{
        .{ .name = "gpu0", .utilization = 0.75, .vram_used = 18 * 1024 * 1024 * 1024, .vram_total = 24 * 1024 * 1024 * 1024, .temp_c = 72, .watts = 210 },
        .{ .name = "gpu1", .utilization = 0.25, .vram_used = 12 * 1024 * 1024 * 1024, .vram_total = 24 * 1024 * 1024 * 1024, .temp_c = 84, .watts = 115 },
    } };
    try expectRender(testing.allocator, 50, 2, meter,
        \\gpu0  75% ━━━━━━━━━━━━──── 18 GiB/24 GiB 72°C 210W
        \\gpu1  25% ━━━━──────────── 12 GiB/24 GiB 84°C 115W
    );
    try expectRender(testing.allocator, 0, 0, meter, "");
    try expectRender(testing.allocator, 1, 1, meter, "");
}
