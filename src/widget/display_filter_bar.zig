//! `DisplayFilterBar`: Wireshark display-filter input bar with live syntax
//! validity badge (`[FILTER]` / `[CHECK…]` / `[VALID]` / `[SYNTAX!]`), field
//! completion chip, and matched-packet counter.

const std = @import("std");
const buffer_mod = @import("../buffer.zig");
const event_mod = @import("../event.zig");
const filter_mod = @import("../filter.zig");
const geometry = @import("../geometry.zig");
const rows = @import("../rows.zig");
const style_mod = @import("../style.zig");

const Buffer = buffer_mod.Buffer;
const Filter = filter_mod.Filter;
const Key = event_mod.Key;
const MouseEvent = event_mod.MouseEvent;
const Rect = geometry.Rect;
const Style = style_mod.Style;

/// Live validation state of the display filter expression.
pub const FilterValidity = enum {
    empty,
    checking,
    valid,
    invalid,
};

/// User intent emitted by `DisplayFilterBar`.
pub const DisplayFilterAction = enum {
    changed,
    apply,
    clear,
    complete,
};

pub const DisplayFilterBar = struct {
    query: Filter = .{},
    placeholder: []const u8 = "Apply display filter… e.g. tcp.port == 443 and tls",
    validity: FilterValidity = .empty,
    /// Next completion candidate accepted on `Tab` (e.g. `"tcp.dstport"`).
    suggestion: []const u8 = "",
    /// Optional diagnostic from `tshark` when `validity == .invalid`.
    error_hint: []const u8 = "",
    matched_packets: usize = 0,
    total_packets: usize = 0,
    show_suggestions: bool = true,
    show_counts: bool = true,
    focused: bool = true,
    pending: ?DisplayFilterAction = null,

    style: Style = .{},
    valid_success_style: Style = Style.default.withFg(.black).withBg(.green).withBold(),
    invalid_danger_style: Style = Style.default.withFg(.bright_white).withBg(.red).withBold(),
    checking_warning_style: Style = Style.default.withFg(.black).withBg(.yellow).withBold(),
    idle_badge_style: Style = Style.default.withDim(),
    active_style: Style = Style.default.withFg(.cyan).withBold(),
    suggestion_style: Style = Style.default.withDim(),
    placeholder_style: Style = Style.default.withDim(),
    meta_style: Style = Style.default.withDim(),

    pub fn validityBadge(v: FilterValidity) []const u8 {
        return switch (v) {
            .empty => "[FILTER]",
            .checking => "[CHECK…]",
            .valid => "[VALID]",
            .invalid => "[SYNTAX!]",
        };
    }

    /// Current UTF-8 filter expression slice.
    pub fn text(self: *const DisplayFilterBar) []const u8 {
        const n = @min(self.query.len, self.query.bytes.len);
        return self.query.bytes[0..n];
    }

    /// Replaces the inline filter buffer with `value` (truncated to 64 bytes at UTF-8 boundary).
    pub fn setText(self: *DisplayFilterBar, value: []const u8) void {
        var n = @min(value.len, self.query.bytes.len);
        while (n > 0 and !std.unicode.utf8ValidateSlice(value[0..n])) : (n -= 1) {}
        @memcpy(self.query.bytes[0..n], value[0..n]);
        self.query.len = n;
    }

    /// Returns the last user action (`changed`, `apply`, `clear`, `complete`), once.
    pub fn takeAction(self: *DisplayFilterBar) ?DisplayFilterAction {
        return rows.take(&self.pending);
    }

    /// Replaces the trailing identifier token in `query` with `suggestion`.
    pub fn acceptSuggestion(self: *DisplayFilterBar) bool {
        if (self.suggestion.len == 0) return false;
        const cur = self.text();
        var stem_end = cur.len;
        while (stem_end > 0) {
            const c = cur[stem_end - 1];
            if (std.ascii.isAlphanumeric(c) or c == '.' or c == '_' or c == '-') {
                stem_end -= 1;
            } else break;
        }
        var combined: [64]u8 = undefined;
        const keep = @min(stem_end, combined.len);
        @memcpy(combined[0..keep], cur[0..keep]);
        const room = combined.len - keep;
        const add = @min(self.suggestion.len, room);
        @memcpy(combined[keep .. keep + add], self.suggestion[0..add]);
        self.setText(combined[0 .. keep + add]);
        self.pending = .complete;
        return true;
    }

    pub fn handleKey(self: *DisplayFilterBar, key: Key) bool {
        if (!self.focused) return false;
        if (key.is(.enter)) {
            self.pending = .apply;
            return true;
        }
        if (key.is(.tab)) {
            return self.acceptSuggestion();
        }
        if (key.is(.escape) or key.matches('u', .{ .ctrl = true })) {
            if (self.query.len > 0) {
                self.query.clear();
                self.validity = .empty;
                self.pending = .clear;
                return true;
            }
            return false;
        }
        if (self.query.handleKey(key)) {
            self.validity = if (self.query.len == 0) .empty else .checking;
            self.pending = .changed;
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *DisplayFilterBar, event: MouseEvent, area: Rect) bool {
        if (area.isEmpty() or !area.contains(event.position()) or !event.isLeft(.press)) return false;
        self.focused = true;
        if (area.height >= 2 and event.row == area.y + 1 and self.show_suggestions and self.suggestion.len > 0) {
            return self.acceptSuggestion();
        }
        // Clicking the `[×]` clear affordance at the far right of row 0 clears the filter.
        if (event.row == area.y and self.query.len > 0 and area.width >= 4 and event.col >= area.right() - 3) {
            self.query.clear();
            self.validity = .empty;
            self.pending = .clear;
            return true;
        }
        return true;
    }

    pub fn render(self: DisplayFilterBar, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);
        const sug_st = self.suggestion_style.over(self.style);
        const ph_st = self.placeholder_style.over(self.style);
        const act_st = self.active_style.over(self.style);

        const badge_st = switch (self.validity) {
            .empty => self.idle_badge_style.over(self.style),
            .checking => self.checking_warning_style.over(self.style),
            .valid => self.valid_success_style.over(self.style),
            .invalid => self.invalid_danger_style.over(self.style),
        };

        const expr = self.text();
        var row0 = rows.rowRect(area, 0);

        if (expr.len > 0) {
            row0 = rows.right(row0, "[x]", 6, meta, buf);
        }
        if (self.show_counts) {
            row0 = rows.rightFmt(row0, 6, "{d}/{d} pkts", .{ self.matched_packets, self.total_packets }, meta, buf);
        }
        if (area.height == 1 and self.show_suggestions and self.suggestion.len > 0) {
            var sbuf: [48]u8 = undefined;
            const stxt = std.fmt.bufPrint(&sbuf, "Tab:{s}", .{self.suggestion}) catch self.suggestion;
            row0 = rows.right(row0, stxt, 8, sug_st, buf);
        }

        row0 = rows.left(row0, validityBadge(self.validity), badge_st, buf);
        row0 = rows.left(row0, if (self.focused) " ▸ " else "   ", if (self.focused) act_st else meta, buf);

        if (expr.len == 0) {
            if (self.focused) {
                row0 = rows.left(row0, "▏", act_st, buf);
            }
            rows.cut(row0, self.placeholder, ph_st, buf);
        } else {
            if (self.focused) {
                var ebuf: [68]u8 = undefined;
                const with_cur = std.fmt.bufPrint(&ebuf, "{s}▏", .{expr}) catch expr;
                rows.cut(row0, with_cur, self.style, buf);
            } else {
                rows.cut(row0, expr, self.style, buf);
            }
        }

        if (area.height >= 2 and self.show_suggestions) {
            var row1 = rows.rowRect(area, 1);
            if (self.validity == .invalid and self.error_hint.len > 0) {
                row1 = rows.left(row1, "  ! ", self.invalid_danger_style.over(self.style), buf);
                rows.cut(row1, self.error_hint, meta, buf);
            } else if (self.suggestion.len > 0) {
                row1 = rows.left(row1, "  Tab ⇥ ", act_st, buf);
                rows.cut(row1, self.suggestion, sug_st, buf);
            } else {
                rows.cut(row1, "  Enter: apply  Esc: clear  Tab: complete field", sug_st, buf);
            }
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "display filter bar edits expression, completes field tokens, and emits apply/clear" {
    var bar: DisplayFilterBar = .{
        .suggestion = "tcp.dstport",
        .matched_packets = 14,
        .total_packets = 120,
    };
    bar.setText("ip.addr == 10.0.0.10 && tcp.dst");
    bar.validity = .checking;

    try testing.expect(bar.handleKey(.{ .code = .tab }));
    try testing.expectEqual(DisplayFilterAction.complete, bar.takeAction().?);
    try testing.expectEqualStrings("ip.addr == 10.0.0.10 && tcp.dstport", bar.text());

    bar.validity = .valid;
    try testing.expect(bar.handleKey(.{ .code = .enter }));
    try testing.expectEqual(DisplayFilterAction.apply, bar.takeAction().?);

    const area: Rect = .init(0, 0, 72, 2);
    var buf = try Buffer.init(testing.allocator, area);
    defer buf.deinit();
    bar.render(area, &buf);

    try testing.expect(bar.handleKey(.{ .code = .escape }));
    try testing.expectEqual(DisplayFilterAction.clear, bar.takeAction().?);
    try testing.expectEqualStrings("", bar.text());
    try expectRender(testing.allocator, 0, 0, bar, "");
    try expectRender(testing.allocator, 1, 1, DisplayFilterBar{}, "[");
}
