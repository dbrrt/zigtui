//! `FuzzDashboard`: fuzzer campaign table showing executions per second, edge
//! coverage bars, corpus counts, and unique crash counters.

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

pub const FuzzTarget = struct {
    name: []const u8,
    execs_per_sec: u64 = 0,
    coverage_pct: f64 = 0,
    corpus: u32 = 0,
    crashes: u32 = 0,
    running: bool = true,
};

pub const FuzzDashboard = struct {
    targets: []const FuzzTarget = &.{},
    show_header: bool = true,
    show_corpus: bool = true,
    selected: usize = 0,
    offset: usize = 0,
    toggle_requested: ?usize = null,
    empty_text: []const u8 = "No fuzz targets",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    cov_accent_style: Style = Style.default.withFg(.cyan),
    clean_success_style: Style = Style.default.withFg(.green),
    crash_danger_style: Style = Style.default.withFg(.red).withBold(),
    unfilled_style: Style = Style.default.withDim(),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    /// Target index whose run/pause toggle was requested with Space/Enter, once.
    pub fn takeToggle(self: *FuzzDashboard) ?usize {
        return rows.take(&self.toggle_requested);
    }

    fn bodyArea(self: FuzzDashboard, area: Rect) Rect {
        return rows.below(area, @intFromBool(self.show_header and area.height > 1));
    }

    /// Space/Enter requests pause or resume for the selected fuzz target.
    pub fn handleKey(self: *FuzzDashboard, key: Key, area: Rect) bool {
        if (!self.focused or self.targets.len == 0) return false;
        if (key.matches(' ', .{}) or key.is(.enter)) {
            self.toggle_requested = @min(self.selected, self.targets.len - 1);
            return true;
        }
        return rows.handleKey(self, key, self.targets.len, self.bodyArea(area).height);
    }

    pub fn handleMouse(self: *FuzzDashboard, event: MouseEvent, area: Rect) bool {
        const hit = rows.handleMouse(self, event, self.bodyArea(area), self.targets.len);
        if (hit == .row and event.clicks == 2) self.toggle_requested = hit.row;
        return hit != .none;
    }

    fn cleanPct(v: f64) f64 {
        return if (std.math.isFinite(v)) std.math.clamp(v, 0, 100) else 0;
    }

    pub fn render(self: FuzzDashboard, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        if (self.show_header and area.height > 1) {
            var total_execs: u64 = 0;
            var total_crashes: u64 = 0;
            for (self.targets) |t| {
                total_execs +|= @min(t.execs_per_sec, 1_000_000_000_000);
                total_crashes +|= t.crashes;
            }
            var e_buf: [32]u8 = undefined;
            const rate = format.compact(@floatFromInt(total_execs), &e_buf);
            var hdr = rows.rowRect(area, 0);
            const crash_st = if (total_crashes > 0) self.crash_danger_style.over(self.style) else meta;
            hdr = rows.rightFmt(hdr, 10, "{d} crashes", .{total_crashes}, crash_st, buf);
            hdr = rows.rightFmt(hdr, 8, "{s}/s", .{rate}, meta, buf);
            rows.cut(hdr, "fuzzers", self.header_style.over(self.style), buf);
        }

        const body = self.bodyArea(area);
        if (body.isEmpty()) return;
        if (self.targets.len == 0) {
            rows.cut(rows.rowRect(body, 0), self.empty_text, meta, buf);
            return;
        }

        const name_w = @max(@as(u16, 6), rows.widest(self.targets, "name", @min(@as(u16, 14), body.width / 3)));
        var it = rows.visible(self, self.targets.len, body);
        while (it.next()) |row| {
            const tgt = self.targets[row.index];
            const current = row.index == @min(self.selected, self.targets.len - 1);
            const base = rows.start(self, row.rect, current, buf);
            const row_meta = self.meta_style.over(base);
            const track = self.unfilled_style.over(base);

            const run_glyph: []const u8 = if (tgt.crashes > 0) "✗ " else if (tgt.running) "● " else "⏸ ";
            const run_st = if (tgt.crashes > 0)
                self.crash_danger_style.over(base)
            else if (tgt.running)
                self.clean_success_style.over(base)
            else
                row_meta;

            var rest = rows.left(row.rect, run_glyph, run_st, buf);
            rest = rows.column(rest, tgt.name, @min(name_w, rest.width), base, buf);

            if (tgt.crashes > 0) {
                rest = rows.rightFmt(rest, 6, "!{d}", .{@min(tgt.crashes, 9999)}, self.crash_danger_style.over(base), buf);
            } else {
                rest = rows.right(rest, "ok", 6, self.clean_success_style.over(base), buf);
            }

            if (self.show_corpus) {
                var c_buf: [32]u8 = undefined;
                rest = rows.rightFmt(rest, 8, "c:{s}", .{format.compact(@floatFromInt(tgt.corpus), &c_buf)}, row_meta, buf);
            }

            var r_buf: [32]u8 = undefined;
            const rate_s = format.compact(@floatFromInt(@min(tgt.execs_per_sec, 1_000_000_000_000)), &r_buf);
            rest = rows.rightFmt(rest, 6, "{s}/s", .{rate_s}, row_meta, buf);

            const pct = cleanPct(tgt.coverage_pct);
            rest = rows.rightFmt(rest, 4, "{d:.0}%", .{pct}, base, buf);
            if (!rest.isEmpty()) {
                buf.fill(rest, "·", track);
                const eighths: u32 = @as(u32, rest.width) * 8;
                const fill: u32 = @intFromFloat(@round((pct / 100.0) * @as(f64, @floatFromInt(eighths))));
                if (fill > 0) bars.draw(buf, rest, .right, 0, fill, self.cov_accent_style.over(base));
            }
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "fuzz dashboard renders coverage bars, exec rates, corpus and crash alerts" {
    var fz: FuzzDashboard = .{
        .targets = &.{
            .{ .name = "vt_parser", .execs_per_sec = 42_000, .coverage_pct = 75, .corpus = 810, .crashes = 0 },
            .{ .name = "qr_decode", .execs_per_sec = 11_000, .coverage_pct = 50, .corpus = 320, .crashes = 2 },
        },
    };
    try expectRender(
        testing.allocator,
        46,
        3,
        fz,
        \\fuzzers                        53k/s 2 crashes
        \\● vt_parser ███████████▎··· 75% 42k/s c:810 ok
        \\✗ qr_decode ███████▌······· 50% 11k/s c:320 !2
        ,
    );
    const area: Rect = .init(0, 0, 46, 3);
    try testing.expect(fz.handleKey(.{ .code = .{ .char = ' ' } }, area));
    try testing.expectEqual(@as(usize, 0), fz.takeToggle().?);
    try expectRender(testing.allocator, 0, 0, fz, "");
    try expectRender(testing.allocator, 1, 1, FuzzDashboard{}, "N");
}
