//! `DeadCodeList`: unreferenced symbols, unused imports, and unreachable branches
//! grouped by module with safe-prune selection markers.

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

pub const DeadCodeKind = enum {
    unused_symbol,
    unused_import,
    unreachable_branch,
    dead_field,
};

pub const DeadCodeItem = struct {
    module: []const u8,
    symbol: []const u8,
    kind: DeadCodeKind = .unused_symbol,
    line: u32 = 1,
    prune_checked: bool = true,
};

pub const DeadCodeList = struct {
    title: []const u8 = "Dead Code Audit",
    items: []const DeadCodeItem = &.{},
    selected: usize = 0,
    toggle_requested: ?usize = null,
    prune_requested: bool = false,
    show_module: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No unreferenced symbols",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    checked_success_style: Style = Style.default.withFg(.green).withBold(),
    import_info_style: Style = Style.default.withFg(.cyan),
    branch_danger_style: Style = Style.default.withFg(.red).withBold(),
    sym_warning_style: Style = Style.default.withFg(.yellow),
    module_accent_style: Style = Style.default.withFg(.magenta),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn checkedCount(self: DeadCodeList) usize {
        var count: usize = 0;
        for (self.items) |it| {
            if (it.prune_checked) count += 1;
        }
        return count;
    }

    pub fn takeToggle(self: *DeadCodeList) ?usize {
        const t = self.toggle_requested;
        self.toggle_requested = null;
        return t;
    }

    pub fn takePrune(self: *DeadCodeList) bool {
        const p = self.prune_requested;
        self.prune_requested = false;
        return p;
    }

    pub fn kindTag(k: DeadCodeKind) []const u8 {
        return switch (k) {
            .unused_symbol => "symbol",
            .unused_import => "import",
            .unreachable_branch => "branch",
            .dead_field => "field ",
        };
    }

    pub fn handleKey(self: *DeadCodeList, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('m', .{})) {
            self.show_module = !self.show_module;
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
        if (key.matches(' ', .{}) or key.matches('x', .{})) {
            self.toggle_requested = cur;
            return true;
        }
        if (key.is(.enter) or key.matches('p', .{})) {
            self.prune_requested = true;
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *DeadCodeList, event: MouseEvent, area: Rect) bool {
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
            if (next == cur) self.toggle_requested = cur;
            self.selected = next;
            return true;
        }
        return false;
    }

    pub fn render(self: DeadCodeList, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.items.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, n - 1);
        const chk_st = self.checked_success_style.over(self.style);
        const imp_st = self.import_info_style.over(self.style);
        const brn_st = self.branch_danger_style.over(self.style);
        const sym_st = self.sym_warning_style.over(self.style);
        const mod_st = self.module_accent_style.over(self.style);

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "{d}/{d} marked [p Prune]",
                .{ self.checkedCount(), n },
                chk_st,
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

            const k_st = switch (it.kind) {
                .unused_import => imp_st,
                .unreachable_branch => brn_st,
                .unused_symbol, .dead_field => sym_st,
            };

            var rem: Rect = .init(body.x + 2, y, body.width - 2, 1);
            rem = rows.rightFmt(rem, 4, " :{d}", .{it.line}, meta, buf);

            rem = rows.left(
                rem,
                if (it.prune_checked) "[✓] " else "[ ] ",
                if (it.prune_checked) chk_st else meta,
                buf,
            );

            var kbuf: [16]u8 = undefined;
            const ktxt = std.fmt.bufPrint(&kbuf, "[{s}] ", .{kindTag(it.kind)}) catch "";
            rem = rows.left(rem, ktxt, k_st, buf);

            if (self.show_module and it.module.len > 0) {
                var mbuf: [32]u8 = undefined;
                const mtxt = std.fmt.bufPrint(&mbuf, "{s}::", .{it.module}) catch it.module;
                rem = rows.left(rem, mtxt, mod_st, buf);
            }

            rows.cut(
                rem,
                it.symbol,
                if (is_sel) self.selected_style.over(self.style) else self.label_style.over(self.style),
                buf,
            );
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "dead code list tallies prune checkboxes and triggers batch prune" {
    var dc: DeadCodeList = .{
        .items = &.{
            .{ .module = "sauce", .symbol = "legacyRouxRatio", .kind = .unused_symbol, .line = 48, .prune_checked = true },
            .{ .module = "stock", .symbol = "std.ascii", .kind = .unused_import, .line = 4, .prune_checked = true },
            .{ .module = "menu", .symbol = "else => unreachable", .kind = .unreachable_branch, .line = 112, .prune_checked = false },
        },
    };
    try testing.expectEqual(@as(usize, 2), dc.checkedCount());
    try testing.expect(dc.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), dc.selected);
    try testing.expect(dc.handleKey(.{ .code = .{ .char = ' ' } }));
    try testing.expectEqual(@as(?usize, 1), dc.takeToggle());
    try testing.expect(dc.handleKey(.{ .code = .{ .char = 'p' } }));
    try testing.expect(dc.takePrune());
    try testing.expect(dc.handleKey(.{ .code = .{ .char = 'm' } }));
    try testing.expect(!dc.show_module);
    try testing.expect(dc.handleMouse(.{ .col = 6, .row = 3, .button = .left, .action = .press }, .init(0, 0, 56, 5)));
    try testing.expectEqual(@as(usize, 2), dc.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 5));
    defer buf.deinit();
    dc.render(.init(0, 0, 56, 5), &buf);
    try expectRender(testing.allocator, 0, 0, dc, "");
    try expectRender(testing.allocator, 1, 1, DeadCodeList{}, "N");
}
