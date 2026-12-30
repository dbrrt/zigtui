//! `ReferencesView`: symbol usages grouped or filtered by declaration, read,
//! and write access with `file:line` locations and Enter to jump.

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

pub const ReferenceKind = enum { decl, read, write };

pub const ReferenceFilter = enum {
    all,
    decl,
    read,
    write,

    pub fn next(self: ReferenceFilter) ReferenceFilter {
        return switch (self) {
            .all => .decl,
            .decl => .read,
            .read => .write,
            .write => .all,
        };
    }

    pub fn matches(self: ReferenceFilter, kind: ReferenceKind) bool {
        return switch (self) {
            .all => true,
            .decl => kind == .decl,
            .read => kind == .read,
            .write => kind == .write,
        };
    }
};

pub const SymbolReference = struct {
    kind: ReferenceKind = .read,
    file: []const u8,
    line: u32 = 1,
    preview: []const u8 = "",
};

pub const ReferencesView = struct {
    symbol: []const u8 = "",
    items: []const SymbolReference = &.{},
    filter: ReferenceFilter = .all,
    show_header: bool = true,
    selected: usize = 0,
    offset: usize = 0,
    picked: ?usize = null,
    empty_text: []const u8 = "No references",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    decl_accent_style: Style = Style.default.withFg(.magenta).withBold(),
    read_info_style: Style = Style.default.withFg(.cyan),
    write_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    /// Index into `items` chosen with Enter or double-click, once.
    pub fn takePicked(self: *ReferencesView) ?usize {
        return rows.take(&self.picked);
    }

    fn matchCount(self: ReferencesView) usize {
        var n: usize = 0;
        for (self.items) |it| {
            if (self.filter.matches(it.kind)) n += 1;
        }
        return n;
    }

    fn nthMatch(self: ReferencesView, target: usize) ?usize {
        var seen: usize = 0;
        for (self.items, 0..) |it, idx| {
            if (!self.filter.matches(it.kind)) continue;
            if (seen == target) return idx;
            seen += 1;
        }
        return null;
    }

    fn bodyArea(self: ReferencesView, area: Rect) Rect {
        return rows.below(area, @intFromBool(self.show_header and area.height > 1));
    }

    /// `f` or Tab cycles the kind filter; Enter jumps to the selected usage.
    pub fn handleKey(self: *ReferencesView, key: Key, area: Rect) bool {
        if (!self.focused) return false;
        if (key.matches('f', .{}) or key.is(.tab)) {
            self.filter = self.filter.next();
            self.selected = 0;
            self.offset = 0;
            return true;
        }
        const total = self.matchCount();
        if (total == 0) return false;
        const body = self.bodyArea(area);
        if (key.is(.enter)) {
            self.picked = self.nthMatch(@min(self.selected, total - 1));
            return self.picked != null;
        }
        return rows.handleKey(self, key, total, body.height);
    }

    pub fn handleMouse(self: *ReferencesView, event: MouseEvent, area: Rect) bool {
        const total = self.matchCount();
        const body = self.bodyArea(area);
        const hit = rows.handleMouse(self, event, body, total);
        if (hit == .row and event.clicks == 2) {
            self.picked = self.nthMatch(hit.row);
        }
        return hit != .none;
    }

    pub fn render(self: ReferencesView, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);

        var decls: usize = 0;
        var reads: usize = 0;
        var writes: usize = 0;
        for (self.items) |it| switch (it.kind) {
            .decl => decls += 1,
            .read => reads += 1,
            .write => writes += 1,
        };

        const meta = self.meta_style.over(self.style);
        if (self.show_header and area.height > 1) {
            var head = rows.rowRect(area, 0);
            head = rows.rightFmt(head, 8, "[{s}] {d}d {d}r {d}w", .{ @tagName(self.filter), decls, reads, writes }, meta, buf);
            const title = if (self.symbol.len > 0) self.symbol else "references";
            rows.cut(head, title, self.header_style.over(self.style), buf);
        }

        const body = self.bodyArea(area);
        if (body.isEmpty()) return;
        const total = self.matchCount();
        if (total == 0) {
            rows.cut(rows.rowRect(body, 0), self.empty_text, meta, buf);
            return;
        }

        var it = rows.visible(self, total, body);
        while (it.next()) |row| {
            const orig_idx = self.nthMatch(row.index) orelse break;
            const item = self.items[orig_idx];
            const current = row.index == @min(self.selected, total - 1);
            const base = rows.start(self, row.rect, current, buf);
            const row_meta = self.meta_style.over(base);

            const tag, const tag_st = switch (item.kind) {
                .decl => .{ "◆ decl ", self.decl_accent_style.over(base) },
                .read => .{ "• read ", self.read_info_style.over(base) },
                .write => .{ "▲ write", self.write_warning_style.over(base) },
            };

            var rest = rows.column(row.rect, tag, 7, tag_st, buf);
            if (item.file.len > 0) {
                rest = rows.rightFmt(rest, 8, "{s}:{d}", .{ item.file, item.line }, row_meta, buf);
            }
            rows.cut(rest, std.mem.trim(u8, item.preview, " \t"), base, buf);
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "references view filters access kinds and picks original index" {
    var view: ReferencesView = .{
        .symbol = "Order.total",
        .items = &.{
            .{ .kind = .decl, .file = "order.zig", .line = 12, .preview = "total: u64 = 0," },
            .{ .kind = .write, .file = "bill.zig", .line = 48, .preview = "order.total += item.price;" },
            .{ .kind = .read, .file = "print.zig", .line = 91, .preview = "fmt(order.total)" },
        },
    };
    const area: Rect = .init(0, 0, 52, 4);
    try expectRender(testing.allocator, 52, 4, view,
        \\Order.total                           [all] 1d 1r 1w
        \\◆ decl  total: u64 = 0,                 order.zig:12
        \\▲ write order.total += item.price;       bill.zig:48
        \\• read  fmt(order.total)                print.zig:91
    );
    try testing.expect(view.handleKey(.{ .code = .{ .char = 'f' } }, area));
    try testing.expect(view.handleKey(.{ .code = .{ .char = 'f' } }, area));
    try testing.expectEqual(ReferenceFilter.read, view.filter);
    try testing.expect(view.handleKey(.{ .code = .enter }, area));
    try testing.expectEqual(@as(usize, 2), view.takePicked().?);
    try expectRender(testing.allocator, 0, 0, view, "");
    try expectRender(testing.allocator, 1, 1, ReferencesView{}, "N");
}
