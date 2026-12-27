//! `FilterBar`: a line such as `status:open price>10 -late`, taken apart
//! into terms.
//!
//! ```zig
//! var terms = self.bar.terms();
//! while (terms.next()) |term| {
//!     const value = if (std.mem.eql(u8, term.field, "price")) order.price else ...;
//!     if (!term.matches(value)) return false;
//! }
//! ```

const TextInput = @import("text_input.zig").TextInput;
const std = @import("std");
const buffer_mod = @import("../buffer.zig");
const event_mod = @import("../event.zig");
const geometry = @import("../geometry.zig");
const rich = @import("../rich.zig");
const style_mod = @import("../style.zig");
const text = @import("../text.zig");

const Buffer = buffer_mod.Buffer;
const Content = rich.Content;
const Key = event_mod.Key;
const MouseEvent = event_mod.MouseEvent;
const Rect = geometry.Rect;
const Style = style_mod.Style;

/// One condition of a query. All of them must hold.
pub const FilterTerm = struct {
    /// Empty for a word on its own.
    field: []const u8 = "",
    operator: Operator = .contains,
    /// Without its quotes.
    value: []const u8,
    /// Written with a `-` in front.
    negated: bool = false,
    /// Where it is in the query.
    start: usize = 0,
    end: usize = 0,

    /// `:`, `=`, `!=`, `<`, `<=`, `>` and `>=`.
    pub const Operator = enum { contains, equal, not_equal, less, less_or_equal, greater, greater_or_equal };

    /// Whether a value of the field meets it. Numbers compare as numbers,
    /// the rest as text, ignoring the case of ASCII letters.
    pub fn matches(self: FilterTerm, actual: []const u8) bool {
        const holds = switch (self.operator) {
            .contains => std.ascii.indexOfIgnoreCase(actual, self.value) != null,
            else => |operator| blk: {
                const a = std.fmt.parseFloat(f64, actual) catch null;
                const b = std.fmt.parseFloat(f64, self.value) catch null;
                const order = if (a != null and b != null) std.math.order(a.?, b.?) else std.ascii.orderIgnoreCase(actual, self.value);
                break :blk switch (operator) {
                    .contains => unreachable,
                    .equal => order == .eq,
                    .not_equal => order != .eq,
                    .less => order == .lt,
                    .less_or_equal => order != .gt,
                    .greater => order == .gt,
                    .greater_or_equal => order != .lt,
                };
            },
        };
        return holds != self.negated;
    }
};

/// Steps through the terms of a query. Text that makes no sense as a
/// condition is taken as a word.
pub const FilterTerms = struct {
    query: []const u8,
    i: usize = 0,

    pub fn next(self: *FilterTerms) ?FilterTerm {
        const q = self.query;
        while (self.i < q.len and std.ascii.isWhitespace(q[self.i])) self.i += 1;
        if (self.i >= q.len) return null;
        const start = self.i;
        var term: FilterTerm = .{ .value = "", .start = start };
        if (q[self.i] == '-' and self.i + 1 < q.len and !std.ascii.isWhitespace(q[self.i + 1])) {
            term.negated = true;
            self.i += 1;
        }
        const name_start = self.i;
        while (self.i < q.len and (std.ascii.isAlphanumeric(q[self.i]) or q[self.i] == '_' or q[self.i] == '.')) self.i += 1;
        const name = q[name_start..self.i];
        const operators = [_]struct { []const u8, FilterTerm.Operator }{
            .{ "!=", .not_equal }, .{ "<=", .less_or_equal }, .{ ">=", .greater_or_equal },
            .{ ":", .contains },   .{ "=", .equal },          .{ "<", .less },
            .{ ">", .greater },
        };
        if (name.len > 0) for (operators) |entry| {
            if (!std.mem.startsWith(u8, q[self.i..], entry[0])) continue;
            self.i += entry[0].len;
            term.field = name;
            term.operator = entry[1];
            break;
        };
        if (term.field.len == 0) self.i = name_start;
        term.value = self.word();
        term.end = self.i;
        return term;
    }

    fn word(self: *FilterTerms) []const u8 {
        const q = self.query;
        if (self.i < q.len and q[self.i] == '"') {
            const end = std.mem.indexOfScalarPos(u8, q, self.i + 1, '"') orelse q.len;
            defer self.i = @min(end + 1, q.len);
            return q[self.i + 1 .. end];
        }
        const start = self.i;
        while (self.i < q.len and !std.ascii.isWhitespace(q[self.i])) self.i += 1;
        return q[start..self.i];
    }
};

pub const FilterBar = struct {
    input: *TextInput,
    /// The fields there are. Others are marked. Empty for any.
    fields: []const []const u8 = &.{},
    focused: bool = false,
    prompt: []const u8 = "/ ",
    style: Style = .{},
    prompt_style: Style = Style.default.withDim(),
    field_style: Style = Style.default.withFg(.blue),
    value_style: Style = Style.default.withFg(.green),
    error_style: Style = Style.default.withFg(.red).withUnderline(),

    pub fn terms(self: *const FilterBar) FilterTerms {
        return .{ .query = self.input.text() };
    }

    fn knows(self: *const FilterBar, field: []const u8) bool {
        if (self.fields.len == 0 or field.len == 0) return true;
        for (self.fields) |name| if (std.ascii.eqlIgnoreCase(name, field)) return true;
        return false;
    }

    /// The first field that is not one of `fields`.
    pub fn unknownField(self: *const FilterBar) ?[]const u8 {
        var it = self.terms();
        while (it.next()) |term| if (!self.knows(term.field)) return term.field;
        return null;
    }

    /// Edits the query. Returns whether the key was consumed.
    pub fn handleKey(self: *FilterBar, key: Key) !bool {
        self.input.focused = self.focused;
        return self.input.handleKey(key);
    }

    pub fn handleMouse(self: *FilterBar, event: MouseEvent, area: Rect) bool {
        return self.input.handleMouse(event, self.inputArea(area));
    }

    fn inputArea(self: *const FilterBar, area: Rect) Rect {
        const w = @min(text.width(self.prompt), area.width);
        return .init(area.x + w, area.y, area.width - w, @min(area.height, 1));
    }

    pub fn cursorPosition(self: *const FilterBar, area: Rect) ?geometry.Position {
        return if (self.focused) self.input.cursorPosition(self.inputArea(area)) else null;
    }

    pub fn render(self: FilterBar, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        _ = buf.setString(area.x, area.y, self.prompt, area.width, self.prompt_style);
        const field = self.inputArea(area);
        self.input.focused = self.focused;
        self.input.scrollToCursor(field.width);
        self.input.render(field, buf);
        // Color the terms where the input drew them.
        const query = self.input.text();
        var it = self.terms();
        while (it.next()) |term| {
            if (term.field.len == 0) continue;
            const name = term.start + @intFromBool(term.negated);
            self.color(field, query, term.start, name + term.field.len, if (self.knows(term.field)) self.field_style else self.error_style, buf);
            self.color(field, query, name + term.field.len, term.end, self.value_style, buf);
        }
    }

    fn color(self: FilterBar, field: Rect, query: []const u8, start: usize, end: usize, st: Style, buf: *Buffer) void {
        const from = @max(text.width(query[0..start]), self.input.offset) - self.input.offset;
        const to = @min(text.width(query[0..end]) -| self.input.offset, field.width);
        if (from < to) buf.restyle(.init(field.x + from, field.y, to - from, 1), st);
    }
};

const testing = std.testing;

test "a query is taken apart" {
    var terms: FilterTerms = .{ .query = " status:open price>=10 -tag:\"no egg\" ramen -late a!=b x: -" };
    const expected = [_]struct { []const u8, FilterTerm.Operator, []const u8, bool }{
        .{ "status", .contains, "open", false }, .{ "price", .greater_or_equal, "10", false },
        .{ "tag", .contains, "no egg", true },   .{ "", .contains, "ramen", false },
        .{ "", .contains, "late", true },        .{ "a", .not_equal, "b", false },
        .{ "x", .contains, "", false },          .{ "", .contains, "-", false },
    };
    for (expected) |want| {
        const term = terms.next().?;
        try testing.expectEqualStrings(want[0], term.field);
        try testing.expectEqual(want[1], term.operator);
        try testing.expectEqualStrings(want[2], term.value);
        try testing.expectEqual(want[3], term.negated);
    }
    try testing.expectEqual(null, terms.next());
}

test "terms compare numbers and text" {
    const more: FilterTerm = .{ .operator = .greater, .value = "9" };
    try testing.expect(more.matches("10") and !more.matches("9"));
    try testing.expect((FilterTerm{ .operator = .equal, .value = "Open" }).matches("open"));
    try testing.expect(!(FilterTerm{ .value = "am", .negated = true }).matches("Ramen"));
}

test "the bar colors its terms and finds unknown fields" {
    var input: TextInput = .init(testing.allocator);
    defer input.deinit();
    var bar: FilterBar = .{ .input = &input, .fields = &.{ "status", "price" }, .focused = true };
    for ("status:new cost>3") |c| _ = try bar.handleKey(.{ .code = .{ .char = c } });
    try testing.expectEqualStrings("cost", bar.unknownField().?);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 12, 1));
    defer buf.deinit();
    bar.render(buf.area, &buf);
    const row = try @import("../testing.zig").rowText(testing.allocator, &buf, 0);
    defer testing.allocator.free(row);
    try testing.expectEqualStrings("/ ew cost>3", row);
    try testing.expectEqual(bar.value_style, buf.getCell(2, 0).style);
    try testing.expectEqual(bar.error_style, buf.getCell(5, 0).style);
    try testing.expectEqual(geometry.Position{ .x = 11, .y = 0 }, bar.cursorPosition(buf.area).?);
}
