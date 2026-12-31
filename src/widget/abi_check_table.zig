//! `AbiCheckTable`: shared-library ABI compatibility table flagging struct size
//! shifts, vtable reordering, and symbol versioning changes.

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

pub const AbiBreakSeverity = enum {
    compatible,
    warning,
    breaking,
};

pub const AbiFindingRow = struct {
    symbol: []const u8,
    change_kind: []const u8,
    detail: []const u8 = "",
    severity: AbiBreakSeverity = .compatible,
};

pub const AbiCheckTable = struct {
    soname: []const u8 = "libapp.so.1 -> .so.2",
    findings: []const AbiFindingRow = &.{},
    selected: usize = 0,
    diff_requested: ?usize = null,
    show_details: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No ABI differences found",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    ok_success_style: Style = Style.default.withFg(.green).withBold(),
    warn_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    break_danger_style: Style = Style.default.withFg(.red).withBold(),
    kind_info_style: Style = Style.default.withFg(.cyan),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn severityBadge(s: AbiBreakSeverity) []const u8 {
        return switch (s) {
            .compatible => "[✓ OK]  ",
            .warning => "[! WRN] ",
            .breaking => "[✕ BRK] ",
        };
    }

    pub fn breakingCount(self: AbiCheckTable) usize {
        var count: usize = 0;
        for (self.findings) |f| {
            if (f.severity == .breaking) count += 1;
        }
        return count;
    }

    pub fn takeDiff(self: *AbiCheckTable) ?usize {
        const d = self.diff_requested;
        self.diff_requested = null;
        return d;
    }

    pub fn handleKey(self: *AbiCheckTable, key: Key) bool {
        if (!self.focused) return false;
        if (key.matches('d', .{})) {
            self.show_details = !self.show_details;
            return true;
        }
        const n = self.findings.len;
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
        if (key.is(.enter) or key.matches('o', .{})) {
            self.diff_requested = cur;
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *AbiCheckTable, event: MouseEvent, area: Rect) bool {
        const n = self.findings.len;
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
            if (next == cur) self.diff_requested = cur;
            self.selected = next;
            return true;
        }
        return false;
    }

    pub fn render(self: AbiCheckTable, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.findings.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, n - 1);
        const ok_st = self.ok_success_style.over(self.style);
        const wrn_st = self.warn_warning_style.over(self.style);
        const brk_st = self.break_danger_style.over(self.style);
        const knd_st = self.kind_info_style.over(self.style);
        const brks = self.breakingCount();

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "{d} breaking / {d}",
                .{ brks, n },
                if (brks > 0) brk_st else ok_st,
                buf,
            );
            rows.cut(hdr, self.soname, self.header_style.over(self.style), buf);
        }

        const body = rows.below(area, @intFromBool(has_hdr));
        if (body.isEmpty()) return;

        const vis: usize = body.height;
        const top: usize = if (sel >= vis) sel - vis + 1 else 0;

        var r: u16 = 0;
        while (r < body.height and top + r < n) : (r += 1) {
            const idx = top + r;
            const fn_row = self.findings[idx];
            const is_sel = (idx == sel) and self.focused;
            const y = body.y + r;

            _ = buf.setCell(
                body.x,
                y,
                if (is_sel) "◆" else " ",
                if (is_sel) self.selected_style.over(self.style) else self.style,
            );
            if (body.width <= 2) continue;

            const sev_st = switch (fn_row.severity) {
                .compatible => ok_st,
                .warning => wrn_st,
                .breaking => brk_st,
            };

            var rem: Rect = .init(body.x + 2, y, body.width - 2, 1);
            if (self.show_details and fn_row.detail.len > 0) {
                rem = rows.rightFmt(rem, 4, " ({s})", .{fn_row.detail}, meta, buf);
            }

            rem = rows.left(rem, severityBadge(fn_row.severity), sev_st, buf);
            var sbuf: [24]u8 = undefined;
            const stxt = std.fmt.bufPrint(&sbuf, "{s:<14} ", .{fn_row.symbol}) catch fn_row.symbol;
            rem = rows.left(
                rem,
                stxt,
                if (is_sel) self.selected_style.over(self.style) else self.label_style.over(self.style),
                buf,
            );
            rows.cut(rem, fn_row.change_kind, knd_st, buf);
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "abi check table counts breaking changes and opens symbol diff" {
    var ac: AbiCheckTable = .{
        .soname = "libsauce.so.1 -> .so.2",
        .findings = &.{
            .{ .symbol = "SauceBatch", .change_kind = "size-shift", .detail = "24->32B", .severity = .breaking },
            .{ .symbol = "whisk_v2", .change_kind = "symver-add", .detail = "SAUCE_2.0", .severity = .compatible },
        },
    };
    try testing.expectEqual(@as(usize, 1), ac.breakingCount());
    try testing.expect(ac.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), ac.selected);
    try testing.expect(ac.handleKey(.{ .code = .{ .char = 'o' } }));
    try testing.expectEqual(@as(?usize, 1), ac.takeDiff());
    try testing.expect(ac.handleKey(.{ .code = .{ .char = 'd' } }));
    try testing.expect(!ac.show_details);
    try testing.expect(ac.handleMouse(.{ .col = 6, .row = 1, .button = .left, .action = .press }, .init(0, 0, 56, 5)));
    try testing.expectEqual(@as(usize, 0), ac.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 56, 5));
    defer buf.deinit();
    ac.render(.init(0, 0, 56, 5), &buf);
    try expectRender(testing.allocator, 0, 0, ac, "");
    try expectRender(testing.allocator, 1, 1, AbiCheckTable{}, "N");
}
