//! `DiagnosticSnippet`: one error with the code it is about, and a note
//! under the exact place, as modern compilers print it.

const Severity = @import("diagnostics_list.zig").Severity;
const syntax = @import("../syntax.zig");
const text = @import("../text.zig");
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
pub const DiagnosticSnippet = struct {
    severity: Severity = .@"error",
    code: []const u8 = "",
    message: []const u8,
    /// Such as `src/main.zig:4:12`.
    location: []const u8 = "",
    lines: []const Line = &.{},
    /// What to do about it, under the code.
    help: []const u8 = "",
    language: ?*const syntax.Language = null,
    colors: syntax.Colors = .{},
    tab_width: u16 = 4,
    style: Style = .{},
    message_style: Style = Style.default.withBold(),
    gutter_style: Style = Style.default.withDim(),
    note_style: Style = Style.default.withFg(.cyan),

    pub const Line = struct {
        number: usize,
        text: []const u8,
        labels: []const Label = &.{},
    };

    pub const Label = struct {
        /// Bytes of the line, from and up to.
        start: usize,
        end: usize,
        text: []const u8 = "",
        /// The place itself, and not one that explains it.
        primary: bool = true,
    };

    /// Rows it needs to show everything.
    pub fn height(self: DiagnosticSnippet) usize {
        var n: usize = 1 + @as(usize, @intFromBool(self.location.len > 0)) + @intFromBool(self.help.len > 0);
        for (self.lines) |line| n += 1 + line.labels.len;
        return n;
    }

    fn numberWidth(self: DiagnosticSnippet) u16 {
        var most: usize = 0;
        for (self.lines) |line| most = @max(most, line.number);
        return @intCast(std.fmt.count("{d}", .{most}));
    }

    pub fn render(self: DiagnosticSnippet, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const accent = self.severity.style().withBold().over(self.style);
        const quiet = self.gutter_style.over(self.style);
        const digits = self.numberWidth();

        var rest = rows.left(rows.rowRect(area, 0), @tagName(self.severity), accent, buf);
        if (self.code.len > 0) {
            rest = rows.left(rest, "[", accent, buf);
            rest = rows.left(rest, self.code, accent, buf);
            rest = rows.left(rest, "]", accent, buf);
        }
        rest = rows.left(rest, ": ", self.style, buf);
        rows.cut(rest, self.message, self.message_style.over(self.style), buf);

        var k: usize = 1;
        if (self.location.len > 0 and k < area.height) {
            rest = rows.left(skip(rows.rowRect(area, k), digits), "→ ", quiet, buf);
            rows.cut(rest, self.location, quiet, buf);
            k += 1;
        }
        var state: u32 = 0;
        for (self.lines) |line| {
            if (k >= area.height) return;
            const row = rows.rowRect(area, k);
            var scratch: [24]u8 = undefined;
            const number = std.fmt.bufPrint(&scratch, "{d}", .{line.number}) catch unreachable;
            _ = rows.left(skip(row, digits - @as(u16, @intCast(number.len))), number, quiet, buf);
            const code = rows.left(skip(row, digits), " │ ", quiet, buf);
            syntax.draw(buf, code, line.text, &state, .{ .language = self.language, .colors = self.colors, .style = self.style, .tab_width = self.tab_width });
            k += 1;
            for (line.labels) |label| {
                if (k >= area.height) return;
                _ = rows.left(skip(rows.rowRect(area, k), digits), " │ ", quiet, buf);
                self.renderLabel(line.text, label, .init(code.x, area.y + @as(u16, @intCast(k)), code.width, 1), buf);
                k += 1;
            }
        }
        if (self.help.len == 0 or k >= area.height) return;
        rest = rows.left(skip(rows.rowRect(area, k), digits), " = ", quiet, buf);
        rows.cut(rest, self.help, self.style, buf);
    }

    fn renderLabel(self: DiagnosticSnippet, line: []const u8, label: Label, row: Rect, buf: *Buffer) void {
        const st = (if (label.primary) self.severity.style().withBold() else self.note_style).over(self.style);
        const from = syntax.lineWidth(line[0..@min(label.start, line.len)], self.tab_width);
        // Something is always marked, also behind the end of the line.
        const to = @max(syntax.lineWidth(line[0..@min(@max(label.end, label.start), line.len)], self.tab_width), from + 1);
        if (from >= row.width) return;
        const marked: Rect = .init(row.x + @as(u16, @intCast(from)), row.y, @intCast(@min(to, row.width) - from), 1);
        buf.fill(marked, if (label.primary) "^" else "─", st);
        const rest = skip(row, @intCast(@min(to + 1, row.width)));
        if (label.text.len > 0) rows.cut(rest, label.text, st, buf);
    }

    fn skip(row: Rect, columns: u16) Rect {
        const n = @min(columns, row.width);
        return .init(row.x + n, row.y, row.width - n, 1);
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

const sample: DiagnosticSnippet = .{
    .code = "E12",
    .message = "expected u8, found u32",
    .location = "soup.zig:10:9",
    .lines = &.{
        .{ .number = 9, .text = "const n: u32 = 2;", .labels = &.{.{ .start = 9, .end = 12, .text = "a u32", .primary = false }} },
        .{ .number = 10, .text = "\tcook(n);", .labels = &.{.{ .start = 6, .end = 7, .text = "here" }} },
    },
    .help = "use @intCast",
};

test "marks are under the code, also after a tab" {
    try testing.expectEqual(7, sample.height());
    try expectRender(testing.allocator, 36, 7, sample,
        \\error[E12]: expected u8, found u32
        \\  → soup.zig:10:9
        \\ 9 │ const n: u32 = 2;
        \\   │          ─── a u32
        \\10 │     cook(n);
        \\   │          ^ here
        \\   = use @intCast
    );
}

test "labels outside the line and every size" {
    const odd: DiagnosticSnippet = .{ .message = "?", .lines = &.{.{ .number = 1, .text = "ab", .labels = &.{ .{ .start = 9, .end = 3 }, .{ .start = 2, .end = 2, .text = "end" } } }} };
    try expectRender(testing.allocator, 12, 4, odd, "error: ?\n1 │ ab\n  │   ^\n  │   ^ end");
    for (0..24) |w| for (0..8) |h| {
        var buf = try Buffer.init(testing.allocator, .init(0, 0, @intCast(w), @intCast(h)));
        defer buf.deinit();
        sample.render(buf.area, &buf);
    };
}
