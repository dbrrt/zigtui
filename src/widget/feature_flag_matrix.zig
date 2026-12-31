//! `FeatureFlagMatrix`: build-time package feature toggles and implied
//! sub-features mapped against enabled target profiles.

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

pub const PackageFeatureRow = struct {
    name: []const u8,
    implies: []const u8 = "",
    profiles: [4]bool = .{ false, false, false, false },
};

pub const FeatureFlagMatrix = struct {
    title: []const u8 = "Feature Flags",
    profile_names: [4][]const u8 = .{ "def", "min", "full", "bnch" },
    features: []const PackageFeatureRow = &.{},
    selected: usize = 0,
    toggle_requested: ?usize = null,
    show_implies: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No package features defined",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    on_success_style: Style = Style.default.withFg(.green).withBold(),
    off_muted_style: Style = Style.default.withDim(),
    implies_info_style: Style = Style.default.withFg(.cyan),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn defaultEnabledCount(self: FeatureFlagMatrix) usize {
        var count: usize = 0;
        for (self.features) |ft| {
            if (ft.profiles[0]) count += 1;
        }
        return count;
    }

    pub fn takeToggle(self: *FeatureFlagMatrix) ?usize {
        const t = self.toggle_requested;
        self.toggle_requested = null;
        return t;
    }

    pub fn handleKey(self: *FeatureFlagMatrix, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('i', .{})) {
            self.show_implies = !self.show_implies;
            return true;
        }
        const n = self.features.len;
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
        if (key.is(.enter) or key.matches(' ', .{})) {
            self.toggle_requested = cur;
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *FeatureFlagMatrix, event: MouseEvent, area: Rect) bool {
        const n = self.features.len;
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
            if (next == cur) self.toggle_requested = cur;
            self.selected = next;
            return true;
        }
        return false;
    }

    pub fn render(self: FeatureFlagMatrix, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.features.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, n - 1);
        const on_st = self.on_success_style.over(self.style);
        const off_st = self.off_muted_style.over(self.style);
        const imp_st = self.implies_info_style.over(self.style);

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "{s:<4} {s:<4} {s:<4} {s:<4} ({d} def)",
                .{
                    self.profile_names[0],
                    self.profile_names[1],
                    self.profile_names[2],
                    self.profile_names[3],
                    self.defaultEnabledCount(),
                },
                meta,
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
            const ft = self.features[idx];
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

            var p_idx: usize = 4;
            while (p_idx > 0) {
                p_idx -= 1;
                const enabled = ft.profiles[p_idx];
                rem = rows.right(
                    rem,
                    if (enabled) " [✓] " else " [·] ",
                    4,
                    if (enabled) on_st else off_st,
                    buf,
                );
            }

            rem = rows.left(
                rem,
                ft.name,
                if (is_sel) self.selected_style.over(self.style) else self.label_style.over(self.style),
                buf,
            );

            if (self.show_implies and ft.implies.len > 0) {
                var ibuf: [36]u8 = undefined;
                const itxt = std.fmt.bufPrint(&ibuf, " => {s}", .{ft.implies}) catch "";
                rows.cut(rem, itxt, imp_st, buf);
            }
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "feature flag matrix renders profile cells and toggles selected feature" {
    var fm: FeatureFlagMatrix = .{
        .features = &.{
            .{ .name = "simd-brix", .implies = "std-math", .profiles = .{ true, false, true, true } },
            .{ .name = "tls-saffron", .implies = "crypto", .profiles = .{ true, false, true, false } },
            .{ .name = "trace-roux", .profiles = .{ false, false, true, true } },
        },
    };
    try testing.expectEqual(@as(usize, 2), fm.defaultEnabledCount());
    try testing.expect(fm.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), fm.selected);
    try testing.expect(fm.handleKey(.{ .code = .enter }));
    try testing.expectEqual(@as(?usize, 1), fm.takeToggle());
    try testing.expect(fm.handleKey(.{ .code = .{ .char = 'i' } }));
    try testing.expect(!fm.show_implies);
    try testing.expect(fm.handleMouse(.{ .col = 6, .row = 3, .button = .left, .action = .press }, .init(0, 0, 56, 5)));
    try testing.expectEqual(@as(usize, 2), fm.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 5));
    defer buf.deinit();
    fm.render(.init(0, 0, 56, 5), &buf);
    try expectRender(testing.allocator, 0, 0, fm, "");
    try expectRender(testing.allocator, 1, 1, FeatureFlagMatrix{}, "N");
}
