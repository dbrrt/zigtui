//! Source code in color: a small lexer interface, and lexers for Zig, JSON
//! and shell.
//!
//! A `Language` reads one line at a time. To add one, write its `next`:
//!
//! ```zig
//! fn next(line: []const u8, at: usize, state: *u32) zui.syntax.Token {
//!     if (line[at] == '#') return .{ .end = line.len, .kind = .comment };
//!     return .{ .end = at + 1 };
//! }
//! const ini: zui.syntax.Language = .{ .name = "ini", .next = next };
//! ```

const std = @import("std");
const buffer_mod = @import("buffer.zig");
const geometry = @import("geometry.zig");
const rich = @import("rich.zig");
const style_mod = @import("style.zig");
const text_mod = @import("text.zig");

const Buffer = buffer_mod.Buffer;
const Rect = geometry.Rect;
const Style = style_mod.Style;

pub const Kind = enum { plain, keyword, type, builtin, function, string, number, comment, key, punctuation };

pub const Token = struct {
    /// Where the token ends in the line.
    end: usize,
    kind: Kind = .plain,
};

pub const Language = struct {
    name: []const u8,
    /// The token at `at`, which is inside the line. `state` starts at 0, and
    /// is kept from one line to the next.
    next: *const fn (line: []const u8, at: usize, state: *u32) Token,
    /// Whether `state` matters, for strings or comments over several lines.
    multiline: bool = false,

    /// The language for a name such as "zig" or "bash", as after the fence
    /// of a Markdown code block.
    pub fn named(name: []const u8) ?*const Language {
        const known = .{
            .{ "zig", &zig },       .{ "zon", &zig },    .{ "json", &json }, .{ "jsonl", &json },
            .{ "sh", &shell },      .{ "bash", &shell }, .{ "zsh", &shell }, .{ "shell", &shell },
            .{ "console", &shell },
        };
        inline for (known) |entry| if (std.ascii.eqlIgnoreCase(name, entry[0])) return entry[1];
        return null;
    }
};

/// The style of each kind of token.
pub const Colors = struct {
    plain: Style = .{},
    keyword: Style = Style.default.withFg(.magenta),
    type: Style = Style.default.withFg(.yellow),
    builtin: Style = Style.default.withFg(.cyan),
    function: Style = Style.default.withFg(.blue),
    string: Style = Style.default.withFg(.green),
    number: Style = Style.default.withFg(.cyan),
    comment: Style = Style.default.withDim(),
    key: Style = Style.default.withFg(.blue),
    punctuation: Style = .{},

    pub fn of(self: Colors, kind: Kind) Style {
        return switch (kind) {
            inline else => |k| @field(self, @tagName(k)),
        };
    }
};

/// Steps through the tokens of a line.
pub const Lexer = struct {
    /// Without one, the line is a single plain token.
    language: ?*const Language,
    line: []const u8,
    state: *u32,
    at: usize = 0,

    pub const Piece = struct { start: usize, text: []const u8, kind: Kind };

    pub fn next(self: *Lexer) ?Piece {
        if (self.at >= self.line.len) return null;
        const start = self.at;
        const token: Token = if (self.language) |l| l.next(self.line, start, self.state) else .{ .end = self.line.len };
        // A lexer that stands still must not hang the program.
        self.at = std.math.clamp(token.end, start + 1, self.line.len);
        return .{ .start = start, .text = self.line[start..self.at], .kind = token.kind };
    }
};

/// The line as styled text, in `storage`. What does not fit in it is left
/// out.
pub fn highlight(language: ?*const Language, line: []const u8, state: *u32, colors: Colors, storage: []rich.Span) rich.Line {
    var lexer: Lexer = .{ .language = language, .line = line, .state = state };
    var n: usize = 0;
    while (lexer.next()) |piece| {
        if (n == storage.len) continue;
        storage[n] = .{ .text = piece.text, .style = colors.of(piece.kind) };
        n += 1;
    }
    return .{ .spans = storage[0..n] };
}

/// The state after some lines, to start drawing in the middle of a file.
pub fn stateAfter(language: ?*const Language, content: []const u8) u32 {
    var state: u32 = 0;
    const l = language orelse return 0;
    if (!l.multiline) return 0;
    var lines = std.mem.splitScalar(u8, content, '\n');
    while (lines.next()) |line| {
        var lexer: Lexer = .{ .language = l, .line = line, .state = &state };
        while (lexer.next()) |_| {}
    }
    return state;
}

pub const DrawOptions = struct {
    language: ?*const Language = null,
    colors: Colors = .{},
    style: Style = .{},
    /// Columns scrolled out at the left.
    skip: usize = 0,
    tab_width: u16 = 4,
    /// Bytes of the line to mark, from and up to.
    mark: ?[2]usize = null,
    mark_style: Style = .{},
};

/// Draws one row of code, with its tabs. `state` is as in `Language.next`.
pub fn draw(buf: *Buffer, area: Rect, line: []const u8, state: *u32, options: DrawOptions) void {
    var lexer: Lexer = .{ .language = options.language, .line = std.mem.trimEnd(u8, line, "\r"), .state = state };
    var col: usize = 0;
    const end = options.skip +| area.width;
    while (lexer.next()) |piece| {
        if (col >= end or area.height == 0) continue;
        const st = options.colors.of(piece.kind).over(options.style);
        var it = text_mod.graphemes(piece.text);
        while (it.next()) |g| {
            const tab = g.cp == '\t';
            const w: usize = if (tab) options.tab_width - col % @max(options.tab_width, 1) else g.width;
            if (w == 0) continue;
            defer col += w;
            const from = @max(col, options.skip);
            const to = @min(col + w, end);
            if (from >= to) continue;
            const byte = piece.start + g.offset;
            const marked = if (options.mark) |m| byte >= m[0] and byte < m[1] else false;
            const cell_style = if (marked) options.mark_style.over(st) else st;
            const at: Rect = .init(area.x + @as(u16, @intCast(from - options.skip)), area.y, @intCast(to - from), 1);
            if (tab or to - from < w) buf.fill(at, " ", cell_style) else _ = buf.setCell(at.x, at.y, g.bytes, cell_style);
        }
    }
}

/// Columns a line takes, with its tabs.
pub fn lineWidth(line: []const u8, tab_width: u16) usize {
    var col: usize = 0;
    var it = text_mod.graphemes(std.mem.trimEnd(u8, line, "\r"));
    while (it.next()) |g| col += if (g.cp == '\t') tab_width - col % @max(tab_width, 1) else g.width;
    return col;
}

pub const zig: Language = .{ .name = "zig", .next = nextZig };
pub const json: Language = .{ .name = "json", .next = nextJson };
pub const shell: Language = .{ .name = "shell", .next = nextShell, .multiline = true };

fn isWord(b: u8) bool {
    return std.ascii.isAlphanumeric(b) or b == '_' or b >= 0x80;
}

fn wordEnd(line: []const u8, from: usize) usize {
    var i = from;
    while (i < line.len and isWord(line[i])) i += 1;
    return i;
}

fn blankEnd(line: []const u8, from: usize) usize {
    var i = from;
    while (i < line.len and (line[i] == ' ' or line[i] == '\t')) i += 1;
    return i;
}

/// After the closing quote, or the end of the line.
fn quoteEnd(line: []const u8, from: usize, quote: u8) usize {
    var i = from;
    while (i < line.len) : (i += 1) {
        if (line[i] == '\\') i += 1 else if (line[i] == quote) return i + 1;
    }
    return line.len;
}

fn numberEnd(line: []const u8, from: usize) usize {
    var i = from;
    while (i < line.len) : (i += 1) {
        const b = line[i];
        if (isWord(b)) continue;
        // `1..2` is a range, and the sign of an exponent belongs to it.
        if (b == '.' and i + 1 < line.len and std.ascii.isDigit(line[i + 1])) continue;
        if ((b == '-' or b == '+') and i > from and (line[i - 1] == 'e' or line[i - 1] == 'E')) continue;
        break;
    }
    return i;
}

const zig_keywords: std.StaticStringMap(void) = .initComptime(.{
    .{"addrspace"}, .{"align"},    .{"allowzero"},   .{"and"},         .{"anyframe"}, .{"asm"},       .{"break"},
    .{"callconv"},  .{"catch"},    .{"comptime"},    .{"const"},       .{"continue"}, .{"defer"},     .{"else"},
    .{"enum"},      .{"errdefer"}, .{"error"},       .{"export"},      .{"extern"},   .{"fn"},        .{"for"},
    .{"if"},        .{"inline"},   .{"linksection"}, .{"noalias"},     .{"noinline"}, .{"nosuspend"}, .{"opaque"},
    .{"or"},        .{"orelse"},   .{"packed"},      .{"pub"},         .{"resume"},   .{"return"},    .{"struct"},
    .{"suspend"},   .{"switch"},   .{"test"},        .{"threadlocal"}, .{"try"},      .{"union"},     .{"unreachable"},
    .{"var"},       .{"volatile"}, .{"while"},       .{"true"},        .{"false"},    .{"null"},      .{"undefined"},
});

const zig_types: std.StaticStringMap(void) = .initComptime(.{
    .{"bool"}, .{"void"}, .{"type"}, .{"anytype"}, .{"anyerror"}, .{"anyopaque"}, .{"noreturn"}, .{"usize"}, .{"isize"}, .{"comptime_int"}, .{"comptime_float"},
});

fn nextZig(line: []const u8, at: usize, _: *u32) Token {
    const b = line[at];
    const rest = line[at..];
    if (b == ' ' or b == '\t') return .{ .end = blankEnd(line, at) };
    if (std.mem.startsWith(u8, rest, "//")) return .{ .end = line.len, .kind = .comment };
    if (std.mem.startsWith(u8, rest, "\\\\")) return .{ .end = line.len, .kind = .string };
    if (b == '"' or b == '\'') return .{ .end = quoteEnd(line, at + 1, b), .kind = .string };
    if (b == '@') {
        if (rest.len > 1 and rest[1] == '"') return .{ .end = quoteEnd(line, at + 2, '"') };
        return .{ .end = @max(wordEnd(line, at + 1), at + 1), .kind = .builtin };
    }
    if (std.ascii.isDigit(b)) return .{ .end = numberEnd(line, at), .kind = .number };
    if (!isWord(b)) return .{ .end = at + 1, .kind = .punctuation };
    const end = wordEnd(line, at);
    const word = line[at..end];
    const kind: Kind = if (zig_keywords.has(word) and !(at > 0 and line[at - 1] == '.'))
        .keyword
    else if (zig_types.has(word) or isIntOrFloat(word))
        .type
    else if (end < line.len and line[end] == '(')
        .function
    else if (std.ascii.isUpper(b))
        .type
    else
        .plain;
    return .{ .end = end, .kind = kind };
}

fn isIntOrFloat(word: []const u8) bool {
    if (word.len < 2 or std.mem.indexOfScalar(u8, "uif", word[0]) == null) return false;
    for (word[1..]) |b| if (!std.ascii.isDigit(b)) return false;
    return true;
}

fn nextJson(line: []const u8, at: usize, _: *u32) Token {
    const b = line[at];
    if (b == ' ' or b == '\t') return .{ .end = blankEnd(line, at) };
    if (b == '"') {
        const end = quoteEnd(line, at + 1, '"');
        const after = blankEnd(line, end);
        return .{ .end = end, .kind = if (after < line.len and line[after] == ':') .key else .string };
    }
    if (std.ascii.isDigit(b) or b == '-') return .{ .end = numberEnd(line, at + 1), .kind = .number };
    if (isWord(b)) return .{ .end = wordEnd(line, at), .kind = .keyword };
    return .{ .end = at + 1, .kind = .punctuation };
}

const shell_keywords: std.StaticStringMap(void) = .initComptime(.{
    .{"if"},   .{"then"}, .{"elif"},   .{"else"},     .{"fi"},     .{"for"},    .{"while"}, .{"until"},    .{"do"}, .{"done"}, .{"case"},
    .{"esac"}, .{"in"},   .{"select"}, .{"function"}, .{"return"}, .{"export"}, .{"local"}, .{"readonly"},
});

/// `state` is the quote a string is still open with, or 0.
fn nextShell(line: []const u8, at: usize, state: *u32) Token {
    const b = line[at];
    if (state.* != 0 or b == '"' or b == '\'') {
        const quote: u8 = if (state.* != 0) @intCast(state.*) else b;
        var i = if (state.* != 0) at else at + 1;
        state.* = quote;
        while (i < line.len) : (i += 1) {
            if (line[i] == '\\' and quote == '"') {
                i += 1;
            } else if (line[i] == quote) {
                state.* = 0;
                return .{ .end = i + 1, .kind = .string };
            }
        }
        return .{ .end = line.len, .kind = .string };
    }
    if (b == ' ' or b == '\t') return .{ .end = blankEnd(line, at) };
    if (b == '#' and (at == 0 or line[at - 1] == ' ' or line[at - 1] == '\t')) return .{ .end = line.len, .kind = .comment };
    if (b == '\\') return .{ .end = at + 2 };
    if (b == '$') {
        if (at + 1 < line.len and line[at + 1] == '{')
            return .{ .end = if (std.mem.indexOfScalarPos(u8, line, at, '}')) |i| i + 1 else line.len, .kind = .builtin };
        const end = wordEnd(line, at + 1);
        // `$?` and the like are one more byte.
        return .{ .end = if (end == at + 1 and end < line.len and std.mem.indexOfScalar(u8, "?#@*!$-", line[end]) != null) end + 1 else end, .kind = .builtin };
    }
    if (std.mem.indexOfScalar(u8, "|&;()<>={}[]", b) != null) return .{ .end = at + 1, .kind = .punctuation };

    var end = at;
    while (end < line.len and std.mem.indexOfScalar(u8, " \t|&;()<>=$\"'{}[]\\", line[end]) == null) end += 1;
    const word = line[at..end];
    const before = std.mem.trimEnd(u8, line[0..at], " \t");
    const command = before.len == 0 or std.mem.indexOfScalar(u8, "|&;(", before[before.len - 1]) != null;
    const kind: Kind = if (shell_keywords.has(word))
        .keyword
    else if (end < line.len and line[end] == '=')
        .key
    else if (command)
        .function
    else if (numberEnd(word, 0) == word.len and std.ascii.isDigit(b))
        .number
    else
        .plain;
    return .{ .end = end, .kind = kind };
}

const testing = std.testing;

fn expectKinds(language: *const Language, line: []const u8, expected: []const u8) !void {
    var out: [512]u8 = undefined;
    var writer: std.Io.Writer = .fixed(&out);
    var state: u32 = 0;
    var lexer: Lexer = .{ .language = language, .line = line, .state = &state };
    while (lexer.next()) |piece| {
        if (piece.kind == .plain and std.mem.trim(u8, piece.text, " ").len == 0) continue;
        try writer.print("{s}:{t} ", .{ piece.text, piece.kind });
    }
    try testing.expectEqualStrings(expected, std.mem.trimEnd(u8, writer.buffered(), " "));
}

test "zig" {
    try expectKinds(&zig, "const x: u8 = @min(0x1F, 1.5e-3); // hi", "const:keyword x:plain ::punctuation u8:type =:punctuation @min:builtin (:punctuation 0x1F:number ,:punctuation 1.5e-3:number ):punctuation ;:punctuation // hi:comment");
    try expectKinds(&zig, "try Buffer.init(\"a\\\"b\", '\\'')", "try:keyword Buffer:type .:punctuation init:function (:punctuation \"a\\\"b\":string ,:punctuation '\\'':string ):punctuation");
    try expectKinds(&zig, "0..3 .error", "0:number .:punctuation .:punctuation 3:number .:punctuation error:plain");
}

test "json" {
    try expectKinds(&json, "{\"a\" : [-1.5, true, \"b\"]}", "{:punctuation \"a\":key ::punctuation [:punctuation -1.5:number ,:punctuation true:keyword ,:punctuation \"b\":string ]:punctuation }:punctuation");
}

test "shell, with a string over two lines" {
    try expectKinds(&shell, "A=1 make -j 4 | tee $LOG # go", "A:key =:punctuation 1:number make:plain -j:plain 4:number |:punctuation tee:function $LOG:builtin # go:comment");
    try testing.expectEqual('"', stateAfter(&shell, "echo \"one"));
    try testing.expectEqual(0, stateAfter(&shell, "echo \"one\ntwo\""));
}

test "any bytes end in finite time" {
    var random: std.Random.DefaultPrng = .init(1);
    var line: [40]u8 = undefined;
    for (0..2000) |_| {
        for (&line) |*b| b.* = "ab1.\"'\\$#{}@/ \t-e\xc3\xff"[random.random().uintLessThan(usize, 19)];
        for ([_]*const Language{ &zig, &json, &shell }) |language| {
            var state: u32 = 0;
            var lexer: Lexer = .{ .language = language, .line = &line, .state = &state };
            var total: usize = 0;
            while (lexer.next()) |piece| total += piece.text.len;
            try testing.expectEqual(line.len, total);
        }
    }
}

test "code is drawn with tabs, scrolled and marked" {
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 6, 1));
    defer buf.deinit();
    var state: u32 = 0;
    draw(&buf, buf.area, "\tab世c", &state, .{ .skip = 3, .mark = .{ 1, 2 }, .mark_style = Style.default.withReverse() });
    try testing.expectEqualStrings("a", buf.getCell(1, 0).bytes());
    try testing.expect(buf.getCell(1, 0).style.mods.reverse and !buf.getCell(2, 0).style.mods.reverse);
    try testing.expectEqualStrings("c", buf.getCell(5, 0).bytes());
    draw(&buf, buf.area, "a\tb", &state, .{ .tab_width = 0 });
    try testing.expectEqual(9, lineWidth("\tab世c", 4));
}
