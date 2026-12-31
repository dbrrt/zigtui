//! `TablePartitions`: range/list/hash child partitions tree showing boundary
//! expressions, row counts, byte sizes, and attached/detaching status.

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

pub const PartitionAttachState = enum {
    attached,
    default_bucket,
    detaching,
};

pub const ChildPartitionRow = struct {
    child_name: []const u8,
    bound_expr: []const u8,
    rows_label: []const u8 = "1.2M",
    size_label: []const u8 = "640MB",
    state: PartitionAttachState = .attached,
};

pub const TablePartitions = struct {
    parent_table: []const u8 = "Partitions: orders (RANGE created_at)",
    partitions: []const ChildPartitionRow = &.{},
    selected: usize = 0,
    detach_requested: ?usize = null,
    show_bounds: bool = true,
    show_row_counts: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No child partitions attached",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    attached_success_style: Style = Style.default.withFg(.green),
    default_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    detaching_danger_style: Style = Style.default.withFg(.red).withBold(),
    bound_info_style: Style = Style.default.withFg(.cyan),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn detachingCount(self: TablePartitions) usize {
        var count: usize = 0;
        for (self.partitions) |pt| {
            if (pt.state == .detaching) count += 1;
        }
        return count;
    }

    pub fn takeDetach(self: *TablePartitions) ?usize {
        const d = self.detach_requested;
        self.detach_requested = null;
        return d;
    }

    pub fn handleKey(self: *TablePartitions, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('b', .{})) {
            self.show_bounds = !self.show_bounds;
            return true;
        }
        if (key.matches('r', .{})) {
            self.show_row_counts = !self.show_row_counts;
            return true;
        }
        const n = self.partitions.len;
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
            self.detach_requested = cur;
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *TablePartitions, event: MouseEvent, area: Rect) bool {
        const n = self.partitions.len;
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
            if (next == cur) self.detach_requested = cur;
            self.selected = next;
            return true;
        }
        return false;
    }

    pub fn render(self: TablePartitions, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.partitions.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, n - 1);
        const att_st = self.attached_success_style.over(self.style);
        const def_st = self.default_warning_style.over(self.style);
        const det_st = self.detaching_danger_style.over(self.style);
        const bnd_st = self.bound_info_style.over(self.style);

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(hdr, 6, "{d} children", .{n}, bnd_st, buf);
            rows.cut(hdr, self.parent_table, self.header_style.over(self.style), buf);
        }

        const body = rows.below(area, @intFromBool(has_hdr));
        if (body.isEmpty()) return;

        const vis: usize = body.height;
        const top: usize = if (sel >= vis) sel - vis + 1 else 0;

        var r: u16 = 0;
        while (r < body.height and top + r < n) : (r += 1) {
            const idx = top + r;
            const pt = self.partitions[idx];
            const is_sel = (idx == sel) and self.focused;
            const y = body.y + r;

            _ = buf.setCell(
                body.x,
                y,
                if (is_sel) "◆" else " ",
                if (is_sel) self.selected_style.over(self.style) else self.style,
            );
            if (body.width <= 2) continue;

            const s_st = switch (pt.state) {
                .attached => att_st,
                .default_bucket => def_st,
                .detaching => det_st,
            };

            var rem: Rect = .init(body.x + 2, y, body.width - 2, 1);
            rem = rows.rightFmt(rem, 6, " {s}", .{pt.size_label}, s_st, buf);
            if (self.show_row_counts) {
                rem = rows.rightFmt(rem, 6, " {s}r", .{pt.rows_label}, meta, buf);
            }
            if (self.show_bounds) {
                rem = rows.rightFmt(rem, 6, " [{s}]", .{pt.bound_expr}, bnd_st, buf);
            }

            rem = rows.left(rem, if (idx + 1 == n) "└─ " else "├─ ", meta, buf);
            if (pt.state == .detaching) {
                rem = rows.left(rem, "[~DET] ", det_st, buf);
            } else if (pt.state == .default_bucket) {
                rem = rows.left(rem, "[*DEF] ", def_st, buf);
            }
            rows.cut(
                rem,
                pt.child_name,
                if (is_sel) self.selected_style.over(self.style) else self.label_style.over(self.style),
                buf,
            );
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "table partitions counts detaching children and toggles bounds and row counts" {
    var tp: TablePartitions = .{
        .partitions = &.{
            .{ .child_name = "orders_2026_04", .bound_expr = "2026-04", .rows_label = "4.8M", .size_label = "2.1GB", .state = .attached },
            .{ .child_name = "orders_2025_10", .bound_expr = "2025-10", .rows_label = "3.1M", .size_label = "1.4GB", .state = .detaching },
        },
    };
    try testing.expectEqual(@as(usize, 1), tp.detachingCount());
    try testing.expect(tp.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), tp.selected);
    try testing.expect(tp.handleKey(.{ .code = .enter }));
    try testing.expectEqual(@as(?usize, 1), tp.takeDetach());
    try testing.expect(tp.handleKey(.{ .code = .{ .char = 'b' } }));
    try testing.expect(!tp.show_bounds);
    try testing.expect(tp.handleKey(.{ .code = .{ .char = 'r' } }));
    try testing.expect(!tp.show_row_counts);
    try testing.expect(tp.handleMouse(.{ .col = 5, .row = 1, .button = .left, .action = .press }, .init(0, 0, 56, 5)));
    try testing.expectEqual(@as(usize, 0), tp.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 5));
    defer buf.deinit();
    tp.render(.init(0, 0, 56, 5), &buf);
    try expectRender(testing.allocator, 0, 0, tp, "");
    try expectRender(testing.allocator, 1, 1, TablePartitions{}, "N");
}
