//! `GitopsSyncTree`: reconciled GitOps resource tree coloring `Synced`/`OutOfSync`
//! drift alongside `Healthy`/`Progressing`/`Degraded` runtime state.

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

pub const GitopsSyncState = enum {
    synced,
    out_of_sync,
    unknown,
};

pub const GitopsHealthState = enum {
    healthy,
    progressing,
    degraded,
};

pub const GitopsResourceNode = struct {
    kind: []const u8 = "Deploy",
    name: []const u8,
    depth: u8 = 0,
    sync: GitopsSyncState = .synced,
    health: GitopsHealthState = .healthy,
    revision: []const u8 = "HEAD",
};

pub const GitopsSyncTree = struct {
    app_name: []const u8 = "GitOps: bistro-prod",
    target_rev: []const u8 = "a4f91c2",
    nodes: []const GitopsResourceNode = &.{},
    selected: usize = 0,
    sync_requested: ?usize = null,
    show_health: bool = true,
    show_revisions: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No GitOps resources tracked",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    synced_success_style: Style = Style.default.withFg(.green),
    drift_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    degraded_danger_style: Style = Style.default.withFg(.red).withBold(),
    kind_info_style: Style = Style.default.withFg(.cyan),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn outOfSyncCount(self: GitopsSyncTree) usize {
        var count: usize = 0;
        for (self.nodes) |nd| {
            if (nd.sync != .synced) count += 1;
        }
        return count;
    }

    pub fn takeSyncRequest(self: *GitopsSyncTree) ?usize {
        const req = self.sync_requested;
        self.sync_requested = null;
        return req;
    }

    pub fn handleKey(self: *GitopsSyncTree, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('h', .{})) {
            self.show_health = !self.show_health;
            return true;
        }
        if (key.matches('r', .{})) {
            self.show_revisions = !self.show_revisions;
            return true;
        }
        const n = self.nodes.len;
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

    pub fn handleMouse(self: *GitopsSyncTree, event: MouseEvent, area: Rect) bool {
        const n = self.nodes.len;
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

    pub fn render(self: GitopsSyncTree, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.nodes.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, n - 1);
        const ok_st = self.synced_success_style.over(self.style);
        const drf_st = self.drift_warning_style.over(self.style);
        const bad_st = self.degraded_danger_style.over(self.style);
        const knd_st = self.kind_info_style.over(self.style);
        const drifted = self.outOfSyncCount();

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "@{s} · {d} drift",
                .{ self.target_rev, drifted },
                if (drifted > 0) drf_st else ok_st,
                buf,
            );
            rows.cut(hdr, self.app_name, self.header_style.over(self.style), buf);
        }

        const body = rows.below(area, @intFromBool(has_hdr));
        if (body.isEmpty()) return;

        const vis: usize = body.height;
        const top: usize = if (sel >= vis) sel - vis + 1 else 0;

        var r: u16 = 0;
        while (r < body.height and top + r < n) : (r += 1) {
            const idx = top + r;
            const nd = self.nodes[idx];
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
            if (self.show_health) {
                const h_txt = switch (nd.health) {
                    .healthy => " ✓OK",
                    .progressing => " ~PRG",
                    .degraded => " ✕BAD",
                };
                const h_st = switch (nd.health) {
                    .healthy => ok_st,
                    .progressing => drf_st,
                    .degraded => bad_st,
                };
                rem = rows.right(rem, h_txt, 6, h_st, buf);
            }
            if (self.show_revisions) {
                rem = rows.rightFmt(rem, 6, " @{s}", .{nd.revision}, meta, buf);
            }

            const s_txt = switch (nd.sync) {
                .synced => "[✓SYNC] ",
                .out_of_sync => "[!DRFT] ",
                .unknown => "[?UNKN] ",
            };
            const s_st = switch (nd.sync) {
                .synced => ok_st,
                .out_of_sync => drf_st,
                .unknown => meta,
            };
            rem = rows.left(rem, s_txt, s_st, buf);

            const indent_depth: u8 = @min(nd.depth, 3);
            if (indent_depth > 0) {
                var d: u8 = 0;
                while (d < indent_depth) : (d += 1) {
                    rem = rows.left(rem, if (d + 1 == indent_depth) "├─" else "│ ", meta, buf);
                }
            }
            rem = rows.left(rem, nd.kind, knd_st, buf);
            rem = rows.left(rem, "/", meta, buf);
            rows.cut(
                rem,
                nd.name,
                if (is_sel) self.selected_style.over(self.style) else self.label_style.over(self.style),
                buf,
            );
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "gitops sync tree counts drift and triggers selective sync" {
    var gt: GitopsSyncTree = .{
        .app_name = "GitOps: bistro-prod",
        .nodes = &.{
            .{ .kind = "App", .name = "bistro-order", .depth = 0, .sync = .out_of_sync, .health = .progressing, .revision = "a4f91c2" },
            .{ .kind = "Deploy", .name = "order-api", .depth = 1, .sync = .synced, .health = .healthy, .revision = "a4f91c2" },
        },
    };
    try testing.expectEqual(@as(usize, 1), gt.outOfSyncCount());
    try testing.expect(gt.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), gt.selected);
    try testing.expect(gt.handleKey(.{ .code = .{ .char = 's' } }));
    try testing.expectEqual(@as(?usize, 1), gt.takeSyncRequest());
    try testing.expect(gt.handleKey(.{ .code = .{ .char = 'h' } }));
    try testing.expect(!gt.show_health);
    try testing.expect(gt.handleKey(.{ .code = .{ .char = 'r' } }));
    try testing.expect(!gt.show_revisions);
    try testing.expect(gt.handleMouse(.{ .col = 5, .row = 1, .button = .left, .action = .press }, .init(0, 0, 56, 5)));
    try testing.expectEqual(@as(usize, 0), gt.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 5));
    defer buf.deinit();
    gt.render(.init(0, 0, 56, 5), &buf);
    try expectRender(testing.allocator, 0, 0, gt, "");
    try expectRender(testing.allocator, 1, 1, GitopsSyncTree{}, "N");
}
