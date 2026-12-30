//! `Markdown`: a document with headings, lists, tables, code, quotes and
//! links, read-only.
//!
//! It reads the source again for each frame and allocates nothing.

const syntax = @import("../syntax.zig");
const Viewport = @import("../viewport.zig").Viewport;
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

const Span = rich.Span;

pub const Markdown = struct {
    content: []const u8,
    /// First visible row.
    scroll: usize = 0,
    focused: bool = true,
    colors: syntax.Colors = .{},
    style: Style = .{},
    heading_style: Style = Style.default.withBold(),
    code_style: Style = Style.default.withFg(.yellow),
    link_style: Style = Style.default.withFg(.blue).withUnderline(),
    quote_style: Style = Style.default.withDim(),
    marker_style: Style = Style.default.withDim(),
    border_style: Style = Style.default.withDim(),

    /// Pieces of differing style in one paragraph or cell. The text after
    /// the last one is left out.
    pub const max_spans = 256;
    /// Columns of a table past this many are left out.
    pub const max_columns = 16;

    /// Rows the document takes at this width.
    pub fn lineCount(self: Markdown, width: u16) usize {
        var painter: Painter = .{ .md = &self, .area = .init(0, 0, width, 0) };
        painter.document();
        return painter.row;
    }

    /// Where a block starts in the source, and on which row.
    pub const Mark = struct { at: usize = 0, row: usize = 0 };

    /// The first block after the start that stands on its own: the source
    /// from there on looks the same as a document. Text added at the end does
    /// not change what is before it. Null when there is none.
    pub fn nextBlock(self: Markdown, width: u16) ?Mark {
        var painter: Painter = .{ .md = &self, .area = .init(0, 0, width, 0), .one_block = true };
        painter.document();
        return if (painter.stopped) .{ .at = painter.at, .row = painter.row } else null;
    }

    fn view(self: Markdown, area: Rect) Viewport {
        return .{ .total = self.lineCount(area.width), .height = area.height, .offset = self.scroll };
    }

    /// Up, Down, paging, Home and End scroll. Returns whether the key was
    /// consumed.
    pub fn handleKey(self: *Markdown, key: Key, area: Rect) bool {
        if (!self.focused) return false;
        self.scroll = self.view(area).scrolled(Viewport.Move.fromKey(key) orelse return false);
        return true;
    }

    /// The wheel scrolls. Returns whether the event was consumed. For
    /// clicks, see `linkAt`.
    pub fn handleMouse(self: *Markdown, event: MouseEvent, area: Rect) bool {
        if (!area.contains(event.position())) return false;
        self.scroll = event.scrolled(self.scroll, self.view(area).maxOffset()) orelse return false;
        return true;
    }

    /// The address of the link at a position, to open on a click.
    pub fn linkAt(self: Markdown, pos: geometry.Position, area: Rect) ?[]const u8 {
        if (!area.contains(pos)) return null;
        var painter: Painter = .{ .md = &self, .area = area, .hit = pos };
        painter.document();
        return painter.found;
    }

    pub fn render(self: Markdown, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        var painter: Painter = .{ .md = &self, .area = area, .buf = buf };
        painter.document();
    }
};

/// Text of a paragraph, taken apart into spans. `urls` has an address for
/// each span that is part of a link.
const Inline = struct {
    md: *const Markdown,
    spans: [Markdown.max_spans]Span = undefined,
    urls: [Markdown.max_spans][]const u8 = undefined,
    n: usize = 0,

    fn add(self: *Inline, piece: []const u8, st: Style, url: []const u8) void {
        if (piece.len == 0 or self.n == self.spans.len) return;
        self.spans[self.n] = .{ .text = piece, .style = st };
        self.urls[self.n] = url;
        self.n += 1;
    }

    fn line(self: *const Inline) rich.Line {
        return .{ .spans = self.spans[0..self.n] };
    }

    fn parse(self: *Inline, source: []const u8, st: Style, url: []const u8, depth: u8) void {
        var plain: usize = 0;
        var i: usize = 0;
        while (i < source.len) {
            const rest = source[i..];
            const taken: usize = switch (rest[0]) {
                '\\' => if (rest.len > 1 and std.ascii.isPunctuation(rest[1])) blk: {
                    self.add(source[plain..i], st, url);
                    self.add(rest[1..2], st, url);
                    break :blk 2;
                } else 0,
                '\n' => blk: {
                    const before = source[plain..i];
                    const hard = std.mem.endsWith(u8, before, "  ") or std.mem.endsWith(u8, before, "\\");
                    self.add(std.mem.trimEnd(u8, if (std.mem.endsWith(u8, before, "\\")) before[0 .. before.len - 1] else before, " "), st, url);
                    var skip: usize = 1;
                    while (skip < rest.len and (rest[skip] == ' ' or rest[skip] == '\t' or rest[skip] == '>' or rest[skip] == '\r')) skip += 1;
                    if (skip < rest.len) self.add(if (hard) "\n" else " ", st, url);
                    break :blk skip;
                },
                '`' => blk: {
                    const ticks = runLength(rest);
                    const close = findRun(rest, ticks, '`', ticks, false) orelse break :blk 0;
                    self.add(source[plain..i], st, url);
                    self.add(codeText(rest[ticks..close]), self.md.code_style.over(st), url);
                    break :blk close + ticks;
                },
                '*', '_', '~' => blk: {
                    const run = runLength(rest);
                    const mark = rest[0];
                    if (depth == 0 or run > 3 or (mark == '~' and run != 2)) break :blk 0;
                    if (run >= rest.len or std.ascii.isWhitespace(rest[run])) break :blk 0;
                    // `snake_case` is not emphasis.
                    if (mark == '_' and i > 0 and std.ascii.isAlphanumeric(source[i - 1])) break :blk 0;
                    const close = findRun(rest, run, mark, run, true) orelse break :blk 0;
                    self.add(source[plain..i], st, url);
                    var inner = st;
                    if (mark == '~') inner.mods.crossed_out = true else {
                        if (run >= 2) inner.mods.bold = true;
                        if (run != 2) inner.mods.italic = true;
                    }
                    self.parse(rest[run..close], inner, url, depth - 1);
                    break :blk close + run;
                },
                '!', '[' => blk: {
                    const image = rest[0] == '!';
                    const found = parseLink(rest[@intFromBool(image)..]) orelse break :blk 0;
                    if (depth == 0 or url.len > 0) break :blk 0;
                    self.add(source[plain..i], st, url);
                    self.parse(found.label, self.md.link_style.over(st), found.url, depth - 1);
                    break :blk found.len + @intFromBool(image);
                },
                '<' => blk: {
                    const end = std.mem.indexOfAny(u8, rest, "> \n") orelse break :blk 0;
                    if (rest[end] != '>' or std.mem.indexOf(u8, rest[0..end], "://") == null) break :blk 0;
                    self.add(source[plain..i], st, url);
                    self.add(rest[1..end], self.md.link_style.over(st), rest[1..end]);
                    break :blk end + 1;
                },
                'h' => blk: {
                    if (url.len > 0 or !(std.mem.startsWith(u8, rest, "http://") or std.mem.startsWith(u8, rest, "https://"))) break :blk 0;
                    if (i > 0 and std.ascii.isAlphanumeric(source[i - 1])) break :blk 0;
                    const end = std.mem.indexOfAny(u8, rest, " \t\r\n<>|*`") orelse rest.len;
                    const address = std.mem.trimEnd(u8, rest[0..end], ".,;:!?)'\"");
                    self.add(source[plain..i], st, url);
                    self.add(address, self.md.link_style.over(st), address);
                    break :blk address.len;
                },
                else => 0,
            };
            if (taken > 0) {
                i += taken;
                plain = i;
            } else i += if (std.mem.indexOfScalar(u8, "*_~`", rest[0]) != null) runLength(rest) else 1;
        }
        self.add(source[@min(plain, source.len)..], st, url);
    }

    fn runLength(s: []const u8) usize {
        var n: usize = 1;
        while (n < s.len and s[n] == s[0]) n += 1;
        return n;
    }

    /// Where the closing run of exactly `len` marks starts.
    fn findRun(s: []const u8, from: usize, mark: u8, len: usize, emphasis: bool) ?usize {
        var i = from;
        while (std.mem.indexOfScalarPos(u8, s, i, mark)) |at| {
            const n = runLength(s[at..]);
            i = at + n;
            if (n != len) continue;
            if (emphasis) {
                if (std.ascii.isWhitespace(s[at - 1]) or s[at - 1] == '\\') continue;
                if (mark == '_' and i < s.len and std.ascii.isAlphanumeric(s[i])) continue;
            }
            return at;
        }
        return null;
    }

    /// "`` `a` ``" is `a` with its ticks: one blank on each side is dropped.
    fn codeText(s: []const u8) []const u8 {
        return if (s.len > 2 and s[0] == ' ' and s[s.len - 1] == ' ') s[1 .. s.len - 1] else s;
    }

    const Found = struct { label: []const u8, url: []const u8, len: usize };

    /// `[label](url "title")` at the start of `s`.
    fn parseLink(s: []const u8) ?Found {
        if (s.len == 0 or s[0] != '[') return null;
        var open: usize = 0;
        const close = for (s, 0..) |b, i| {
            if (b == '[') open += 1;
            if (b == ']') open -= 1;
            if (open == 0) break i;
        } else return null;
        if (close + 1 >= s.len or s[close + 1] != '(') return null;
        var parens: usize = 0;
        const end = for (s[close + 1 ..], close + 1..) |b, i| {
            if (b == '(') parens += 1;
            if (b == ')') parens -= 1;
            if (parens == 0) break i;
        } else return null;
        const target = std.mem.trim(u8, s[close + 2 .. end], " \n");
        const url = target[0 .. std.mem.indexOfAny(u8, target, " \n") orelse target.len];
        if (url.len == 0) return null;
        return .{ .label = s[1..close], .url = std.mem.trim(u8, url, "<>"), .len = end + 1 };
    }
};

/// Goes through the document row by row, and draws those on screen. Without
/// a buffer it only counts, or looks for the link at `hit`.
const Painter = struct {
    md: *const Markdown,
    area: Rect,
    buf: ?*Buffer = null,
    hit: ?geometry.Position = null,
    found: ?[]const u8 = null,
    row: usize = 0,
    at: usize = 0,
    /// Indentation of the lists the current line is in.
    lists: [8]usize = undefined,
    n_lists: usize = 0,
    /// Stop at the first block that does not depend on those before it.
    one_block: bool = false,
    stopped: bool = false,

    /// The screen row of the current one, if it is visible.
    fn screenY(self: *const Painter) ?u16 {
        if (self.row < self.md.scroll or self.row - self.md.scroll >= self.area.height) return null;
        return self.area.y + @as(u16, @intCast(self.row - self.md.scroll));
    }

    fn done(self: *const Painter) bool {
        if (self.buf == null and self.hit == null) return false;
        return self.row >= self.md.scroll +| self.area.height or self.found != null;
    }

    /// The next line, without moving on.
    fn peek(self: *const Painter) ?[]const u8 {
        if (self.at >= self.md.content.len) return null;
        const end = std.mem.indexOfScalarPos(u8, self.md.content, self.at, '\n') orelse self.md.content.len;
        return std.mem.trimEnd(u8, self.md.content[self.at..end], "\r");
    }

    fn advance(self: *Painter) void {
        self.at = (std.mem.indexOfScalarPos(u8, self.md.content, self.at, '\n') orelse self.md.content.len) + 1;
    }

    fn document(self: *Painter) void {
        var gap = false;
        while (self.peek()) |line| {
            if (self.done()) return;
            const indent = indentOf(line);
            const body = line[@min(indent.bytes, line.len)..];
            if (body.len == 0) {
                self.advance();
                gap = self.row > 0;
                continue;
            }
            if (gap) self.row += 1;
            // A code block may take no rows, and then no blank follows it at
            // the start of a document.
            if (gap and self.one_block and indent.columns == 0 and fenceOf(body) == null) {
                self.stopped = true;
                return;
            }
            gap = false;
            const item = itemMarker(body);
            if (item == null) {
                // A line further left ends the list.
                while (self.n_lists > 0 and indent.columns <= self.lists[self.n_lists - 1]) self.n_lists -= 1;
            }
            const x = @as(u16, @intCast(self.n_lists)) * 2;
            if (fenceOf(body)) |fence| {
                self.code(fence, indent.bytes, x);
            } else if (headingLevel(body)) |level| {
                self.advance();
                var st = self.md.heading_style;
                if (level == 1) st.mods.underline = true;
                self.paragraph(std.mem.trim(u8, body[level..], " #\t"), 0, st, null);
            } else if (isRule(body)) {
                self.advance();
                if (self.screenY()) |y| if (self.buf) |buf| buf.fill(.init(self.area.x, y, self.area.width, 1), "─", self.md.border_style);
                self.row += 1;
            } else if (body[0] == '>') {
                self.quote(x);
            } else if (item) |marker| {
                self.listItem(body, marker, indent.columns);
            } else if (!self.table(x)) {
                self.paragraph(self.collect(.paragraph), x, .{}, null);
            }
        }
    }

    const Indent = struct { columns: usize, bytes: usize };

    fn indentOf(line: []const u8) Indent {
        var columns: usize = 0;
        for (line, 0..) |b, i| switch (b) {
            ' ' => columns += 1,
            '\t' => columns += 4,
            else => return .{ .columns = columns, .bytes = i },
        };
        return .{ .columns = columns, .bytes = line.len };
    }

    fn headingLevel(body: []const u8) ?usize {
        var n: usize = 0;
        while (n < body.len and body[n] == '#') n += 1;
        return if (n > 0 and n <= 6 and (n == body.len or body[n] == ' ')) n else null;
    }

    fn isRule(body: []const u8) bool {
        if (std.mem.indexOfScalar(u8, "-*_", body[0]) == null) return false;
        var n: usize = 0;
        for (body) |b| {
            if (b == body[0]) n += 1 else if (b != ' ') return false;
        }
        return n >= 3;
    }

    const Fence = struct { mark: u8, len: usize, info: []const u8 };

    fn fenceOf(body: []const u8) ?Fence {
        if (body.len < 3 or (body[0] != '`' and body[0] != '~')) return null;
        const n = Inline.runLength(body);
        if (n < 3) return null;
        const info = std.mem.trim(u8, body[n..], " \t");
        if (std.mem.indexOfScalar(u8, info, '`') != null) return null;
        return .{ .mark = body[0], .len = n, .info = info[0 .. std.mem.indexOfAny(u8, info, " ,{") orelse info.len] };
    }

    /// Bytes of a list marker with its blank, or null.
    fn itemMarker(body: []const u8) ?usize {
        if (body.len == 0) return null;
        if (std.mem.indexOfScalar(u8, "-*+", body[0]) != null)
            return if (body.len > 1 and body[1] == ' ' and !isRule(body)) 2 else null;
        var n: usize = 0;
        while (n < body.len and n < 9 and std.ascii.isDigit(body[n])) n += 1;
        if (n == 0 or n + 1 >= body.len or (body[n] != '.' and body[n] != ')') or body[n + 1] != ' ') return null;
        return n + 2;
    }

    /// The source of a paragraph or a quoted one, up to where the next block
    /// starts. Moves behind it.
    fn collect(self: *Painter, kind: enum { paragraph, quote }) []const u8 {
        const start = self.at;
        var end = start;
        var first = true;
        while (self.peek()) |line| : (first = false) {
            const body = std.mem.trim(u8, line, " \t");
            const inner = if (kind == .quote and body.len > 0 and body[0] == '>') std.mem.trim(u8, body[1..], " \t") else body;
            if (inner.len == 0) break;
            if (!first and (fenceOf(body) != null or headingLevel(body) != null or itemMarker(body) != null or isRule(body))) break;
            if (!first and kind == .paragraph and body[0] == '>') break;
            end = self.at + line.len;
            self.advance();
        }
        return self.md.content[@min(start, end)..end];
    }

    fn quote(self: *Painter, x: u16) void {
        const line = std.mem.trim(u8, self.peek().?, " \t");
        const top = self.row;
        if (std.mem.trim(u8, line[1..], " \t>").len == 0) {
            self.advance();
            self.row += 1;
        } else {
            const source = std.mem.trimStart(u8, self.collect(.quote), " \t>");
            self.paragraph(source, x + 2, self.md.quote_style, null);
        }
        // The bar runs along all of its rows.
        const end = self.row;
        self.row = top;
        while (self.row < end) : (self.row += 1) {
            if (self.screenY()) |y| if (self.buf) |buf| {
                if (x < self.area.width) _ = buf.setCell(self.area.x + x, y, "▎", self.md.marker_style);
            };
        }
    }

    fn listItem(self: *Painter, body: []const u8, marker: usize, indent: usize) void {
        while (self.n_lists > 0 and indent < self.lists[self.n_lists - 1]) self.n_lists -= 1;
        if (self.n_lists == 0 or indent > self.lists[self.n_lists - 1]) {
            if (self.n_lists < self.lists.len) {
                self.lists[self.n_lists] = indent;
                self.n_lists += 1;
            }
        }
        const x = @as(u16, @intCast(self.n_lists - 1)) * 2;
        var source = std.mem.trimStart(u8, self.collect(.paragraph), " \t");
        source = std.mem.trimStart(u8, source[@min(marker, source.len)..], " ");
        var symbol: []const u8 = if (std.ascii.isDigit(body[0])) body[0..marker] else "• ";
        for ([_]struct { []const u8, []const u8 }{ .{ "[ ] ", "☐ " }, .{ "[x] ", "☑ " }, .{ "[X] ", "☑ " } }) |box| {
            if (!std.mem.startsWith(u8, source, box[0])) continue;
            source = source[box[0].len..];
            symbol = box[1];
        }
        self.paragraph(source, x + text.width(symbol), .{}, .{ .text = symbol, .x = x });
    }

    const Mark = struct { text: []const u8, x: u16 };

    fn paragraph(self: *Painter, source: []const u8, x: u16, st: Style, mark: ?Mark) void {
        if (mark) |m| if (self.screenY()) |y| if (self.buf) |buf| {
            _ = buf.setString(self.area.x +| m.x, y, m.text, self.area.width -| m.x, self.md.marker_style);
        };
        var parts: Inline = .{ .md = self.md };
        parts.parse(source, st, "", 8);
        var rows = parts.line().wrap(self.area.width -| x, .{});
        const before = self.row;
        while (rows.next()) |part| {
            self.slice(&parts, part, x, self.area.width -| x);
            self.row += 1;
        }
        if (self.row == before) self.row += 1;
    }

    /// Draws part of a row at the column `x`, with its links.
    fn slice(self: *Painter, parts: *const Inline, part: rich.Slice, x: u16, max_width: u16) void {
        const y = self.screenY() orelse return;
        const end = @min(@as(u32, x) + max_width, self.area.width);
        var col: u32 = x;
        var it = part.iterator();
        while (it.next()) |span| {
            if (col >= end) return;
            const url = parts.urls[it.span - 1];
            const w = @min(text.width(span.text), end - col);
            const cells: Rect = .init(self.area.x + @as(u16, @intCast(col)), y, @intCast(w), 1);
            if (self.buf) |buf| {
                _ = buf.setString(cells.x, y, span.text, cells.width, span.style.over(self.md.style));
                if (url.len > 0) buf.setLink(cells, url);
            }
            if (self.hit) |pos| if (url.len > 0 and cells.contains(pos)) {
                self.found = url;
            };
            col += w;
        }
    }

    fn code(self: *Painter, fence: Fence, indent: usize, x: u16) void {
        self.advance();
        const language = syntax.Language.named(fence.info);
        var state: u32 = 0;
        const left = @min(x + 2, self.area.width);
        while (self.peek()) |line| {
            self.advance();
            const body = std.mem.trim(u8, line, " \t");
            if (fenceOf(body)) |close| if (close.mark == fence.mark and close.len >= fence.len and close.info.len == 0) return;
            // Without the blanks the fence itself has.
            const inner = line[@min(indent, indentOf(line).bytes)..];
            const y = self.screenY();
            const area: Rect = .init(self.area.x + left, y orelse 0, self.area.width - left, @intFromBool(y != null and self.buf != null));
            var unused: Buffer = undefined;
            syntax.draw(self.buf orelse &unused, area, inner, &state, .{
                .language = language,
                .colors = self.md.colors,
                .style = (if (language == null) self.md.code_style else Style.default).over(self.md.style),
            });
            self.row += 1;
        }
    }

    /// Steps through the cells of a table row.
    const Cells = struct {
        line: []const u8,
        i: usize = 0,

        fn init(row: []const u8) Cells {
            var line = std.mem.trim(u8, row, " \t\r");
            if (std.mem.startsWith(u8, line, "|")) line = line[1..];
            if (std.mem.endsWith(u8, line, "|") and !std.mem.endsWith(u8, line, "\\|")) line = line[0 .. line.len - 1];
            return .{ .line = line };
        }

        fn next(self: *Cells) ?[]const u8 {
            if (self.i > self.line.len) return null;
            const start = self.i;
            var in_code = false;
            while (self.i < self.line.len) : (self.i += 1) {
                const b = self.line[self.i];
                if (b == '\\') self.i += 1 else if (b == '`') in_code = !in_code else if (b == '|' and !in_code) break;
            }
            const end = @min(self.i, self.line.len);
            self.i = end + 1;
            return std.mem.trim(u8, self.line[start..end], " \t");
        }
    };

    /// Draws a table if there is one here. Its second line tells.
    fn table(self: *Painter, x: u16) bool {
        const header = self.peek().?;
        if (std.mem.indexOfScalar(u8, header, '|') == null) return false;
        var ahead = self.*;
        ahead.advance();
        const rule = ahead.peek() orelse return false;
        if (std.mem.indexOfScalar(u8, rule, '-') == null or std.mem.indexOfNone(u8, rule, "|:- \t") != null) return false;

        var alignments: [Markdown.max_columns]rich.Alignment = undefined;
        var widths: [Markdown.max_columns]u16 = @splat(0);
        var n: usize = 0;
        var marks: Cells = .init(rule);
        while (marks.next()) |mark| {
            if (n == alignments.len) break;
            const right = std.mem.endsWith(u8, mark, ":");
            alignments[n] = if (!right) .left else if (std.mem.startsWith(u8, mark, ":")) .center else .right;
            n += 1;
        }
        // Measure every row first.
        const start = self.at;
        var index: usize = 0;
        while (self.tableRow(index)) |row| : (index += 1) {
            if (index == 1) continue;
            var cells: Cells = .init(row);
            for (widths[0..n]) |*w| {
                var parts: Inline = .{ .md = self.md };
                parts.parse(cells.next() orelse break, .{}, "", 8);
                w.* = @max(w.*, parts.line().width());
            }
        }
        // Take from the widest until it fits, with " │ " between columns.
        const room = self.area.width -| x -| @as(u16, @intCast((n - 1) * 3));
        while (true) {
            var total: u32 = 0;
            var widest: usize = 0;
            for (widths[0..n], 0..) |w, i| {
                total += w;
                if (w > widths[widest]) widest = i;
            }
            if (total <= room or widths[widest] <= 1) break;
            const over: u16 = @intCast(@min(total - room, std.math.maxInt(u16)));
            var second: u16 = 1;
            for (widths[0..n], 0..) |w, i| {
                if (i != widest) second = @max(second, w);
            }
            widths[widest] -= @min(over, @max(1, widths[widest] -| second));
        }

        self.at = start;
        index = 0;
        while (self.tableRow(index)) |row| : (index += 1) {
            defer self.row += 1;
            const y = self.screenY() orelse continue;
            var cells: Cells = .init(row);
            var col = x;
            for (widths[0..n], alignments[0..n], 0..) |w, alignment, i| {
                if (i > 0) {
                    self.border(col, y, if (index == 1) "─┼─" else " │ ");
                    col +|= 3;
                }
                if (index == 1) {
                    if (self.buf) |buf| if (col < self.area.width)
                        buf.fill(.init(self.area.x + col, y, @min(w, self.area.width - col), 1), "─", self.md.border_style);
                } else {
                    var parts: Inline = .{ .md = self.md };
                    parts.parse(cells.next() orelse "", if (index == 0) self.md.heading_style else .{}, "", 8);
                    const line = parts.line();
                    const full = line.width();
                    const shown = line.truncate(if (full > w) w -| 1 else w);
                    self.slice(&parts, shown, rich.alignedX(alignment, .init(col, y, w, 1), @min(full, w)), w);
                    if (full > w) self.border(col + shown.width(), y, "…");
                }
                col +|= w;
            }
        }
        return true;
    }

    /// Takes the next line of a table, or ends it.
    fn tableRow(self: *Painter, index: usize) ?[]const u8 {
        const line = self.peek() orelse return null;
        if (index > 1 and std.mem.indexOfScalar(u8, line, '|') == null) return null;
        self.advance();
        return line;
    }

    fn border(self: *Painter, x: u16, y: u16, symbol: []const u8) void {
        const buf = self.buf orelse return;
        _ = buf.setString(self.area.x +| x, y, symbol, self.area.width -| x, self.md.border_style);
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

const sample =
    \\# Ramen *shop*
    \\Open **every day**, see
    \\the [menu](https://a.b/c "all") or `make`.
    \\
    \\- broth
    \\  1. pork
    \\  2. miso and
    \\     tofu
    \\- [x] egg
    \\
    \\> Slurp
    \\> loudly.
    \\
    \\```zig
    \\const a = 1;
    \\```
    \\---
    \\| Dish | Price |
    \\|:-----|------:|
    \\| Ramen | 12 |
    \\| Tea \| ice | 3 |
;

test "a document" {
    const md: Markdown = .{ .content = sample };
    try expectRender(testing.allocator, 26, 23, md,
        \\Ramen shop
        \\Open every day, see the
        \\menu or make.
        \\
        \\• broth
        \\  1. pork
        \\  2. miso and tofu
        \\☑ egg
        \\
        \\▎ Slurp loudly.
        \\
        \\  const a = 1;
        \\──────────────────────────
        \\Dish      │ Price
        \\──────────┼──────
        \\Ramen     │    12
        \\Tea | ice │     3
    );
    try testing.expectEqual(17, md.lineCount(26));
    const area: Rect = .init(0, 0, 26, 5);
    try testing.expectEqualStrings("https://a.b/c", md.linkAt(.{ .x = 3, .y = 2 }, area).?);
    try testing.expectEqual(null, md.linkAt(.{ .x = 4, .y = 2 }, area));

    var scrolled = md;
    try testing.expect(scrolled.handleKey(.{ .code = .end }, area));
    try testing.expectEqual(12, scrolled.scroll);
    try expectRender(testing.allocator, 26, 2, scrolled, "──────────────────────────\nDish      │ Price");
}

test "styles within a paragraph" {
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 40, 1));
    defer buf.deinit();
    (Markdown{ .content = "a_b_c __d *e*__ ~~f~~ 2 * 3 \\*g http://x.y." }).render(buf.area, &buf);
    const row = try @import("../testing.zig").rowText(testing.allocator, &buf, 0);
    defer testing.allocator.free(row);
    try testing.expectEqualStrings("a_b_c d e f 2 * 3 *g http://x.y.", row);
    try testing.expect(buf.getCell(6, 0).style.mods.bold and !buf.getCell(6, 0).style.mods.italic);
    try testing.expect(buf.getCell(8, 0).style.mods.bold and buf.getCell(8, 0).style.mods.italic);
    try testing.expect(buf.getCell(10, 0).style.mods.crossed_out);
    try testing.expectEqualStrings("http://x.y", buf.linkUrl(buf.getCell(21, 0).link).?);
    try testing.expectEqual(null, buf.linkUrl(buf.getCell(31, 0).link));
}

test "a wide table is cut to fit" {
    try expectRender(testing.allocator, 13, 3, Markdown{ .content = "a|b\n-|-\nlong words|and more" }, "a     │ b\n──────┼──────\nlong… │ and …");
}

test "random input neither fails nor hangs, and the height matches" {
    var random: std.Random.DefaultPrng = .init(3);
    var source: [120]u8 = undefined;
    for (0..1500) |_| {
        for (&source) |*b| b.* = "a b\n\n*_`~[]()<>|-#!1.\\ \th:/>\xc3"[random.random().uintLessThan(usize, 30)];
        const md: Markdown = .{ .content = &source };
        const width = random.random().uintAtMost(u16, 12);
        var buf = try Buffer.init(testing.allocator, .init(0, 0, width, 6));
        defer buf.deinit();
        md.render(buf.area, &buf);
        var painter: Painter = .{ .md = &md, .area = .init(0, 0, width, 1000), .hit = .{ .x = 999, .y = 0 } };
        painter.document();
        try testing.expectEqual(md.lineCount(width), painter.row);
    }
}
