//! `ShardAllocationGrid`: search/NoSQL index shards-by-nodes matrix coloring
//! primary (`[P]`), replica (`[R]`), relocating (`[~]`), and unassigned (`[!]`).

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

pub const ShardPlacementKind = enum {
    none,
    primary,
    replica,
    relocating,
    unassigned,
};

pub const NodeShardRow = struct {
    node_label: []const u8,
    disk_pct: u8 = 54,
    cells: []const ShardPlacementKind = &.{},
};

pub const ShardAllocationGrid = struct {
    index_title: []const u8 = "Shards: recipes-search-v4",
    unassigned_count: u16 = 0,
    nodes: []const NodeShardRow = &.{},
    selected: usize = 0,
    reroute_requested: ?usize = null,
    show_disk_pct: bool = true,
    show_counts: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No search nodes in cluster",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    primary_success_style: Style = Style.default.withFg(.green).withBold(),
    replica_info_style: Style = Style.default.withFg(.cyan),
    relocating_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    unassigned_danger_style: Style = Style.default.withFg(.red).withBold(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn relocatingCount(self: ShardAllocationGrid) usize {
        var count: usize = 0;
        for (self.nodes) |nd| {
            for (nd.cells) |cl| {
                if (cl == .relocating) count += 1;
            }
        }
        return count;
    }

    pub fn takeReroute(self: *ShardAllocationGrid) ?usize {
        const r = self.reroute_requested;
        self.reroute_requested = null;
        return r;
    }

    pub fn handleKey(self: *ShardAllocationGrid, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('d', .{})) {
            self.show_disk_pct = !self.show_disk_pct;
            return true;
        }
        if (key.matches('c', .{})) {
            self.show_counts = !self.show_counts;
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
        if (key.is(.enter)) {
            self.reroute_requested = cur;
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *ShardAllocationGrid, event: MouseEvent, area: Rect) bool {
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
            if (next == cur) self.reroute_requested = cur;
            self.selected = next;
            return true;
        }
        return false;
    }

    pub fn render(self: ShardAllocationGrid, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.nodes.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, n - 1);
        const prm_st = self.primary_success_style.over(self.style);
        const rep_st = self.replica_info_style.over(self.style);
        const rel_st = self.relocating_warning_style.over(self.style);
        const una_st = self.unassigned_danger_style.over(self.style);
        const rels = self.relocatingCount();

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "{d} reloc · {d} unassgn",
                .{ rels, self.unassigned_count },
                if (self.unassigned_count > 0) una_st else if (rels > 0) rel_st else prm_st,
                buf,
            );
            rows.cut(hdr, self.index_title, self.header_style.over(self.style), buf);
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

            var p_cnt: usize = 0;
            var r_cnt: usize = 0;
            for (nd.cells) |cl| {
                if (cl == .primary) p_cnt += 1 else if (cl == .replica) r_cnt += 1;
            }

            var rem: Rect = .init(body.x + 2, y, body.width - 2, 1);
            if (self.show_disk_pct) {
                const disk = std.math.clamp(nd.disk_pct, 0, 100);
                rem = rows.rightFmt(
                    rem,
                    6,
                    " dsk:{d}%",
                    .{disk},
                    if (disk >= 85) una_st else meta,
                    buf,
                );
            }
            if (self.show_counts) {
                rem = rows.rightFmt(rem, 6, " {d}P/{d}R", .{ p_cnt, r_cnt }, meta, buf);
            }

            var ci: usize = 0;
            while (ci < nd.cells.len and rem.width > 12) : (ci += 1) {
                const cl = nd.cells[ci];
                const tok = switch (cl) {
                    .none => "[.] ",
                    .primary => "[P] ",
                    .replica => "[R] ",
                    .relocating => "[~] ",
                    .unassigned => "[!] ",
                };
                const st = switch (cl) {
                    .none => meta,
                    .primary => prm_st,
                    .replica => rep_st,
                    .relocating => rel_st,
                    .unassigned => una_st,
                };
                rem = rows.left(rem, tok, st, buf);
            }

            rows.cut(
                rem,
                nd.node_label,
                if (is_sel) self.selected_style.over(self.style) else self.label_style.over(self.style),
                buf,
            );
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "shard allocation grid counts relocating shards and requests reroute" {
    var sg: ShardAllocationGrid = .{
        .unassigned_count = 1,
        .nodes = &.{
            .{ .node_label = "es-data-01", .disk_pct = 62, .cells = &.{ .primary, .replica, .none, .relocating } },
            .{ .node_label = "es-data-02", .disk_pct = 88, .cells = &.{ .replica, .primary, .unassigned, .none } },
        },
    };
    try testing.expectEqual(@as(usize, 1), sg.relocatingCount());
    try testing.expect(sg.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), sg.selected);
    try testing.expect(sg.handleKey(.{ .code = .enter }));
    try testing.expectEqual(@as(?usize, 1), sg.takeReroute());
    try testing.expect(sg.handleKey(.{ .code = .{ .char = 'd' } }));
    try testing.expect(!sg.show_disk_pct);
    try testing.expect(sg.handleKey(.{ .code = .{ .char = 'c' } }));
    try testing.expect(!sg.show_counts);
    try testing.expect(sg.handleMouse(.{ .col = 5, .row = 1, .button = .left, .action = .press }, .init(0, 0, 56, 5)));
    try testing.expectEqual(@as(usize, 0), sg.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 5));
    defer buf.deinit();
    sg.render(.init(0, 0, 56, 5), &buf);
    try expectRender(testing.allocator, 0, 0, sg, "");
    try expectRender(testing.allocator, 1, 1, ShardAllocationGrid{}, "N");
}
