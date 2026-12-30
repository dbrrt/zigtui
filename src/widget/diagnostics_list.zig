//! `DiagnosticsList`: errors and warnings by file, as a compiler or a
//! language server reports them.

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
pub const Severity = enum {
    @"error",
    warning,
    info,
    hint,

    /// Different signs, so that the color is not needed.
    pub fn symbol(self: Severity) []const u8 {
        return switch (self) {
            .@"error" => "✗",
            .warning => "▲",
            .info => "●",
            .hint => "○",
        };
    }

    pub fn style(self: Severity) Style {
        return Style.default.withFg(switch (self) {
            .@"error" => .red,
            .warning => .yellow,
            .info => .blue,
            .hint => .cyan,
        });
    }
};

pub const Diagnostic = struct {
    severity: Severity = .@"error",
    message: []const u8,
    /// As the editor counts them, so usually from 1.
    line: usize = 1,
    column: usize = 1,
    /// Such as `unused_variable` or `E0308`.
    code: []const u8 = "",
};

pub const DiagnosticFile = struct {
    path: []const u8,
    items: []const Diagnostic,
};

pub const DiagnosticsList = struct {
    files: []const DiagnosticFile = &.{},
    /// Which files are folded, one for each. The caller's memory. Files
    /// without one do not fold.
    folded: []bool = &.{},
    /// Counts the visible rows, with those of the files.
    selected: usize = 0,
    offset: usize = 0,
    opened: ?rows.Place = null,
    focused: bool = true,
    empty_text: []const u8 = "No problems",
    style: Style = .{},
    path_style: Style = Style.default.withBold(),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    /// The file and the diagnostic to go to, once.
    pub fn takeOpened(self: *DiagnosticsList) ?rows.Place {
        defer self.opened = null;
        return self.opened;
    }

    /// How many there are of a severity in all files.
    pub fn count(self: DiagnosticsList, severity: Severity) usize {
        var n: usize = 0;
        for (self.files) |file| n += countIn(file, severity);
        return n;
    }

    fn countIn(file: DiagnosticFile, severity: Severity) usize {
        var n: usize = 0;
        for (file.items) |item| n += @intFromBool(item.severity == severity);
        return n;
    }

    /// Moves to the next diagnostic, or the one before, over the files in
    /// between. Goes round at the end. Returns whether there is one.
    pub fn step(self: *DiagnosticsList, forward: bool, height: u16) bool {
        const total = rows.groupedTotal(self.files, self.folded);
        var at = @min(self.selected, total -| 1);
        for (0..total) |_| {
            at = if (forward) (at + 1) % total else (at + total - 1) % total;
            const place = rows.placeAt(self.files, self.folded, at) orelse return false;
            if (place.item == null) continue;
            self.selected = at;
            self.offset = rows.viewport(self, total, height).reveal(at);
            self.opened = place;
            return true;
        }
        return false;
    }

    fn activate(self: *DiagnosticsList, row: usize, height: u16) void {
        const place = rows.placeAt(self.files, self.folded, row) orelse return;
        if (place.item != null) self.opened = place else _ = rows.fold(self, self.files, self.folded, row, null, height);
    }

    /// The arrow and paging keys move, Left and Right fold a file, and Enter
    /// opens a diagnostic or folds a file.
    pub fn handleKey(self: *DiagnosticsList, key: Key, area: Rect) bool {
        if (!self.focused) return false;
        const total = rows.groupedTotal(self.files, self.folded);
        if (total == 0) return false;
        const at = @min(self.selected, total - 1);
        switch (key.code) {
            .left => return rows.fold(self, self.files, self.folded, at, true, area.height),
            .right => return rows.fold(self, self.files, self.folded, at, false, area.height),
            .enter => self.activate(at, area.height),
            else => return rows.handleKey(self, key, total, area.height),
        }
        return true;
    }

    /// A click opens a diagnostic or folds a file, and the wheel scrolls.
    pub fn handleMouse(self: *DiagnosticsList, event: MouseEvent, area: Rect) bool {
        switch (rows.handleMouse(self, event, area, rows.groupedTotal(self.files, self.folded))) {
            .none => return false,
            .scrolled => {},
            .row => |row| self.activate(row, area.height),
        }
        return true;
    }

    pub fn render(self: DiagnosticsList, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const total = rows.groupedTotal(self.files, self.folded);
        if (total == 0) return rows.cut(rows.rowRect(area, 0), self.empty_text, self.meta_style.over(self.style), buf);
        const v = rows.viewport(self, total, area.height);
        const current = @min(self.selected, total - 1);
        for (v.offset..@min(v.offset + area.height, total), 0..) |i, k| {
            const place = rows.placeAt(self.files, self.folded, i) orelse return;
            const base = if (i == current and self.focused) self.selected_style.over(self.style) else self.style;
            const row = rows.rowRect(area, k);
            buf.fill(row, " ", base);
            const file = self.files[place.group];
            if (place.item) |item| self.renderItem(file.items[item], row, base, buf) else self.renderFile(file, rows.isFolded(self.folded, place.group), row, base, buf);
        }
    }

    fn renderFile(self: DiagnosticsList, file: DiagnosticFile, is_folded: bool, row: Rect, base: Style, buf: *Buffer) void {
        var rest = rows.left(row, if (is_folded) "▸ " else "▾ ", self.meta_style.over(base), buf);
        var i: usize = std.enums.values(Severity).len;
        while (i > 0) {
            i -= 1;
            const severity = std.enums.values(Severity)[i];
            const n = countIn(file, severity);
            if (n == 0) continue;
            var scratch: [32]u8 = undefined;
            const label = std.fmt.bufPrint(&scratch, "{s} {d}", .{ severity.symbol(), n }) catch unreachable;
            rest = rows.right(rest, label, 8, severity.style().over(base), buf);
        }
        rows.cut(rest, file.path, self.path_style.over(base), buf);
    }

    fn renderItem(self: DiagnosticsList, item: Diagnostic, row: Rect, base: Style, buf: *Buffer) void {
        var rest = rows.left(row, "  ", base, buf);
        rest = rows.left(rest, item.severity.symbol(), item.severity.style().over(base), buf);
        rest = rows.left(rest, " ", base, buf);
        var scratch: [48]u8 = undefined;
        const at = std.fmt.bufPrint(&scratch, "{d}:{d}", .{ item.line, item.column }) catch unreachable;
        rest = rows.right(rest, at, 10, self.meta_style.over(base), buf);
        rest = rows.right(rest, item.code, @min(@import("../text.zig").width(item.message), rest.width), self.meta_style.over(base), buf);
        rows.cut(rest, item.message, base, buf);
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

const files = [_]DiagnosticFile{
    .{ .path = "soup.zig", .items = &.{
        .{ .message = "expected u8", .line = 4, .column = 12 },
        .{ .severity = .warning, .message = "never used", .line = 9, .code = "W1" },
    } },
    .{ .path = "tea.zig", .items = &.{.{ .severity = .hint, .message = "could be const", .line = 2 }} },
};

test "diagnostics by file" {
    var folded = [_]bool{ false, true };
    const list: DiagnosticsList = .{ .files = &files, .folded = &folded };
    try testing.expectEqual(1, list.count(.warning));
    try expectRender(testing.allocator, 28, 5, list,
        \\▾ soup.zig           ✗ 1 ▲ 1
        \\  ✗ expected u8         4:12
        \\  ▲ never used        W1 9:1
        \\▸ tea.zig                ○ 1
    );
    try expectRender(testing.allocator, 28, 2, DiagnosticsList{}, "No problems");
}

test "folding, opening and stepping" {
    var folded = [_]bool{ false, false };
    var list: DiagnosticsList = .{ .files = &files, .folded = &folded, .selected = 2 };
    const area: Rect = .init(0, 0, 28, 3);
    try testing.expect(list.handleKey(.{ .code = .enter }, area));
    try testing.expectEqual(rows.Place{ .group = 0, .item = 1 }, list.takeOpened().?);
    try testing.expect(list.step(true, area.height));
    try testing.expectEqual(4, list.selected);
    try testing.expectEqual(2, list.offset);
    try testing.expect(list.step(true, area.height));
    try testing.expectEqual(1, list.selected);
    try testing.expect(list.handleKey(.{ .code = .left }, area));
    try testing.expectEqual(0, list.selected);
    try testing.expect(folded[0]);
    try testing.expect(list.handleMouse(.{ .col = 1, .row = 0, .button = .left, .action = .press }, area));
    try testing.expect(!folded[0]);
}

test "every size" {
    for (0..24) |w| for (0..5) |h| {
        var buf = try Buffer.init(testing.allocator, .init(0, 0, @intCast(w), @intCast(h)));
        defer buf.deinit();
        (DiagnosticsList{ .files = &files }).render(buf.area, &buf);
    };
}
