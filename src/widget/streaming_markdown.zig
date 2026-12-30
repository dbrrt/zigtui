//! `StreamingMarkdown`: a Markdown document that arrives in pieces, such as
//! the answer of a language model.
//!
//! ```zig
//! try self.answer.append(piece);
//! self.answer.fit(area);
//! // And at the end:
//! try self.answer.finish();
//! ```
//!
//! Markup that is not complete yet is closed or held back, so that no stray
//! `**` shows up and goes away again. The view stays at the end unless the
//! reader has scrolled up. After `fit`, only the last block is read again when
//! text is added.

const Markdown = @import("markdown.zig").Markdown;
const Viewport = @import("../viewport.zig").Viewport;
const std = @import("std");
const buffer_mod = @import("../buffer.zig");
const event_mod = @import("../event.zig");
const geometry = @import("../geometry.zig");
const style_mod = @import("../style.zig");
const syntax = @import("../syntax.zig");

const Buffer = buffer_mod.Buffer;
const Key = event_mod.Key;
const MouseEvent = event_mod.MouseEvent;
const Rect = geometry.Rect;
const Style = style_mod.Style;

const blanks = " \t\r\n";

pub const StreamingMarkdown = struct {
    allocator: std.mem.Allocator,
    /// All that has arrived.
    value: std.ArrayList(u8) = .empty,
    /// What is drawn: the start of `value`, then what closes it.
    shown: std.ArrayList(u8) = .empty,
    source: Source = .{},
    layout: Layout = .{},
    /// First visible row, or null to follow the end.
    at: ?usize = null,
    focused: bool = true,
    /// Whether more is to come. Set by `append` and `finish`.
    streaming: bool = true,
    /// Shown at the end while more is to come.
    streaming_symbol: []const u8 = "▌",
    colors: syntax.Colors = .{},
    style: Style = .{},
    heading_style: Style = Style.default.withBold(),
    code_style: Style = Style.default.withFg(.yellow),
    link_style: Style = Style.default.withFg(.blue).withUnderline(),
    quote_style: Style = Style.default.withDim(),
    marker_style: Style = Style.default.withDim(),
    border_style: Style = Style.default.withDim(),

    /// How far `value` was read.
    const Source = struct {
        /// Bytes that `shown` has from `value`.
        kept: usize = 0,
        /// Where the last line and the last paragraph start.
        line: usize = 0,
        paragraph: usize = 0,
        /// The code block that the last line is in.
        fence: ?Fence = null,
    };

    /// Blocks that no later text can change.
    const Layout = struct {
        width: u16 = 0,
        blocks: std.ArrayList(Markdown.Mark) = .empty,
    };

    pub fn init(allocator: std.mem.Allocator) StreamingMarkdown {
        return .{ .allocator = allocator };
    }

    pub fn deinit(self: *StreamingMarkdown) void {
        self.value.deinit(self.allocator);
        self.shown.deinit(self.allocator);
        self.layout.blocks.deinit(self.allocator);
        self.* = undefined;
    }

    /// All that has arrived, as it was.
    pub fn text(self: *const StreamingMarkdown) []const u8 {
        return self.value.items;
    }

    /// Starts over with an empty document.
    pub fn clear(self: *StreamingMarkdown) void {
        self.value.clearRetainingCapacity();
        self.shown.clearRetainingCapacity();
        self.layout.blocks.clearRetainingCapacity();
        self.source = .{};
        self.at = null;
        self.streaming = true;
    }

    /// Adds a piece. It may end anywhere, also within a character. Without
    /// memory for it nothing changes.
    pub fn append(self: *StreamingMarkdown, piece: []const u8) !void {
        try self.value.ensureUnusedCapacity(self.allocator, piece.len);
        try self.reserve(self.value.items.len + piece.len);
        self.value.appendSliceAssumeCapacity(piece);
        self.streaming = true;
        self.readLines();
        self.update();
    }

    /// Nothing more will come: shows the text as it is.
    pub fn finish(self: *StreamingMarkdown) !void {
        try self.reserve(self.value.items.len);
        self.streaming = false;
        self.update();
    }

    fn reserve(self: *StreamingMarkdown, len: usize) !void {
        try self.shown.ensureTotalCapacity(self.allocator, len + Closers.max + 1 + self.streaming_symbol.len);
    }

    fn readLines(self: *StreamingMarkdown) void {
        const source = &self.source;
        while (std.mem.indexOfScalarPos(u8, self.value.items, source.line, '\n')) |end| {
            const body = std.mem.trim(u8, self.value.items[source.line..end], blanks);
            source.line = end + 1;
            const fence = Fence.of(body);
            if (source.fence) |open| {
                if (fence == null or !fence.?.closes(open)) continue;
                source.fence = null;
                source.paragraph = source.line;
            } else if (fence != null) {
                source.fence = fence;
            } else if (body.len == 0) source.paragraph = source.line;
        }
    }

    /// Brings `shown` up to date. `reserve` has made room.
    fn update(self: *StreamingMarkdown) void {
        const all = self.value.items;
        const source = &self.source;
        var cut = all.len;
        var closers: Closers = .{};
        var symbol: []const u8 = "";
        if (self.streaming) {
            cut -= unfinishedCharacter(all);
            const body = std.mem.trim(u8, all[@min(source.line, cut)..cut], blanks);
            const opens_code = source.fence == null and Fence.of(body) != null;
            // What a line of signs only will become is not known yet.
            if (body.len > 0 and std.mem.indexOfNone(u8, body, "#*-+_~`>|=") == null) cut = source.line;
            if (source.fence == null and !opens_code) cut = closers.find(all[0..cut], source.paragraph);
            // It would become part of a cell, or of the name of the language.
            if (!(opens_code and cut > source.line) and std.mem.indexOfScalar(u8, all[@min(source.line, cut)..cut], '|') == null) symbol = self.streaming_symbol;
        }

        self.shown.shrinkRetainingCapacity(@min(source.kept, cut));
        self.shown.appendSliceAssumeCapacity(all[self.shown.items.len..cut]);
        source.kept = cut;
        self.shown.appendSliceAssumeCapacity(closers.bytes[0..closers.len]);
        if (symbol.len > 0) {
            // Not part of an address either.
            const word = if (std.mem.lastIndexOfAny(u8, self.shown.items, blanks)) |i| i + 1 else 0;
            if (std.mem.indexOf(u8, self.shown.items[word..], "://") != null) self.shown.appendAssumeCapacity(' ');
            self.shown.appendSliceAssumeCapacity(symbol);
        }
        const blocks = &self.layout.blocks;
        while (blocks.items.len > 0 and blocks.items[blocks.items.len - 1].at >= cut) blocks.items.len -= 1;
    }

    /// Finds the blocks for the width of `area`. Call it after adding text and
    /// when the size changes. Without it, all of the text is read for each
    /// frame.
    pub fn fit(self: *StreamingMarkdown, area: Rect) void {
        const blocks = &self.layout.blocks;
        if (self.layout.width != area.width) {
            self.layout.width = area.width;
            blocks.clearRetainingCapacity();
        }
        var last = self.blockBefore(area.width, std.math.maxInt(usize));
        while (self.from(last, last.row).nextBlock(area.width)) |next| {
            last = .{ .at = last.at + next.at, .row = last.row + next.row };
            if (last.at >= self.source.kept) return;
            blocks.append(self.allocator, last) catch return;
        }
    }

    /// The last known block that starts at `row` or above.
    fn blockBefore(self: *const StreamingMarkdown, width: u16, row: usize) Markdown.Mark {
        if (self.layout.width != width) return .{};
        const blocks = self.layout.blocks.items;
        var low: usize = 0;
        var high = blocks.len;
        while (low < high) {
            const mid = low + (high - low) / 2;
            if (blocks[mid].row <= row) low = mid + 1 else high = mid;
        }
        return if (low == 0) .{} else blocks[low - 1];
    }

    /// The document from a block on.
    fn from(self: *const StreamingMarkdown, block: Markdown.Mark, scroll: usize) Markdown {
        return .{
            .content = self.shown.items[block.at..],
            .scroll = scroll - block.row,
            .colors = self.colors,
            .style = self.style,
            .heading_style = self.heading_style,
            .code_style = self.code_style,
            .link_style = self.link_style,
            .quote_style = self.quote_style,
            .marker_style = self.marker_style,
            .border_style = self.border_style,
        };
    }

    /// Rows the document takes at this width.
    pub fn lineCount(self: *const StreamingMarkdown, width: u16) usize {
        const last = self.blockBefore(width, std.math.maxInt(usize));
        return last.row + self.from(last, last.row).lineCount(width);
    }

    fn view(self: *const StreamingMarkdown, area: Rect) Viewport {
        var out: Viewport = .{ .total = self.lineCount(area.width), .height = area.height };
        out.offset = @min(self.at orelse out.maxOffset(), out.maxOffset());
        return out;
    }

    fn scrollTo(self: *StreamingMarkdown, offset: usize, max_offset: usize) void {
        self.at = if (offset >= max_offset) null else offset;
    }

    /// Up, Down, paging, Home and End scroll. At the end it follows the text
    /// again. Returns whether the key was consumed.
    pub fn handleKey(self: *StreamingMarkdown, key: Key, area: Rect) bool {
        if (!self.focused) return false;
        const move = Viewport.Move.fromKey(key) orelse return false;
        const v = self.view(area);
        self.scrollTo(v.scrolled(move), v.maxOffset());
        return true;
    }

    /// The wheel scrolls. Returns whether the event was consumed. For
    /// clicks, see `linkAt`.
    pub fn handleMouse(self: *StreamingMarkdown, event: MouseEvent, area: Rect) bool {
        if (!area.contains(event.position())) return false;
        const v = self.view(area);
        self.scrollTo(event.scrolled(v.offset, v.maxOffset()) orelse return false, v.maxOffset());
        return true;
    }

    /// The address of the link at a position, to open on a click.
    pub fn linkAt(self: *const StreamingMarkdown, pos: geometry.Position, area: Rect) ?[]const u8 {
        return self.visible(area).linkAt(pos, area);
    }

    fn visible(self: *const StreamingMarkdown, area: Rect) Markdown {
        const offset = self.view(area).offset;
        return self.from(self.blockBefore(area.width, offset), offset);
    }

    pub fn render(self: StreamingMarkdown, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        self.visible(area).render(area, buf);
    }
};

const Fence = struct {
    mark: u8,
    len: usize,
    bare: bool,

    fn of(body: []const u8) ?Fence {
        if (body.len < 3 or (body[0] != '`' and body[0] != '~')) return null;
        const n = runLength(body);
        if (n < 3 or std.mem.indexOfScalar(u8, body[n..], '`') != null) return null;
        return .{ .mark = body[0], .len = n, .bare = n == body.len };
    }

    fn closes(self: Fence, open: Fence) bool {
        return self.bare and self.mark == open.mark and self.len >= open.len;
    }
};

fn runLength(s: []const u8) usize {
    var n: usize = 1;
    while (n < s.len and s[n] == s[0]) n += 1;
    return n;
}

/// Bytes at the end that are the start of a character.
fn unfinishedCharacter(s: []const u8) usize {
    for (1..4) |n| {
        if (n > s.len) break;
        const b = s[s.len - n];
        if (b & 0xc0 == 0x80) continue;
        const len = std.unicode.utf8ByteSequenceLength(b) catch return 0;
        return if (len > n) n else 0;
    }
    return 0;
}

/// Signs that close what is open at the end of a paragraph.
const Closers = struct {
    bytes: [max]u8 = undefined,
    len: usize = 0,

    const max = 32;
    const max_ticks = 8;
    /// A bracket that is open for longer than this is not a link.
    const max_link = 400;

    const Open = struct { mark: u8, len: usize, at: usize };

    fn add(self: *Closers, mark: u8, n: usize) void {
        @memset(self.bytes[self.len..][0..n], mark);
        self.len += n;
    }

    /// Reads the paragraph that starts at `start`. Returns how much of `s` to
    /// show before the closing signs.
    fn find(self: *Closers, s: []const u8, start: usize) usize {
        const first = lastPart(s, @min(start, s.len));
        var open: [8]Open = undefined;
        var n: usize = 0;
        var cut = s.len;
        var i = first;
        while (i < s.len) {
            const rest = s[i..];
            const mark = rest[0];
            switch (mark) {
                '\\' => {
                    if (rest.len == 1) {
                        cut = i;
                        break;
                    }
                    i += 2;
                },
                '`' => {
                    const ticks = runLength(rest);
                    if (closingTicks(rest, ticks)) |end| {
                        i += end;
                        continue;
                    }
                    if (ticks > max_ticks) {
                        i += ticks;
                        continue;
                    }
                    // Ticks at the end may be the first of the closing ones.
                    const code = std.mem.trimEnd(u8, rest[ticks..], "`");
                    cut = i;
                    if (std.mem.trim(u8, code, blanks).len > 0) {
                        cut = i + ticks + code.len;
                        self.add('`', ticks);
                    }
                    break;
                },
                '*', '_', '~' => {
                    const run = runLength(rest);
                    const at_end = run == rest.len;
                    defer i += run;
                    if (run > 3) continue;
                    if (i > first and !std.ascii.isWhitespace(s[i - 1])) {
                        const found = for (0..n) |k| {
                            if (open[n - 1 - k].mark == mark and open[n - 1 - k].len == run) break n - 1 - k;
                        } else null;
                        if (found) |k| {
                            n = k;
                            continue;
                        }
                    }
                    if (at_end) {
                        cut = i;
                        break;
                    }
                    if (mark == '~' and run != 2) continue;
                    // In `5*3` and `snake_case` it opens nothing.
                    if (std.ascii.isWhitespace(rest[run]) or (i > first and std.ascii.isAlphanumeric(s[i - 1]))) continue;
                    // The signs of both together would close neither.
                    const nested = for (open[0..n]) |o| {
                        if (o.mark == mark) break true;
                    } else false;
                    if (nested or n == open.len) {
                        cut = i;
                        break;
                    }
                    open[n] = .{ .mark = mark, .len = run, .at = i };
                    n += 1;
                },
                '[' => {
                    const len = linkLength(rest) orelse {
                        if (rest.len > max_link) {
                            i += 1;
                            continue;
                        }
                        cut = if (i > first and s[i - 1] == '!') i - 1 else i;
                        break;
                    };
                    i += @max(len, 1);
                },
                else => i += 1,
            }
        }
        if (self.len == 0 and n > 0) cut = first + std.mem.trimEnd(u8, s[first..cut], blanks).len;
        // There is nothing in the last one yet.
        while (self.len == 0 and n > 0 and open[n - 1].at + open[n - 1].len >= cut) {
            n -= 1;
            cut = first + std.mem.trimEnd(u8, s[first..open[n].at], blanks).len;
        }
        while (n > 0) {
            n -= 1;
            self.add(open[n].mark, open[n].len);
        }
        return cut;
    }

    /// Where the last list item, heading or cell of a paragraph starts.
    fn lastPart(s: []const u8, start: usize) usize {
        var part = start;
        var line = start;
        while (line < s.len) {
            const end = std.mem.indexOfScalarPos(u8, s, line, '\n') orelse s.len;
            const body = std.mem.trimStart(u8, s[line..end], " \t");
            if (startsBlock(body)) part = line;
            if (std.mem.lastIndexOfScalar(u8, s[line..end], '|')) |bar| part = line + bar + 1;
            line = end + 1;
        }
        return part;
    }

    fn startsBlock(body: []const u8) bool {
        if (body.len < 2) return false;
        if (body[0] == '#') return true;
        if (std.mem.indexOfScalar(u8, "-*+", body[0]) != null) return body[1] == ' ';
        const digits = std.mem.indexOfNone(u8, body, "0123456789") orelse return false;
        return digits > 0 and (body[digits] == '.' or body[digits] == ')');
    }

    /// Bytes up to the end of the closing ticks.
    fn closingTicks(rest: []const u8, ticks: usize) ?usize {
        var i = ticks;
        while (std.mem.indexOfScalarPos(u8, rest, i, '`')) |at| {
            const n = runLength(rest[at..]);
            i = at + n;
            if (n == ticks) return i;
        }
        return null;
    }

    /// Bytes of the link at the start, 0 when it is none, and null when that
    /// is not known yet.
    fn linkLength(rest: []const u8) ?usize {
        var brackets: usize = 0;
        const close = for (rest, 0..) |b, i| {
            if (b == '[') brackets += 1;
            if (b == ']') brackets -= 1;
            if (brackets == 0) break i;
        } else return null;
        if (close + 1 == rest.len) return null;
        if (rest[close + 1] != '(') return 0;
        var parens: usize = 0;
        for (rest[close + 1 ..], close + 1..) |b, i| {
            if (b == '(') parens += 1;
            if (b == ')') parens -= 1;
            if (parens == 0) return i + 1;
        }
        return null;
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

fn expectShown(expected: []const u8, arrived: []const u8) !void {
    var doc: StreamingMarkdown = .init(testing.allocator);
    defer doc.deinit();
    doc.streaming_symbol = "";
    try doc.append(arrived);
    try testing.expectEqualStrings(expected, doc.shown.items);
    try doc.finish();
    try testing.expectEqualStrings(arrived, doc.shown.items);
}

test "markup that is not complete is closed or held back" {
    try expectShown("a **bold**", "a **bold");
    try expectShown("a **bold**", "a **bold ");
    try expectShown("a **bold**", "a **bold*");
    try expectShown("a **bold**", "a **bold**");
    try expectShown("a ", "a **");
    try expectShown("**a ~~b~~**", "**a ~~b");
    try expectShown("**a**", "**a *b");
    try expectShown("*see `make`*", "*see `make");
    try expectShown("``a``", "``a`");
    try expectShown("see ", "see [the me");
    try expectShown("see ", "see ![menu](https://a.b");
    try expectShown("see [menu](x) ", "see [menu](x) ");
    try expectShown("list[0] is 5*3 and a_b", "list[0] is 5*3 and a_b");
    try expectShown("- [ ] egg", "- [ ] egg");
    try expectShown("- *a\n- b", "- *a\n- b");
    try expectShown("text\n", "text\n##");
    try expectShown("```zig\na **b", "```zig\na **b");
    try expectShown("|a|b|\n|-|-|\n|**x**", "|a|b|\n|-|-|\n|**x");
    try expectShown("caf", "caf\xc3");
    try expectShown("", "");
}

test "the end is marked and followed until the reader scrolls up" {
    var doc: StreamingMarkdown = .init(testing.allocator);
    defer doc.deinit();
    const area: Rect = .init(0, 0, 12, 3);
    try doc.append("");
    try expectRender(testing.allocator, 12, 3, doc, "▌");
    try doc.append("# Soup\n\nmiso\n\n- **no");
    doc.fit(area);
    try expectRender(testing.allocator, 12, 3, doc, "miso\n\n• no▌");
    try testing.expect(doc.handleKey(.{ .code = .up }, area));
    try testing.expectEqual(1, doc.at);
    try doc.append("ri** see https://a.b\n\nend");
    doc.fit(area);
    try expectRender(testing.allocator, 12, 3, doc, "\nmiso\n");
    try testing.expect(doc.handleMouse(.{ .col = 0, .row = 0, .button = .none, .action = .scroll_down }, area));
    try testing.expect(doc.handleKey(.{ .code = .end }, area));
    try testing.expectEqual(null, doc.at);
    try doc.finish();
    try expectRender(testing.allocator, 12, 3, doc, "  b\n\nend");
}

test "an address does not take in the sign at the end" {
    var doc: StreamingMarkdown = .init(testing.allocator);
    defer doc.deinit();
    try doc.append("https://a.b/c");
    try testing.expectEqualStrings("https://a.b/c", doc.linkAt(.{ .x = 2, .y = 0 }, .init(0, 0, 20, 1)).?);
}

test "in pieces it comes to the same as at once" {
    var prng: std.Random.DefaultPrng = .init(7);
    const random = prng.random();
    var source: [160]u8 = undefined;
    for (0..400) |_| {
        for (&source) |*b| b.* = "a b\n\n\n*_`~[]()<>|-#!1.\\ \th:/>\xc3\xa9"[random.uintLessThan(usize, 31)];
        const width = random.uintAtMost(u16, 14);
        var doc: StreamingMarkdown = .init(testing.allocator);
        defer doc.deinit();
        var at: usize = 0;
        while (at < source.len) {
            const n = @min(random.uintAtMost(usize, 9), source.len - at);
            try doc.append(source[at..][0..n]);
            at += n;
            doc.fit(.init(0, 0, width, 5));
            try testing.expectEqual((Markdown{ .content = doc.shown.items }).lineCount(width), doc.lineCount(width));
        }
        try doc.finish();
        doc.fit(.init(0, 0, width, 5));

        const whole: Markdown = .{ .content = &source, .scroll = random.uintAtMost(usize, 12) };
        doc.at = whole.scroll;
        if (whole.scroll > whole.lineCount(width) -| 5) continue;
        var a = try Buffer.init(testing.allocator, .init(0, 0, width, 5));
        defer a.deinit();
        var b = try Buffer.init(testing.allocator, .init(0, 0, width, 5));
        defer b.deinit();
        whole.render(a.area, &a);
        doc.render(b.area, &b);
        for (a.cells, b.cells) |x, y| {
            try testing.expectEqualStrings(x.bytes(), y.bytes());
            try testing.expect(x.style.eql(y.style));
        }
    }
}
