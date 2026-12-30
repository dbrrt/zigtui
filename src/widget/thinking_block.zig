//! `ThinkingBlock`: a model's chain of thought, folded to one row or open
//! beside a vertical rule.
//!
//! While `thinking` is true, a spinner turns and new lines scroll into view.

const Spinner = @import("spinner.zig").Spinner;
const Viewport = @import("../viewport.zig").Viewport;
const std = @import("std");
const buffer_mod = @import("../buffer.zig");
const event_mod = @import("../event.zig");
const format = @import("../format.zig");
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

pub const ThinkingBlock = struct {
    /// The reasoning text so far.
    content: []const u8 = "",
    /// Overrides `"Thinking…"` and `"Thought"`.
    label: []const u8 = "",
    thinking: bool = false,
    tokens: ?u64 = null,
    elapsed_ms: ?u64 = null,
    expanded: bool = false,
    focused: bool = false,
    /// Most rows of reasoning shown at once when open.
    max_rows: u16 = 6,
    /// First visible wrapped row when open. Null is the end while `thinking`,
    /// and the start after it.
    scroll: ?usize = null,
    /// Advanced by `tick`.
    counter: usize = 0,
    style: Style = .{},
    title_style: Style = Style.default.withItalic(),
    meta_style: Style = Style.default.withDim(),
    quote_style: Style = Style.default.withDim(),
    border_style: Style = Style.default.withDim(),
    focused_style: Style = Style.default.withReverse(),
    done_symbol: []const u8 = "✦",
    expanded_symbol: []const u8 = "▾",
    collapsed_symbol: []const u8 = "▸",

    /// Advances the spinner while `thinking` is true.
    pub fn tick(self: *ThinkingBlock) void {
        self.counter +%= 1;
    }

    fn hasBody(self: *const ThinkingBlock) bool {
        return std.mem.trim(u8, self.content, " \t\r\n").len > 0;
    }

    fn bodyWidth(width: u16) u16 {
        return width -| 2;
    }

    fn wrappedCount(source: []const u8, width: u16) usize {
        const trimmed = std.mem.trimEnd(u8, source, "\r\n");
        if (trimmed.len == 0) return 0;
        var n: usize = 0;
        var it = text.wrap(trimmed, @max(width, 1));
        while (it.next()) |_| n += 1;
        return n;
    }

    /// Rows it takes at `width`.
    pub fn height(self: ThinkingBlock, width: u16) u16 {
        if (!self.expanded or !self.hasBody() or self.max_rows == 0) return 1;
        const total = wrappedCount(self.content, bodyWidth(width));
        const shown: u16 = @intCast(@min(total, self.max_rows));
        return 1 +| shown;
    }

    fn bodyViewport(self: *const ThinkingBlock, area: Rect) Viewport {
        const rows = @min(area.height -| 1, self.max_rows);
        const total = wrappedCount(self.content, bodyWidth(area.width));
        var v: Viewport = .{ .total = total, .height = rows };
        v.offset = @min(self.scroll orelse if (self.thinking) v.maxOffset() else 0, v.maxOffset());
        return v;
    }

    /// At the end it follows new text again.
    fn scrollTo(self: *ThinkingBlock, offset: usize, v: Viewport) void {
        self.scroll = if (self.thinking and offset == v.maxOffset()) null else offset;
    }

    /// Enter and Space toggle, Right opens, Left closes, and Up/Down/Page keys
    /// scroll the reasoning when open. Returns whether the key was consumed.
    pub fn handleKey(self: *ThinkingBlock, key: Key, area: Rect) bool {
        if (!self.focused or !self.hasBody()) return false;
        if (key.is(.enter) or key.matches(' ', .{})) {
            self.expanded = !self.expanded;
            return true;
        }
        if (key.is(.right)) {
            if (self.expanded) return false;
            self.expanded = true;
            return true;
        }
        if (key.is(.left)) {
            if (!self.expanded) return false;
            self.expanded = false;
            return true;
        }
        if (!self.expanded) return false;
        const move = Viewport.Move.fromKey(key) orelse return false;
        const v = self.bodyViewport(area);
        if (v.maxOffset() == 0) return false;
        self.scrollTo(v.scrolled(move), v);
        return true;
    }

    /// A left press on the header toggles, and the wheel scrolls when open.
    /// Returns whether the event was consumed.
    pub fn handleMouse(self: *ThinkingBlock, event: MouseEvent, area: Rect) bool {
        if (!area.contains(event.position()) or !self.hasBody()) return false;
        if (event.isLeft(.press) and event.row == area.y) {
            self.expanded = !self.expanded;
            return true;
        }
        if (!self.expanded or area.height <= 1) return false;
        const v = self.bodyViewport(area);
        self.scrollTo(event.scrolled(v.offset, v.maxOffset()) orelse return false, v);
        return true;
    }

    pub fn render(self: ThinkingBlock, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        self.renderHead(.init(area.x, area.y, area.width, 1), buf);
        if (!self.expanded or !self.hasBody() or area.height <= 1 or self.max_rows == 0) return;

        const w = bodyWidth(area.width);
        const v = self.bodyViewport(area);
        const shown: u16 = @intCast(@min(v.total, v.height));
        if (shown == 0) return;

        for (0..shown) |k| {
            const y = area.y + 1 + @as(u16, @intCast(k));
            _ = buf.setString(area.x, y, "│", area.width, self.border_style.over(self.style));
        }
        if (w == 0) return;

        var rows = text.wrap(std.mem.trimEnd(u8, self.content, "\r\n"), w);
        for (0..v.offset) |_| _ = rows.next();
        const body_st = self.quote_style.over(self.style);
        for (0..shown) |k| {
            const line = rows.next() orelse break;
            const y = area.y + 1 + @as(u16, @intCast(k));
            const end = buf.setString(area.x + 2, y, line, w, body_st);
            if (rows.hyphen and end < area.right()) {
                _ = buf.setString(end, y, "-", area.right() - end, body_st);
            }
        }
    }

    fn renderHead(self: *const ThinkingBlock, row: Rect, buf: *Buffer) void {
        const base = if (self.focused) self.focused_style.over(self.style) else self.style;
        buf.fill(row, " ", base);

        var x = if (self.thinking) blk: {
            const spinner: Spinner = .{ .counter = self.counter, .style = base };
            spinner.render(row, buf);
            break :blk row.x + @min(row.width, spinner.width());
        } else buf.setString(row.x, row.y, self.done_symbol, row.width, self.meta_style.over(base));

        const heading = if (self.label.len > 0)
            self.label
        else if (self.thinking)
            "Thinking…"
        else
            "Thought";

        var right = row.right();
        const arrow = if (!self.hasBody()) "" else if (self.expanded) self.expanded_symbol else self.collapsed_symbol;
        var tok_buf: [32]u8 = undefined;
        var tok_label_buf: [40]u8 = undefined;
        const tok_text = if (self.tokens) |t|
            std.fmt.bufPrint(&tok_label_buf, "{s} tok", .{format.compact(@floatFromInt(t), &tok_buf)}) catch ""
        else
            "";
        var dur_buf: [32]u8 = undefined;
        const dur_text = if (self.elapsed_ms) |ms| format.duration(ms, &dur_buf) else "";

        const min_left = x +| 1 +| @min(text.width(heading), 4);
        for ([_][]const u8{ arrow, dur_text, tok_text }) |piece| {
            const pw = text.width(piece);
            if (pw == 0 or min_left +| pw +| 1 > right) continue;
            right -= pw;
            _ = buf.setString(right, row.y, piece, pw, self.meta_style.over(base));
            right -= 1;
        }

        x = @min(x + 1, right);
        if (right > x) {
            (Content{ .text = heading }).draw(.init(x, row.y, right - x, 1), buf, self.title_style.over(base), .left, "…");
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "thinking block folds, opens and scrolls" {
    var block: ThinkingBlock = .{
        .content = "Check order 7.\nCompare stock.\nSend reply.",
        .tokens = 420,
        .elapsed_ms = 3_000,
        .max_rows = 2,
        .focused = true,
    };
    const area: Rect = .init(0, 0, 28, 4);
    try expectRender(testing.allocator, 28, 1, block, "✦ Thought       420 tok 3s ▸");
    try testing.expectEqual(1, block.height(28));
    try testing.expect(block.handleKey(.{ .code = .enter }, area));
    try testing.expectEqual(3, block.height(28));
    try expectRender(testing.allocator, 28, 3, block,
        \\✦ Thought       420 tok 3s ▾
        \\│ Check order 7.
        \\│ Compare stock.
    );
    try testing.expect(block.handleKey(.{ .code = .down }, area));
    try expectRender(testing.allocator, 28, 3, block,
        \\✦ Thought       420 tok 3s ▾
        \\│ Compare stock.
        \\│ Send reply.
    );
    try testing.expect(block.handleMouse(.{ .col = 2, .row = 0, .button = .left, .action = .press }, area));
    try testing.expect(!block.expanded);
}

test "every size" {
    const block: ThinkingBlock = .{
        .content = "First step of reasoning\nSecond step",
        .thinking = true,
        .expanded = true,
        .tokens = 1500,
        .elapsed_ms = 900,
    };
    for (0..16) |w| for (0..8) |h| {
        var buf = try Buffer.init(testing.allocator, .init(0, 0, @intCast(w), @intCast(h)));
        defer buf.deinit();
        block.render(buf.area, &buf);
    };
}

test "it follows the end until the reader scrolls up" {
    var block: ThinkingBlock = .{ .content = "a\nb\nc", .thinking = true, .expanded = true, .max_rows = 1, .focused = true };
    const area: Rect = .init(0, 0, 14, 2);
    try expectRender(testing.allocator, 14, 2, block, "⠋ Thinking…  ▾\n│ c");
    try testing.expect(block.handleKey(.{ .code = .up }, area));
    block.content = "a\nb\nc\nd";
    try expectRender(testing.allocator, 14, 2, block, "⠋ Thinking…  ▾\n│ b");
    try testing.expect(block.handleKey(.{ .code = .end }, area));
    try testing.expectEqual(null, block.scroll);
}
