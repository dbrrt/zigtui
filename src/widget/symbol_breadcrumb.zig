//! `SymbolBreadcrumb`: file, container, and symbol path bar (`src/order.zig ›
//! Order › totalCents`) with an expandable sibling picker at each step.

const std = @import("std");
const buffer_mod = @import("../buffer.zig");
const event_mod = @import("../event.zig");
const geometry = @import("../geometry.zig");
const rows = @import("../rows.zig");
const style_mod = @import("../style.zig");
const text_mod = @import("../text.zig");

const Buffer = buffer_mod.Buffer;
const Key = event_mod.Key;
const MouseEvent = event_mod.MouseEvent;
const Rect = geometry.Rect;
const Style = style_mod.Style;

pub const BreadcrumbCrumb = struct {
    kind: []const u8 = "",
    name: []const u8,
    siblings: []const []const u8 = &.{},
};

pub const BreadcrumbTarget = struct {
    step: usize,
    sibling: usize,
};

pub const SymbolBreadcrumb = struct {
    steps: []const BreadcrumbCrumb = &.{},
    active_step: usize = 0,
    open: bool = false,
    selected: usize = 0,
    offset: usize = 0,
    picked: ?BreadcrumbTarget = null,
    separator: []const u8 = " › ",
    empty_text: []const u8 = "No symbol path",
    focused: bool = true,
    style: Style = .{},
    kind_accent_style: Style = Style.default.withFg(.cyan),
    title_style: Style = Style.default.withBold(),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    /// Target step and sibling chosen with Enter or click, once.
    pub fn takePicked(self: *SymbolBreadcrumb) ?BreadcrumbTarget {
        return rows.take(&self.picked);
    }

    fn syncSiblingIndex(self: *SymbolBreadcrumb) void {
        self.offset = 0;
        self.selected = 0;
        if (self.steps.len == 0) return;
        const step = self.steps[@min(self.active_step, self.steps.len - 1)];
        for (step.siblings, 0..) |sib, i| {
            if (std.mem.eql(u8, sib, step.name)) {
                self.selected = i;
                break;
            }
        }
    }

    fn crumbWidth(step: BreadcrumbCrumb) u16 {
        var w = text_mod.width(step.name);
        if (step.kind.len > 0) w +|= text_mod.width(step.kind) +| 1;
        if (step.siblings.len > 0) w +|= 2;
        return w;
    }

    fn crumbXOffset(self: SymbolBreadcrumb, idx: usize) u16 {
        const sep_w = text_mod.width(self.separator);
        var x: u16 = 0;
        var i: usize = 0;
        while (i < idx and i < self.steps.len) : (i += 1) {
            x +|= crumbWidth(self.steps[i]) +| sep_w;
        }
        return x;
    }

    fn popupRect(self: SymbolBreadcrumb, area: Rect) Rect {
        if (!self.open or area.height <= 1 or self.steps.len == 0) return .init(area.x, area.y, 0, 0);
        const cur = @min(self.active_step, self.steps.len - 1);
        const sibs = self.steps[cur].siblings;
        if (sibs.len == 0) return .init(area.x, area.y, 0, 0);

        var max_w: u16 = 8;
        for (sibs) |s| max_w = @max(max_w, text_mod.width(s) +| 4);
        const w = @min(area.width, max_w);
        const raw_x = area.x +| self.crumbXOffset(cur);
        const max_x = area.right() -| w;
        const px = @min(raw_x, max_x);
        const ph: u16 = @intCast(@min(sibs.len, area.height - 1));
        return .init(px, area.y + 1, w, ph);
    }

    pub fn handleKey(self: *SymbolBreadcrumb, key: Key, area: Rect) bool {
        const n = self.steps.len;
        if (!self.focused or n == 0) return false;
        const cur = @min(self.active_step, n - 1);
        const sibs = self.steps[cur].siblings;

        if (key.is(.left) or key.matches('h', .{})) {
            self.active_step = cur -| 1;
            self.syncSiblingIndex();
            return true;
        }
        if (key.is(.right) or key.matches('l', .{})) {
            self.active_step = @min(cur + 1, n - 1);
            self.syncSiblingIndex();
            return true;
        }
        if (self.open and sibs.len > 0) {
            if (key.is(.escape)) {
                self.open = false;
                return true;
            }
            if (key.is(.enter)) {
                self.picked = .{ .step = cur, .sibling = @min(self.selected, sibs.len - 1) };
                self.open = false;
                return true;
            }
            const pop_h = @max(@as(u16, 1), area.height -| 1);
            return rows.handleKey(self, key, sibs.len, pop_h);
        }
        if (key.is(.down) or key.matches('j', .{})) {
            if (sibs.len > 0) {
                self.open = true;
                self.syncSiblingIndex();
                return true;
            }
        }
        if (key.is(.enter)) {
            if (sibs.len > 0) {
                self.open = true;
                self.syncSiblingIndex();
            } else {
                self.picked = .{ .step = cur, .sibling = 0 };
            }
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *SymbolBreadcrumb, event: MouseEvent, area: Rect) bool {
        const n = self.steps.len;
        if (n == 0 or area.isEmpty() or !area.contains(event.position())) return false;

        if (self.open) {
            const pop = self.popupRect(area);
            if (!pop.isEmpty() and pop.contains(event.position())) {
                const cur = @min(self.active_step, n - 1);
                const sibs = self.steps[cur].siblings;
                const hit = rows.handleMouse(self, event, pop, sibs.len);
                if (hit == .row) {
                    self.picked = .{ .step = cur, .sibling = hit.row };
                    self.open = false;
                }
                return hit != .none;
            }
        }

        if (event.isLeft(.press) and event.row == area.y) {
            const sep_w = text_mod.width(self.separator);
            var x = area.x;
            for (self.steps, 0..) |step, i| {
                const w = crumbWidth(step);
                if (event.col >= x and event.col < x +| w) {
                    if (self.active_step == i) {
                        self.open = !self.open and step.siblings.len > 0;
                    } else {
                        self.active_step = i;
                        self.open = step.siblings.len > 0;
                        self.syncSiblingIndex();
                    }
                    return true;
                }
                x +|= w +| sep_w;
            }
        }
        return false;
    }

    pub fn render(self: SymbolBreadcrumb, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);
        if (self.steps.len == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const cur = @min(self.active_step, self.steps.len - 1);
        var bar = rows.rowRect(area, 0);
        for (self.steps, 0..) |step, i| {
            if (bar.isEmpty()) break;
            if (i > 0) bar = rows.left(bar, self.separator, meta, buf);
            if (bar.isEmpty()) break;

            const active = i == cur;
            const base = if (active and self.focused) self.selected_style.over(self.style) else self.style;
            if (step.kind.len > 0) {
                const kst = if (active and self.focused) base else self.kind_accent_style.over(self.style);
                bar = rows.leftFmt(bar, "{s}:", .{step.kind}, kst, buf);
            }
            const nst = if (active) self.title_style.over(base) else self.style;
            bar = rows.left(bar, step.name, nst, buf);
            if (step.siblings.len > 0) {
                const arrow: []const u8 = if (active and self.open) " ▴" else " ▾";
                bar = rows.left(bar, arrow, if (active and self.focused) base else meta, buf);
            }
        }

        const pop = self.popupRect(area);
        if (!pop.isEmpty()) {
            const sibs = self.steps[cur].siblings;
            const sel_sib = @min(self.selected, sibs.len - 1);
            var it = rows.visible(self, sibs.len, pop);
            while (it.next()) |row| {
                const sib = sibs[row.index];
                const is_sel = row.index == sel_sib;
                const base = rows.start(self, row.rect, is_sel, buf);
                const is_current = std.mem.eql(u8, sib, self.steps[cur].name);
                const dot: []const u8 = if (is_current) "● " else "  ";
                const dst = if (is_current) self.kind_accent_style.over(base) else self.meta_style.over(base);
                const rest = rows.left(row.rect, dot, dst, buf);
                rows.cut(rest, sib, base, buf);
            }
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "symbol breadcrumb renders path bar, opens sibling popup and picks" {
    var sb: SymbolBreadcrumb = .{
        .active_step = 2,
        .open = true,
        .selected = 1,
        .steps = &.{
            .{ .kind = "file", .name = "order.zig" },
            .{ .kind = "struct", .name = "Order" },
            .{ .kind = "fn", .name = "subtotal", .siblings = &.{ "init", "subtotal", "taxCents" } },
        },
    };
    try expectRender(
        testing.allocator,
        46,
        4,
        sb,
        \\file:order.zig › struct:Order › fn:subtotal ▴
        \\                                  init
        \\                                ● subtotal
        \\                                  taxCents
        ,
    );
    const area: Rect = .init(0, 0, 46, 4);
    try testing.expect(sb.handleKey(.{ .code = .down }, area));
    try testing.expect(sb.handleKey(.{ .code = .enter }, area));
    const target = sb.takePicked().?;
    try testing.expectEqual(@as(usize, 2), target.step);
    try testing.expectEqual(@as(usize, 2), target.sibling);
    try testing.expect(!sb.open);
    try expectRender(testing.allocator, 0, 0, sb, "");
    try expectRender(testing.allocator, 1, 1, SymbolBreadcrumb{}, "N");
}
