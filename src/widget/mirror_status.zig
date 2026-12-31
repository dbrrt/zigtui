//! `MirrorStatus`: upstream and downstream Git remotes table tracking
//! push/fetch URLs, last sync age, and ref divergence.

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

pub const MirrorRole = enum {
    upstream,
    downstream,
    backup,
};

pub const MirrorRemoteRow = struct {
    name: []const u8,
    url: []const u8 = "",
    role: MirrorRole = .upstream,
    sync_age_mins: u32 = 0,
    ahead: u16 = 0,
    behind: u16 = 0,
};

pub const MirrorStatus = struct {
    title: []const u8 = "Repository Mirrors",
    remotes: []const MirrorRemoteRow = &.{},
    selected: usize = 0,
    sync_requested: ?usize = null,
    show_urls: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No Git remotes configured",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    synced_success_style: Style = Style.default.withFg(.green).withBold(),
    drift_warning_style: Style = Style.default.withFg(.yellow),
    stale_danger_style: Style = Style.default.withFg(.red).withBold(),
    role_info_style: Style = Style.default.withFg(.cyan),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn roleTag(r: MirrorRole) []const u8 {
        return switch (r) {
            .upstream => "[UP] ",
            .downstream => "[DN] ",
            .backup => "[BK] ",
        };
    }

    pub fn divergedCount(self: MirrorStatus) usize {
        var count: usize = 0;
        for (self.remotes) |rm| {
            if (rm.ahead > 0 or rm.behind > 0) count += 1;
        }
        return count;
    }

    pub fn takeSync(self: *MirrorStatus) ?usize {
        const s = self.sync_requested;
        self.sync_requested = null;
        return s;
    }

    pub fn handleKey(self: *MirrorStatus, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('u', .{})) {
            self.show_urls = !self.show_urls;
            return true;
        }
        const n = self.remotes.len;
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
        if (key.is(.enter) or key.matches('s', .{})) {
            self.sync_requested = cur;
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *MirrorStatus, event: MouseEvent, area: Rect) bool {
        const n = self.remotes.len;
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
            if (next == cur) self.sync_requested = cur;
            self.selected = next;
            return true;
        }
        return false;
    }

    pub fn render(self: MirrorStatus, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.remotes.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, n - 1);
        const syn_st = self.synced_success_style.over(self.style);
        const drf_st = self.drift_warning_style.over(self.style);
        const stl_st = self.stale_danger_style.over(self.style);
        const rol_st = self.role_info_style.over(self.style);
        const div = self.divergedCount();

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "{d} synced / {d} remotes",
                .{ n - div, n },
                if (div > 0) drf_st else syn_st,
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
            const rm = self.remotes[idx];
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
            const div_st = if (rm.behind > 10) stl_st else if (rm.ahead > 0 or rm.behind > 0) drf_st else syn_st;
            rem = rows.rightFmt(rem, 4, " +{d}/-{d}", .{ rm.ahead, rm.behind }, div_st, buf);
            rem = rows.rightFmt(
                rem,
                4,
                " {d}m",
                .{rm.sync_age_mins},
                if (rm.sync_age_mins >= 60) stl_st else meta,
                buf,
            );

            rem = rows.left(rem, roleTag(rm.role), rol_st, buf);
            var nbuf: [24]u8 = undefined;
            const ntxt = std.fmt.bufPrint(&nbuf, "{s:<9} ", .{rm.name}) catch rm.name;
            rem = rows.left(
                rem,
                ntxt,
                if (is_sel) self.selected_style.over(self.style) else self.label_style.over(self.style),
                buf,
            );

            if (self.show_urls and rm.url.len > 0) {
                rows.cut(rem, rm.url, meta, buf);
            }
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "mirror status counts diverged remotes and requests sync" {
    var ms: MirrorStatus = .{
        .remotes = &.{
            .{ .name = "origin", .url = "git@bistro.dev:core.git", .role = .upstream, .sync_age_mins = 2 },
            .{ .name = "eu-edge", .url = "git@paris.bistro.dev:core.git", .role = .downstream, .sync_age_mins = 14, .behind = 3 },
        },
    };
    try testing.expectEqual(@as(usize, 1), ms.divergedCount());
    try testing.expect(ms.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), ms.selected);
    try testing.expect(ms.handleKey(.{ .code = .{ .char = 's' } }));
    try testing.expectEqual(@as(?usize, 1), ms.takeSync());
    try testing.expect(ms.handleKey(.{ .code = .{ .char = 'u' } }));
    try testing.expect(!ms.show_urls);
    try testing.expect(ms.handleMouse(.{ .col = 6, .row = 1, .button = .left, .action = .press }, .init(0, 0, 56, 5)));
    try testing.expectEqual(@as(usize, 0), ms.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 5));
    defer buf.deinit();
    ms.render(.init(0, 0, 56, 5), &buf);
    try expectRender(testing.allocator, 0, 0, ms, "");
    try expectRender(testing.allocator, 1, 1, MirrorStatus{}, "N");
}
