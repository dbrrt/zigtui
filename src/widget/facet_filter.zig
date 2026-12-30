//! `FacetFilter`: collapsible attribute groups with value counts and
//! multi-select checkboxes for faceted search sidebars.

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

pub const FacetItem = struct {
    label: []const u8,
    count: u32 = 0,
    checked: bool = false,
};

pub const FacetGroup = struct {
    name: []const u8,
    items: []const FacetItem = &.{},
};

pub const FacetFilter = struct {
    groups: []const FacetGroup = &.{},
    /// Optional caller-owned fold flags, one per group.
    folded: []bool = &.{},
    show_counts: bool = true,
    selected: usize = 0,
    offset: usize = 0,
    request: ?Request = null,
    empty_text: []const u8 = "No facets",
    focused: bool = true,
    style: Style = .{},
    heading_style: Style = Style.default.withBold(),
    checked_accent_style: Style = Style.default.withFg(.cyan).withBold(),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub const Request = union(enum) {
        toggle: struct { group: usize, item: usize },
        fold: usize,
    };

    /// Pending checkbox toggle or group fold request, once.
    pub fn takeRequest(self: *FacetFilter) ?Request {
        return rows.take(&self.request);
    }

    fn activateRow(self: *FacetFilter, row: usize, height: u16) bool {
        const place = rows.placeAt(self.groups, self.folded, row) orelse return false;
        if (place.item) |item| {
            self.request = .{ .toggle = .{ .group = place.group, .item = item } };
            return true;
        }
        _ = rows.fold(self, self.groups, self.folded, row, null, height);
        self.request = .{ .fold = place.group };
        return true;
    }

    /// Up/Down navigates headings and values; Space/Enter toggles or folds.
    pub fn handleKey(self: *FacetFilter, key: Key, area: Rect) bool {
        const total = rows.groupedTotal(self.groups, self.folded);
        if (!self.focused or total == 0) return false;
        const cur = @min(self.selected, total - 1);
        if (key.is(.enter) or key.matches(' ', .{})) {
            return self.activateRow(cur, area.height);
        }
        if (key.is(.left) or key.matches('h', .{})) {
            return rows.fold(self, self.groups, self.folded, cur, true, area.height);
        }
        if (key.is(.right) or key.matches('l', .{})) {
            return rows.fold(self, self.groups, self.folded, cur, false, area.height);
        }
        return rows.handleKey(self, key, total, area.height);
    }

    pub fn handleMouse(self: *FacetFilter, event: MouseEvent, area: Rect) bool {
        const total = rows.groupedTotal(self.groups, self.folded);
        const hit = rows.handleMouse(self, event, area, total);
        if (hit == .row) _ = self.activateRow(hit.row, area.height);
        return hit != .none;
    }

    pub fn render(self: FacetFilter, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const total = rows.groupedTotal(self.groups, self.folded);
        if (total == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, self.meta_style.over(self.style), buf);
            return;
        }

        var it = rows.visible(self, total, area);
        while (it.next()) |row| {
            const place = rows.placeAt(self.groups, self.folded, row.index) orelse continue;
            const grp = self.groups[place.group];
            const current = row.index == @min(self.selected, total - 1);
            const base = rows.start(self, row.rect, current, buf);
            const meta = self.meta_style.over(base);

            if (place.item) |item_idx| {
                const item = grp.items[item_idx];
                const box: []const u8 = if (item.checked) "  [✓] " else "  [ ] ";
                const box_st = if (item.checked) self.checked_accent_style.over(base) else meta;
                var rest = rows.left(row.rect, box, box_st, buf);
                if (self.show_counts) {
                    rest = rows.rightFmt(rest, 4, "({d})", .{item.count}, meta, buf);
                }
                const lbl_st = if (item.checked) self.checked_accent_style.over(base) else base;
                rows.cut(rest, item.label, lbl_st, buf);
            } else {
                const arrow: []const u8 = if (rows.isFolded(self.folded, place.group)) "▸ " else "▾ ";
                var active_n: usize = 0;
                for (grp.items) |it_val| active_n += @intFromBool(it_val.checked);
                var rest = rows.left(row.rect, arrow, meta, buf);
                if (active_n > 0) {
                    rest = rows.rightFmt(rest, 4, "{d} on", .{active_n}, self.checked_accent_style.over(base), buf);
                }
                rows.cut(rest, grp.name, self.heading_style.over(base), buf);
            }
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "facet filter renders groups, checkboxes and counts and emits toggle" {
    var folded = [_]bool{ false, false };
    var facets: FacetFilter = .{
        .selected = 1,
        .folded = &folded,
        .groups = &.{
            .{ .name = "Diet", .items = &.{
                .{ .label = "Vegan", .count = 8, .checked = true },
                .{ .label = "Gluten-free", .count = 5 },
            } },
            .{ .name = "Course", .items = &.{
                .{ .label = "Starter", .count = 6 },
            } },
        },
    };
    try expectRender(
        testing.allocator,
        26,
        5,
        facets,
        \\▾ Diet                1 on
        \\  [✓] Vegan            (8)
        \\  [ ] Gluten-free      (5)
        \\▾ Course
        \\  [ ] Starter          (6)
        ,
    );
    const area: Rect = .init(0, 0, 26, 5);
    try testing.expect(facets.handleKey(.{ .code = .{ .char = ' ' } }, area));
    const req = facets.takeRequest().?;
    try testing.expectEqual(@as(usize, 0), req.toggle.group);
    try testing.expectEqual(@as(usize, 0), req.toggle.item);
    try expectRender(testing.allocator, 0, 0, facets, "");
    try expectRender(testing.allocator, 1, 1, FacetFilter{}, "N");
}
