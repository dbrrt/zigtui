//! `EnvironmentMatrix`: services-by-environments (`dev`, `staging`, `eu-prod`,
//! `us-prod`) grid showing deployed version, age, and cross-region version skew.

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

pub const ServiceEnvRow = struct {
    service: []const u8,
    dev_ver: []const u8 = "v2.9",
    staging_ver: []const u8 = "v2.9",
    eu_prod_ver: []const u8 = "v2.8",
    us_prod_ver: []const u8 = "v2.8",
    prod_age: []const u8 = "4h",
};

pub const EnvironmentMatrix = struct {
    matrix_title: []const u8 = "Env Matrix: dev/stg/eu/us",
    services: []const ServiceEnvRow = &.{},
    selected: usize = 0,
    promote_requested: ?usize = null,
    show_ages: bool = true,
    show_skew_badge: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No services in environment matrix",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    aligned_success_style: Style = Style.default.withFg(.green),
    skew_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    env_info_style: Style = Style.default.withFg(.cyan),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn rowHasProdSkew(sv: ServiceEnvRow) bool {
        return !std.mem.eql(u8, sv.eu_prod_ver, sv.us_prod_ver);
    }

    pub fn prodSkewCount(self: EnvironmentMatrix) usize {
        var count: usize = 0;
        for (self.services) |sv| {
            if (rowHasProdSkew(sv)) count += 1;
        }
        return count;
    }

    pub fn takePromote(self: *EnvironmentMatrix) ?usize {
        const p = self.promote_requested;
        self.promote_requested = null;
        return p;
    }

    pub fn handleKey(self: *EnvironmentMatrix, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('a', .{})) {
            self.show_ages = !self.show_ages;
            return true;
        }
        if (key.matches('s', .{})) {
            self.show_skew_badge = !self.show_skew_badge;
            return true;
        }
        const n = self.services.len;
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
            self.promote_requested = cur;
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *EnvironmentMatrix, event: MouseEvent, area: Rect) bool {
        const n = self.services.len;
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
            if (next == cur) self.promote_requested = cur;
            self.selected = next;
            return true;
        }
        return false;
    }

    pub fn render(self: EnvironmentMatrix, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.services.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, n - 1);
        const ok_st = self.aligned_success_style.over(self.style);
        const skw_st = self.skew_warning_style.over(self.style);
        const env_st = self.env_info_style.over(self.style);
        const skews = self.prodSkewCount();

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "{d} svc · {d} skew",
                .{ n, skews },
                if (skews > 0) skw_st else ok_st,
                buf,
            );
            rows.cut(hdr, self.matrix_title, self.header_style.over(self.style), buf);
        }

        const body = rows.below(area, @intFromBool(has_hdr));
        if (body.isEmpty()) return;

        const vis: usize = body.height;
        const top: usize = if (sel >= vis) sel - vis + 1 else 0;

        var r: u16 = 0;
        while (r < body.height and top + r < n) : (r += 1) {
            const idx = top + r;
            const sv = self.services[idx];
            const is_sel = (idx == sel) and self.focused;
            const y = body.y + r;

            _ = buf.setCell(
                body.x,
                y,
                if (is_sel) "◆" else " ",
                if (is_sel) self.selected_style.over(self.style) else self.style,
            );
            if (body.width <= 2) continue;

            const prod_skew = rowHasProdSkew(sv);
            var rem: Rect = .init(body.x + 2, y, body.width - 2, 1);
            if (self.show_ages) {
                rem = rows.rightFmt(rem, 6, " ({s})", .{sv.prod_age}, meta, buf);
            }
            if (self.show_skew_badge) {
                rem = rows.right(
                    rem,
                    if (prod_skew) " [!SKEW]" else " [✓EVEN]",
                    6,
                    if (prod_skew) skw_st else ok_st,
                    buf,
                );
            }
            rem = rows.rightFmt(
                rem,
                6,
                " {s}│{s}│{s}│{s}",
                .{ sv.dev_ver, sv.staging_ver, sv.eu_prod_ver, sv.us_prod_ver },
                if (prod_skew) skw_st else env_st,
                buf,
            );
            rows.cut(
                rem,
                sv.service,
                if (is_sel) self.selected_style.over(self.style) else self.label_style.over(self.style),
                buf,
            );
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "environment matrix detects eu vs us prod skew and triggers promote" {
    var em: EnvironmentMatrix = .{
        .services = &.{
            .{ .service = "order-api", .dev_ver = "2.9", .staging_ver = "2.9", .eu_prod_ver = "2.9", .us_prod_ver = "2.8", .prod_age = "2h" },
            .{ .service = "kds-sync", .dev_ver = "1.4", .staging_ver = "1.4", .eu_prod_ver = "1.4", .us_prod_ver = "1.4", .prod_age = "3d" },
        },
    };
    try testing.expectEqual(@as(usize, 1), em.prodSkewCount());
    try testing.expect(em.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), em.selected);
    try testing.expect(em.handleKey(.{ .code = .enter }));
    try testing.expectEqual(@as(?usize, 1), em.takePromote());
    try testing.expect(em.handleKey(.{ .code = .{ .char = 'a' } }));
    try testing.expect(!em.show_ages);
    try testing.expect(em.handleKey(.{ .code = .{ .char = 's' } }));
    try testing.expect(!em.show_skew_badge);
    try testing.expect(em.handleMouse(.{ .col = 5, .row = 1, .button = .left, .action = .press }, .init(0, 0, 56, 5)));
    try testing.expectEqual(@as(usize, 0), em.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 5));
    defer buf.deinit();
    em.render(.init(0, 0, 56, 5), &buf);
    try expectRender(testing.allocator, 0, 0, em, "");
    try expectRender(testing.allocator, 1, 1, EnvironmentMatrix{}, "N");
}
