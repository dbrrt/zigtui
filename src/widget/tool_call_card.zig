//! `ToolCallCard`: one call of a tool by an agent, with what it was given,
//! how it went and what came back.
//!
//! Closed it is one row. `height` says how many it takes when open.

const Spinner = @import("spinner.zig").Spinner;
const std = @import("std");
const buffer_mod = @import("../buffer.zig");
const event_mod = @import("../event.zig");
const format = @import("../format.zig");
const geometry = @import("../geometry.zig");
const rich = @import("../rich.zig");
const style_mod = @import("../style.zig");
const syntax = @import("../syntax.zig");
const text = @import("../text.zig");

const Buffer = buffer_mod.Buffer;
const Content = rich.Content;
const Key = event_mod.Key;
const MouseEvent = event_mod.MouseEvent;
const Rect = geometry.Rect;
const Style = style_mod.Style;

pub const ToolCallCard = struct {
    name: []const u8,
    /// The call in a few words, such as a path or a command.
    summary: []const u8 = "",
    status: Status = .running,
    elapsed_ms: ?u64 = null,
    /// What the tool was given, in full.
    input: []const u8 = "",
    /// The language of `input`, for its colors.
    language: ?*const syntax.Language = null,
    /// What came back. While the tool runs, make it longer.
    output: []const u8 = "",
    expanded: bool = false,
    focused: bool = false,
    /// Rows of the input, from its start, and of the output, up to its end.
    max_input_rows: u16 = 8,
    max_output_rows: u16 = 10,
    /// Advanced by `tick`.
    counter: usize = 0,
    colors: syntax.Colors = .{},
    style: Style = .{},
    name_style: Style = Style.default.withBold(),
    summary_style: Style = Style.default.withDim(),
    output_style: Style = .{},
    border_style: Style = Style.default.withDim(),
    focused_style: Style = Style.default.withReverse(),
    success_style: Style = Style.default.withFg(.green),
    error_style: Style = Style.default.withFg(.red),
    warning_style: Style = Style.default.withFg(.yellow),
    expanded_symbol: []const u8 = "▾",
    collapsed_symbol: []const u8 = "▸",

    pub const Status = enum {
        /// Waiting for its turn, or for permission.
        pending,
        running,
        success,
        failure,
        /// The user did not allow it.
        denied,
    };

    /// Advances the animation. Call this from your `.tick` handler.
    pub fn tick(self: *ToolCallCard) void {
        self.counter +%= 1;
    }

    fn hasBody(self: *const ToolCallCard) bool {
        return self.input.len > 0 or self.output.len > 0;
    }

    /// Lines of a text, of which some are shown.
    const Part = struct {
        lines: []const u8 = "",
        shown: u16 = 0,
        hidden: usize = 0,

        fn rows(self: Part) u16 {
            return self.shown +| @intFromBool(self.hidden > 0);
        }
    };

    fn part(source: []const u8, max_rows: u16, comptime end: enum { first, last }) Part {
        const lines = std.mem.trimEnd(u8, source, "\r\n");
        if (lines.len == 0) return .{};
        const total = std.mem.count(u8, lines, "\n") + 1;
        const shown: u16 = @intCast(@min(total, max_rows));
        var out: Part = .{ .lines = lines, .shown = shown, .hidden = total - shown };
        if (end == .last and out.hidden > 0) {
            var start = lines.len;
            for (0..shown) |_| start = std.mem.lastIndexOfScalar(u8, lines[0..start], '\n').?;
            out.lines = if (shown == 0) "" else lines[start + 1 ..];
        }
        return out;
    }

    fn inputPart(self: *const ToolCallCard) Part {
        return part(self.input, self.max_input_rows, .first);
    }

    fn outputPart(self: *const ToolCallCard) Part {
        return part(self.output, self.max_output_rows, .last);
    }

    /// Rows it takes now.
    pub fn height(self: ToolCallCard) u16 {
        if (!self.expanded) return 1;
        const input = self.inputPart().rows();
        const output = self.outputPart().rows();
        return 1 +| input +| output +| @intFromBool(input > 0 and output > 0);
    }

    /// Enter and Space toggle, Right opens and Left closes. Returns whether
    /// the key was consumed.
    pub fn handleKey(self: *ToolCallCard, key: Key) bool {
        if (!self.focused or !self.hasBody()) return false;
        if (key.is(.enter) or key.matches(' ', .{})) {
            self.expanded = !self.expanded;
        } else if (key.is(.right)) {
            self.expanded = true;
        } else if (key.is(.left)) {
            self.expanded = false;
        } else return false;
        return true;
    }

    /// A left press on the first row toggles. Returns whether the event was
    /// consumed. `area` is the one passed to `render`.
    pub fn handleMouse(self: *ToolCallCard, event: MouseEvent, area: Rect) bool {
        if (!event.isLeft(.press) or !area.contains(event.position()) or event.row != area.y or !self.hasBody()) return false;
        self.expanded = !self.expanded;
        return true;
    }

    pub fn render(self: ToolCallCard, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        self.renderHead(.init(area.x, area.y, area.width, 1), buf);
        if (!self.expanded) return;

        // A line at the left holds the rest together.
        var rest: Rect = .init(area.x, area.y + 1, area.width, @min(area.height, self.height()) - 1);
        for (rest.y..rest.bottom()) |y| _ = buf.setString(rest.x, @intCast(y), "│", rest.width, self.border_style);
        const indent = @min(rest.width, 2);
        rest = .init(rest.x + indent, rest.y, rest.width - indent, rest.height);

        const input = self.inputPart();
        var lines = std.mem.splitScalar(u8, input.lines, '\n');
        var state: u32 = 0;
        for (0..input.shown) |_| {
            const row = takeRow(&rest) orelse return;
            syntax.draw(buf, row, std.mem.trimEnd(u8, lines.next().?, "\r"), &state, .{ .language = self.language, .colors = self.colors, .style = self.style });
        }
        if (input.hidden > 0) self.renderHidden(input.hidden, "more", takeRow(&rest) orelse return, buf);

        const output = self.outputPart();
        if (input.rows() > 0 and output.rows() > 0) _ = takeRow(&rest) orelse return;
        if (output.hidden > 0) self.renderHidden(output.hidden, "earlier", takeRow(&rest) orelse return, buf);
        lines = std.mem.splitScalar(u8, output.lines, '\n');
        for (0..output.shown) |_| {
            const row = takeRow(&rest) orelse return;
            (Content{ .text = std.mem.trimEnd(u8, lines.next().?, "\r") }).draw(row, buf, self.output_style.over(self.style), .left, "…");
        }
    }

    fn takeRow(rest: *Rect) ?Rect {
        if (rest.height == 0) return null;
        const row: Rect = .init(rest.x, rest.y, rest.width, 1);
        rest.y += 1;
        rest.height -= 1;
        return row;
    }

    fn renderHidden(self: *const ToolCallCard, n: usize, comptime which: []const u8, row: Rect, buf: *Buffer) void {
        var scratch: [64]u8 = undefined;
        const note = std.fmt.bufPrint(&scratch, "… {d} " ++ which ++ " {s}", .{ n, if (n == 1) "line" else "lines" }) catch unreachable;
        _ = buf.setString(row.x, row.y, note, row.width, self.border_style);
    }

    fn renderHead(self: *const ToolCallCard, row: Rect, buf: *Buffer) void {
        const base = if (self.focused) self.focused_style.over(self.style) else self.style;
        buf.fill(row, " ", base);
        var x = switch (self.status) {
            .pending => buf.setString(row.x, row.y, "○", row.width, base),
            .denied => buf.setString(row.x, row.y, "⊘", row.width, self.warning_style.over(base)),
            .running, .success, .failure => x: {
                const spinner: Spinner = .{
                    .counter = self.counter,
                    .style = base,
                    .success_style = self.success_style.over(base),
                    .error_style = self.error_style.over(base),
                    .state = switch (self.status) {
                        .success => .success,
                        .failure => .failure,
                        else => .running,
                    },
                };
                spinner.render(row, buf);
                break :x row.x + @min(row.width, spinner.width());
            },
        };

        // The right side first, since the summary gets what is left.
        var right = row.right();
        var scratch: [32]u8 = undefined;
        const elapsed = if (self.elapsed_ms) |ms| format.duration(ms, &scratch) else "";
        const arrow = if (!self.hasBody()) "" else if (self.expanded) self.expanded_symbol else self.collapsed_symbol;
        const name_end = x +| 1 +| text.width(self.name);
        for ([_][]const u8{ arrow, elapsed }) |label| {
            const w = text.width(label);
            if (w == 0 or name_end +| w +| 1 > right) continue;
            right -= w;
            _ = buf.setString(right, row.y, label, w, self.summary_style.over(base));
            right -= 1;
        }

        x = @min(x + 1, right);
        (Content{ .text = self.name }).draw(.init(x, row.y, right - x, 1), buf, self.name_style.over(base), .left, "…");
        x = @min(name_end +| 1, right);
        const summary = self.summary[0 .. std.mem.indexOfScalar(u8, self.summary, '\n') orelse self.summary.len];
        // A letter or two would say nothing.
        if (right - x >= @min(text.width(summary), 4)) (Content{ .text = summary }).draw(.init(x, row.y, right - x, 1), buf, self.summary_style.over(base), .left, "…");
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "a call opens to show its input and the end of its output" {
    var card: ToolCallCard = .{
        .name = "Shell",
        .summary = "zig build test",
        .status = .failure,
        .elapsed_ms = 65_000,
        .input = "zig build test\n",
        .output = "one\ntwo\nthree\nfour\n",
        .max_output_rows = 2,
        .focused = true,
    };
    const area: Rect = .init(0, 0, 26, 8);
    try expectRender(testing.allocator, 26, 1, card, "✗ Shell zig buil… 1m 05s ▸");
    try testing.expectEqual(1, card.height());
    try testing.expect(card.handleMouse(.{ .col = 3, .row = 0, .button = .left, .action = .press }, area));
    try testing.expectEqual(6, card.height());
    try expectRender(testing.allocator, 26, 7, card,
        \\✗ Shell zig buil… 1m 05s ▾
        \\│ zig build test
        \\│
        \\│ … 2 earlier lines
        \\│ three
        \\│ four
    );
    try testing.expect(!card.handleMouse(.{ .col = 3, .row = 2, .button = .left, .action = .press }, area));
    try testing.expect(card.handleKey(.{ .code = .left }));
    try testing.expect(!card.expanded);
    try testing.expect(!card.handleKey(.{ .code = .down }));
}

test "without a body there is nothing to open" {
    var card: ToolCallCard = .{ .name = "Read", .summary = "menu.md\nmore", .status = .pending, .focused = true };
    try testing.expect(!card.handleKey(.{ .code = .enter }));
    try expectRender(testing.allocator, 20, 1, card, "○ Read menu.md");
    card.status = .denied;
    try expectRender(testing.allocator, 8, 1, card, "⊘ Read");
    try expectRender(testing.allocator, 4, 1, card, "⊘ R…");
}

test "every size and limit" {
    var card: ToolCallCard = .{ .name = "Edit", .input = "a\nb\nc", .output = "d\n\ne", .expanded = true, .elapsed_ms = 5 };
    for (0..5) |rows| {
        card.max_input_rows = @intCast(rows);
        card.max_output_rows = @intCast(rows);
        for (0..12) |w| for (0..12) |h| {
            var buf = try Buffer.init(testing.allocator, .init(0, 0, @intCast(w), @intCast(h)));
            defer buf.deinit();
            card.render(buf.area, &buf);
        };
    }
}
