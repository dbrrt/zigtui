//! `ApiDiffView`: public symbol surface comparison flagging breaking signature
//! edits, removed exports, compatible updates, and new additions.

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

pub const ApiChangeKind = enum {
    breaking_edit,
    removed_export,
    added_export,
    compatible_edit,
};

pub const ApiSymbolDiff = struct {
    symbol: []const u8,
    kind: ApiChangeKind = .added_export,
    old_sig: []const u8 = "",
    new_sig: []const u8 = "",
};

pub const ApiDiffView = struct {
    title: []const u8 = "Public API Diff",
    version_range: []const u8 = "",
    changes: []const ApiSymbolDiff = &.{},
    selected: usize = 0,
    inspect_requested: ?usize = null,
    show_old_sig: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No public API surface changes",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    breaking_danger_style: Style = Style.default.withFg(.red).withBold(),
    added_success_style: Style = Style.default.withFg(.green).withBold(),
    compat_info_style: Style = Style.default.withFg(.cyan),
    version_accent_style: Style = Style.default.withFg(.magenta).withBold(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn breakingCount(self: ApiDiffView) usize {
        var count: usize = 0;
        for (self.changes) |ch| {
            if (ch.kind == .breaking_edit or ch.kind == .removed_export) count += 1;
        }
        return count;
    }

    pub fn takeInspect(self: *ApiDiffView) ?usize {
        const i = self.inspect_requested;
        self.inspect_requested = null;
        return i;
    }

    pub fn kindBadge(k: ApiChangeKind) []const u8 {
        return switch (k) {
            .breaking_edit => "!BREAK",
            .removed_export => "-REMOV",
            .added_export => "+ADDED",
            .compatible_edit => "~COMPT",
        };
    }

    pub fn handleKey(self: *ApiDiffView, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('o', .{})) {
            self.show_old_sig = !self.show_old_sig;
            return true;
        }
        const n = self.changes.len;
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

    pub fn handleMouse(self: *ApiDiffView, event: MouseEvent, area: Rect) bool {
        const n = self.changes.len;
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

    pub fn render(self: ApiDiffView, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.changes.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, n - 1);
        const brk_st = self.breaking_danger_style.over(self.style);
        const add_st = self.added_success_style.over(self.style);
        const cmp_st = self.compat_info_style.over(self.style);
        const ver_st = self.version_accent_style.over(self.style);

        const brk_n = self.breakingCount();
        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            if (brk_n > 0) {
                hdr = rows.rightFmt(hdr, 6, "{d} breaking / {d}", .{ brk_n, n }, brk_st, buf);
            } else {
                hdr = rows.rightFmt(hdr, 6, "compatible ({d})", .{n}, add_st, buf);
            }
            hdr = rows.left(hdr, self.title, self.header_style.over(self.style), buf);
            if (self.version_range.len > 0) {
                hdr = rows.left(hdr, " ", meta, buf);
                rows.cut(hdr, self.version_range, ver_st, buf);
            }
        }

        const body = rows.below(area, @intFromBool(has_hdr));
        if (body.isEmpty()) return;

        const vis: usize = body.height;
        const top: usize = if (sel >= vis) sel - vis + 1 else 0;

        var r: u16 = 0;
        while (r < body.height and top + r < n) : (r += 1) {
            const idx = top + r;
            const ch = self.changes[idx];
            const is_sel = (idx == sel) and self.focused;
            const y = body.y + r;

            _ = buf.setCell(
                body.x,
                y,
                if (is_sel) "◆" else " ",
                if (is_sel) self.selected_style.over(self.style) else self.style,
            );
            if (body.width <= 2) continue;

            const k_st = switch (ch.kind) {
                .breaking_edit, .removed_export => brk_st,
                .added_export => add_st,
                .compatible_edit => cmp_st,
            };

            var rem: Rect = .init(body.x + 2, y, body.width - 2, 1);
            var bbuf: [16]u8 = undefined;
            const btxt = std.fmt.bufPrint(&bbuf, "[{s}] ", .{kindBadge(ch.kind)}) catch "";
            rem = rows.left(rem, btxt, k_st, buf);

            var sbuf: [40]u8 = undefined;
            const stxt = std.fmt.bufPrint(&sbuf, "{s} ", .{ch.symbol}) catch ch.symbol;
            rem = rows.left(
                rem,
                stxt,
                if (is_sel) self.selected_style.over(self.style) else self.label_style.over(self.style),
                buf,
            );

            if (self.show_old_sig and ch.old_sig.len > 0 and ch.new_sig.len > 0) {
                rem = rows.left(rem, ch.old_sig, meta, buf);
                rem = rows.left(rem, " -> ", meta, buf);
                rows.cut(rem, ch.new_sig, k_st, buf);
            } else if (ch.new_sig.len > 0) {
                rows.cut(rem, ch.new_sig, k_st, buf);
            } else if (self.show_old_sig and ch.old_sig.len > 0) {
                rows.cut(rem, ch.old_sig, meta, buf);
            }
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "api diff view flags breaking exports and toggles previous signatures" {
    var ad: ApiDiffView = .{
        .version_range = "v0.4..v0.5",
        .changes = &.{
            .{ .symbol = "whiskEmulsion", .kind = .breaking_edit, .old_sig = "(f32) Sauce", .new_sig = "(f32, u16) !Sauce" },
            .{ .symbol = "legacyRoux", .kind = .removed_export, .old_sig = "fn () Roux" },
            .{ .symbol = "clarifyButter", .kind = .added_export, .new_sig = "fn (u16) !Butter" },
        },
    };
    try testing.expectEqual(@as(usize, 2), ad.breakingCount());
    try testing.expect(ad.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), ad.selected);
    try testing.expect(ad.handleKey(.{ .code = .enter }));
    try testing.expectEqual(@as(?usize, 1), ad.takeInspect());
    try testing.expect(ad.handleKey(.{ .code = .{ .char = 'o' } }));
    try testing.expect(!ad.show_old_sig);
    try testing.expect(ad.handleMouse(.{ .col = 6, .row = 3, .button = .left, .action = .press }, .init(0, 0, 56, 5)));
    try testing.expectEqual(@as(usize, 2), ad.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 5));
    defer buf.deinit();
    ad.render(.init(0, 0, 56, 5), &buf);
    try expectRender(testing.allocator, 0, 0, ad, "");
    try expectRender(testing.allocator, 1, 1, ApiDiffView{}, "N");
}
