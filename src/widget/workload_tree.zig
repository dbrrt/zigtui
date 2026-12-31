//! `WorkloadTree`: namespace -> deployment -> replicaset -> pod -> container
//! hierarchy with ready replica counts and restart badges.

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

pub const WorkloadKind = enum {
    namespace,
    deployment,
    replicaset,
    pod,
    container,
};

pub const WorkloadNodeRow = struct {
    name: []const u8,
    kind: WorkloadKind = .pod,
    ready_count: u16 = 1,
    desired_count: u16 = 1,
    restarts: u16 = 0,
};

pub const WorkloadTree = struct {
    cluster_name: []const u8 = "Workloads",
    items: []const WorkloadNodeRow = &.{},
    selected: usize = 0,
    inspect_requested: ?usize = null,
    show_restarts: bool = true,
    show_kind_tags: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No workloads in cluster",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    ready_success_style: Style = Style.default.withFg(.green).withBold(),
    partial_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    crash_danger_style: Style = Style.default.withFg(.red).withBold(),
    kind_info_style: Style = Style.default.withFg(.cyan),
    gutter_style: Style = Style.default.withDim(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn kindTag(k: WorkloadKind) []const u8 {
        return switch (k) {
            .namespace => "[ns]  ",
            .deployment => "[dep] ",
            .replicaset => "[rs]  ",
            .pod => "[pod] ",
            .container => "[ctr] ",
        };
    }

    pub fn kindDepth(k: WorkloadKind) u8 {
        return switch (k) {
            .namespace => 0,
            .deployment => 1,
            .replicaset => 2,
            .pod => 3,
            .container => 4,
        };
    }

    pub fn totalRestarts(self: WorkloadTree) u64 {
        var sum: u64 = 0;
        for (self.items) |it| sum +|= it.restarts;
        return sum;
    }

    pub fn takeInspect(self: *WorkloadTree) ?usize {
        const i = self.inspect_requested;
        self.inspect_requested = null;
        return i;
    }

    pub fn handleKey(self: *WorkloadTree, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('r', .{})) {
            self.show_restarts = !self.show_restarts;
            return true;
        }
        if (key.matches('g', .{})) {
            self.show_kind_tags = !self.show_kind_tags;
            return true;
        }
        const n = self.items.len;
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
            self.inspect_requested = cur;
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *WorkloadTree, event: MouseEvent, area: Rect) bool {
        const n = self.items.len;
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
            if (next == cur) self.inspect_requested = cur;
            self.selected = next;
            return true;
        }
        return false;
    }

    pub fn render(self: WorkloadTree, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.items.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, n - 1);
        const rdy_st = self.ready_success_style.over(self.style);
        const prt_st = self.partial_warning_style.over(self.style);
        const crs_st = self.crash_danger_style.over(self.style);
        const knd_st = self.kind_info_style.over(self.style);
        const gut_st = self.gutter_style.over(self.style);
        const rst_tot = self.totalRestarts();

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "{d} obj · {d} restarts",
                .{ n, rst_tot },
                if (rst_tot > 0) prt_st else rdy_st,
                buf,
            );
            rows.cut(hdr, self.cluster_name, self.header_style.over(self.style), buf);
        }

        const body = rows.below(area, @intFromBool(has_hdr));
        if (body.isEmpty()) return;

        const vis: usize = body.height;
        const top: usize = if (sel >= vis) sel - vis + 1 else 0;

        var r: u16 = 0;
        while (r < body.height and top + r < n) : (r += 1) {
            const idx = top + r;
            const it = self.items[idx];
            const is_sel = (idx == sel) and self.focused;
            const y = body.y + r;

            _ = buf.setCell(
                body.x,
                y,
                if (is_sel) "◆" else " ",
                if (is_sel) self.selected_style.over(self.style) else self.style,
            );
            if (body.width <= 2) continue;

            const healthy = it.ready_count >= it.desired_count and it.desired_count > 0;
            const r_st = if (it.ready_count == 0 and it.desired_count > 0)
                crs_st
            else if (!healthy)
                prt_st
            else
                rdy_st;

            var rem: Rect = .init(body.x + 2, y, body.width - 2, 1);
            if (self.show_restarts) {
                rem = rows.rightFmt(
                    rem,
                    6,
                    " [{d}r]",
                    .{it.restarts},
                    if (it.restarts > 0) crs_st else meta,
                    buf,
                );
            }
            rem = rows.rightFmt(rem, 6, " {d}/{d}", .{ it.ready_count, it.desired_count }, r_st, buf);

            const depth: u8 = @min(kindDepth(it.kind), 4);
            var di: u8 = 0;
            while (di < depth) : (di += 1) {
                rem = rows.left(rem, if (di + 1 == depth) "└─" else "  ", gut_st, buf);
            }
            if (depth > 0) rem = rows.left(rem, " ", gut_st, buf);

            if (self.show_kind_tags) {
                rem = rows.left(rem, kindTag(it.kind), knd_st, buf);
            }

            rows.cut(
                rem,
                it.name,
                if (is_sel) self.selected_style.over(self.style) else self.label_style.over(self.style),
                buf,
            );
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "workload tree sums restarts and toggles kind tags and restart badges" {
    var wt: WorkloadTree = .{
        .cluster_name = "Workloads: bistro-eu",
        .items = &.{
            .{ .name = "kitchen-ns", .kind = .namespace, .ready_count = 3, .desired_count = 4 },
            .{ .name = "order-api", .kind = .deployment, .ready_count = 3, .desired_count = 4, .restarts = 2 },
            .{ .name = "order-api-7f9", .kind = .pod, .ready_count = 0, .desired_count = 1, .restarts = 2 },
        },
    };
    try testing.expectEqual(@as(u64, 4), wt.totalRestarts());
    try testing.expect(wt.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), wt.selected);
    try testing.expect(wt.handleKey(.{ .code = .enter }));
    try testing.expectEqual(@as(?usize, 1), wt.takeInspect());
    try testing.expect(wt.handleKey(.{ .code = .{ .char = 'r' } }));
    try testing.expect(!wt.show_restarts);
    try testing.expect(wt.handleKey(.{ .code = .{ .char = 'g' } }));
    try testing.expect(!wt.show_kind_tags);
    try testing.expect(wt.handleMouse(.{ .col = 6, .row = 1, .button = .left, .action = .press }, .init(0, 0, 56, 5)));
    try testing.expectEqual(@as(usize, 0), wt.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 5));
    defer buf.deinit();
    wt.render(.init(0, 0, 56, 5), &buf);
    try expectRender(testing.allocator, 0, 0, wt, "");
    try expectRender(testing.allocator, 1, 1, WorkloadTree{}, "N");
}
