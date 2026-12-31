//! `VariableBindings`: live prompt-template slot inspector surfacing bound
//! values, token lengths, truncation warnings, and missing-slot errors.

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

pub const SlotStatus = enum {
    bound,
    truncated,
    missing,
};

pub const VariableSlot = struct {
    name: []const u8,
    value: []const u8 = "",
    tokens: u32 = 0,
    max_tokens: u32 = 0,
    status: SlotStatus = .bound,
};

pub const VariableBindings = struct {
    title: []const u8 = "Variable Bindings",
    slots: []const VariableSlot = &.{},
    selected: usize = 0,
    show_header: bool = true,
    empty_text: []const u8 = "No template variables",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    bound_success_style: Style = Style.default.withFg(.green),
    trunc_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    missing_danger_style: Style = Style.default.withFg(.red).withBold(),
    slot_accent_style: Style = Style.default.withFg(.cyan).withBold(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn missingCount(self: VariableBindings) usize {
        var count: usize = 0;
        for (self.slots) |s| {
            if (s.status == .missing) count += 1;
        }
        return count;
    }

    pub fn truncatedCount(self: VariableBindings) usize {
        var count: usize = 0;
        for (self.slots) |s| {
            if (s.status == .truncated) count += 1;
        }
        return count;
    }

    pub fn totalTokens(self: VariableBindings) u64 {
        var sum: u64 = 0;
        for (self.slots) |s| sum += s.tokens;
        return sum;
    }

    fn statusGlyph(st: SlotStatus) []const u8 {
        return switch (st) {
            .bound => "✓",
            .truncated => "▲",
            .missing => "✕",
        };
    }

    fn statusStyle(self: VariableBindings, st: SlotStatus) Style {
        return switch (st) {
            .bound => self.bound_success_style.over(self.style),
            .truncated => self.trunc_warning_style.over(self.style),
            .missing => self.missing_danger_style.over(self.style),
        };
    }

    pub fn handleKey(self: *VariableBindings, key: Key) bool {
        const n = self.slots.len;
        if (!self.focused or n == 0) return false;
        const cur: usize = @min(self.selected, n - 1);
        if (key.is(.up) or key.matches('k', .{})) {
            self.selected = cur -| 1;
            return true;
        }
        if (key.is(.down) or key.matches('j', .{})) {
            self.selected = @min(cur + 1, n - 1);
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *VariableBindings, event: MouseEvent, area: Rect) bool {
        const n = self.slots.len;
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
            self.selected = @min(top + (event.row - body.y), n - 1);
            return true;
        }
        return false;
    }

    pub fn render(self: VariableBindings, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);

        const n = self.slots.len;
        if (n == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, meta, buf);
            return;
        }

        const sel: usize = @min(self.selected, n - 1);
        const miss = self.missingCount();
        const trunc = self.truncatedCount();

        const has_hdr = self.show_header and area.height > 1;
        if (has_hdr) {
            const hdr_st = if (miss > 0)
                self.missing_danger_style.over(self.style)
            else if (trunc > 0)
                self.trunc_warning_style.over(self.style)
            else
                self.bound_success_style.over(self.style);
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(
                hdr,
                6,
                "{d}tok !{d} ~{d}",
                .{ self.totalTokens(), miss, trunc },
                hdr_st,
                buf,
            );
            rows.cut(hdr, self.title, self.header_style.over(self.style), buf);
        }

        const body = rows.below(area, @intFromBool(has_hdr));
        if (body.isEmpty()) return;

        const vis: usize = body.height;
        const top: usize = if (sel >= vis) sel - vis + 1 else 0;
        const slot_st = self.slot_accent_style.over(self.style);

        var r: u16 = 0;
        while (r < body.height and top + r < n) : (r += 1) {
            const idx = top + r;
            const sl = self.slots[idx];
            const is_sel = (idx == sel) and self.focused;
            const y = body.y + r;

            _ = buf.setCell(
                body.x,
                y,
                if (is_sel) "◆" else " ",
                if (is_sel) self.selected_style.over(self.style) else self.style,
            );
            if (body.width <= 1) continue;

            const st_style = self.statusStyle(sl.status);
            _ = buf.setCell(body.x + 1, y, statusGlyph(sl.status), st_style);
            if (body.width <= 3) continue;

            var rem: Rect = .init(body.x + 3, y, body.width - 3, 1);
            if (sl.status == .missing) {
                rem = rows.right(rem, "MISSING", 6, st_style, buf);
            } else if (sl.max_tokens > 0) {
                rem = rows.rightFmt(
                    rem,
                    6,
                    "{d}/{d}t{s}",
                    .{ sl.tokens, sl.max_tokens, if (sl.status == .truncated) " TRUNC" else "" },
                    st_style,
                    buf,
                );
            } else {
                rem = rows.rightFmt(rem, 6, "{d}t", .{sl.tokens}, meta, buf);
            }

            var sbuf: [40]u8 = undefined;
            const slot_txt = std.fmt.bufPrint(&sbuf, "{{{{{s}}}}} ", .{sl.name}) catch sl.name;
            rem = rows.left(
                rem,
                slot_txt,
                if (is_sel) self.selected_style.over(self.style) else slot_st,
                buf,
            );

            const val_txt = if (sl.status == .missing) "<unbound>" else sl.value;
            rows.cut(
                rem,
                val_txt,
                if (sl.status == .missing) st_style else self.label_style.over(self.style),
                buf,
            );
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "variable bindings counts missing and truncated slots and navigates list" {
    var vb: VariableBindings = .{
        .title = "Template Bindings",
        .slots = &.{
            .{ .name = "dish", .value = "\"Bouillabaisse\"", .tokens = 6, .max_tokens = 32, .status = .bound },
            .{ .name = "pantry_notes", .value = "\"Saffron threads, fennel, rouille...\"", .tokens = 512, .max_tokens = 512, .status = .truncated },
            .{ .name = "guest_allergies", .status = .missing },
        },
    };
    try testing.expectEqual(@as(usize, 1), vb.missingCount());
    try testing.expectEqual(@as(usize, 1), vb.truncatedCount());
    try testing.expectEqual(@as(u64, 518), vb.totalTokens());
    try testing.expect(vb.handleKey(.{ .code = .down }));
    try testing.expectEqual(@as(usize, 1), vb.selected);
    try testing.expect(vb.handleMouse(.{ .col = 6, .row = 3, .button = .left, .action = .press }, .init(0, 0, 50, 5)));
    try testing.expectEqual(@as(usize, 2), vb.selected);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 50, 5));
    defer buf.deinit();
    vb.render(.init(0, 0, 50, 5), &buf);
    try expectRender(testing.allocator, 0, 0, vb, "");
    try expectRender(testing.allocator, 1, 1, VariableBindings{}, "N");
}
