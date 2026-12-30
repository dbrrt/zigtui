//! Source code in color: a small lexer interface, and built-in lexers for
//! Zig, C, Rust, Go, Python, SQL, JSON, TOML, YAML, Markdown, diff and shell.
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
            .{ "zig", &zig },           .{ "zon", &zig },        .{ "c", &c },         .{ "h", &c },
            .{ "cpp", &c },             .{ "hpp", &c },          .{ "cc", &c },        .{ "cxx", &c },
            .{ "rs", &rust },           .{ "rust", &rust },      .{ "go", &go },       .{ "golang", &go },
            .{ "py", &python },         .{ "python", &python },  .{ "sql", &sql },     .{ "sqlite", &sql },
            .{ "postgres", &sql },      .{ "postgresql", &sql }, .{ "mysql", &sql },   .{ "json", &json },
            .{ "jsonl", &json },        .{ "toml", &toml },      .{ "ini", &toml },    .{ "cfg", &toml },
            .{ "conf", &toml },         .{ "yaml", &yaml },      .{ "yml", &yaml },    .{ "md", &markdown },
            .{ "markdown", &markdown }, .{ "diff", &diff },      .{ "patch", &diff },  .{ "sh", &shell },
            .{ "bash", &shell },        .{ "zsh", &shell },      .{ "shell", &shell }, .{ "console", &shell },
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
pub const c: Language = .{ .name = "c", .next = nextC, .multiline = true };
pub const rust: Language = .{ .name = "rust", .next = nextRust, .multiline = true };
pub const go: Language = .{ .name = "go", .next = nextGo, .multiline = true };
pub const python: Language = .{ .name = "python", .next = nextPython, .multiline = true };
pub const sql: Language = .{ .name = "sql", .next = nextSql, .multiline = true };
pub const json: Language = .{ .name = "json", .next = nextJson };
pub const toml: Language = .{ .name = "toml", .next = nextToml, .multiline = true };
pub const yaml: Language = .{ .name = "yaml", .next = nextYaml };
pub const markdown: Language = .{ .name = "markdown", .next = nextMarkdown, .multiline = true };
pub const diff: Language = .{ .name = "diff", .next = nextDiff };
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

/// Continues or starts a `/* ... */` comment using `state.* == 1`.
fn blockComment(line: []const u8, at: usize, state: *u32) ?Token {
    if (state.* == 1) {
        if (std.mem.indexOfPos(u8, line, at, "*/")) |end| {
            state.* = 0;
            return .{ .end = end + 2, .kind = .comment };
        }
        return .{ .end = line.len, .kind = .comment };
    }
    if (std.mem.startsWith(u8, line[at..], "/*")) {
        if (std.mem.indexOfPos(u8, line, at + 2, "*/")) |end| {
            return .{ .end = end + 2, .kind = .comment };
        }
        state.* = 1;
        return .{ .end = line.len, .kind = .comment };
    }
    return null;
}

/// Continues a triple-quoted `"""` or `'''` string using `state.*` as the quote byte.
fn tripleQuoteRest(line: []const u8, from: usize, state: *u32) Token {
    const q: u8 = @intCast(state.*);
    var i = from;
    while (i + 3 <= line.len) : (i += 1) {
        if (line[i] == '\\') {
            i += 1;
            continue;
        }
        if (line[i] == q and line[i + 1] == q and line[i + 2] == q) {
            state.* = 0;
            return .{ .end = i + 3, .kind = .string };
        }
    }
    return .{ .end = line.len, .kind = .string };
}

const c_keywords: std.StaticStringMap(void) = .initComptime(.{
    .{"auto"},      .{"break"},         .{"case"},     .{"catch"},    .{"class"},    .{"const"},    .{"constexpr"},
    .{"continue"},  .{"default"},       .{"delete"},   .{"do"},       .{"else"},     .{"enum"},     .{"explicit"},
    .{"extern"},    .{"false"},         .{"for"},      .{"goto"},     .{"if"},       .{"inline"},   .{"namespace"},
    .{"new"},       .{"noexcept"},      .{"nullptr"},  .{"NULL"},     .{"operator"}, .{"override"}, .{"private"},
    .{"protected"}, .{"public"},        .{"register"}, .{"restrict"}, .{"return"},   .{"sizeof"},   .{"static"},
    .{"struct"},    .{"static_assert"}, .{"switch"},   .{"template"}, .{"this"},     .{"throw"},    .{"true"},
    .{"try"},       .{"typedef"},       .{"typename"}, .{"union"},    .{"using"},    .{"virtual"},  .{"volatile"},
    .{"while"},
});

const c_types: std.StaticStringMap(void) = .initComptime(.{
    .{"bool"},     .{"char"},      .{"double"}, .{"float"},   .{"int"},    .{"long"},    .{"short"},
    .{"signed"},   .{"unsigned"},  .{"void"},   .{"wchar_t"}, .{"size_t"}, .{"ssize_t"}, .{"ptrdiff_t"},
    .{"intptr_t"}, .{"uintptr_t"}, .{"FILE"},
});

fn nextC(line: []const u8, at: usize, state: *u32) Token {
    if (blockComment(line, at, state)) |tok| return tok;
    const b = line[at];
    const rest = line[at..];
    if (b == ' ' or b == '\t') return .{ .end = blankEnd(line, at) };
    if (std.mem.startsWith(u8, rest, "//")) return .{ .end = line.len, .kind = .comment };
    if (b == '#' and std.mem.trim(u8, line[0..at], " \t").len == 0) {
        const after = blankEnd(line, at + 1);
        return .{ .end = @max(wordEnd(line, after), at + 1), .kind = .builtin };
    }
    if (b == '"' or b == '\'') return .{ .end = quoteEnd(line, at + 1, b), .kind = .string };
    if (std.ascii.isDigit(b)) return .{ .end = numberEnd(line, at), .kind = .number };
    if (!isWord(b)) return .{ .end = at + 1, .kind = .punctuation };
    const end = wordEnd(line, at);
    const word = line[at..end];
    const kind: Kind = if (c_keywords.has(word))
        .keyword
    else if (c_types.has(word) or std.mem.endsWith(u8, word, "_t"))
        .type
    else if (end < line.len and line[end] == '(')
        .function
    else if (std.ascii.isUpper(b))
        .type
    else
        .plain;
    return .{ .end = end, .kind = kind };
}

const rust_keywords: std.StaticStringMap(void) = .initComptime(.{
    .{"as"},   .{"async"},  .{"await"},  .{"break"}, .{"const"},  .{"continue"}, .{"crate"}, .{"dyn"},
    .{"else"}, .{"enum"},   .{"extern"}, .{"false"}, .{"fn"},     .{"for"},      .{"if"},    .{"impl"},
    .{"in"},   .{"let"},    .{"loop"},   .{"match"}, .{"mod"},    .{"move"},     .{"mut"},   .{"pub"},
    .{"ref"},  .{"return"}, .{"self"},   .{"Self"},  .{"static"}, .{"struct"},   .{"super"}, .{"trait"},
    .{"true"}, .{"type"},   .{"unsafe"}, .{"use"},   .{"where"},  .{"while"},
});

const rust_types: std.StaticStringMap(void) = .initComptime(.{
    .{"bool"}, .{"char"}, .{"str"}, .{"usize"}, .{"isize"}, .{"String"}, .{"Vec"}, .{"Option"}, .{"Result"}, .{"Box"},
});

fn nextRust(line: []const u8, at: usize, state: *u32) Token {
    if (blockComment(line, at, state)) |tok| return tok;
    const b = line[at];
    const rest = line[at..];
    if (b == ' ' or b == '\t') return .{ .end = blankEnd(line, at) };
    if (std.mem.startsWith(u8, rest, "//")) return .{ .end = line.len, .kind = .comment };
    if (b == '#' and rest.len > 1 and (rest[1] == '[' or (rest[1] == '!' and rest.len > 2 and rest[2] == '[')))
        return .{ .end = if (std.mem.indexOfScalarPos(u8, line, at, ']')) |i| i + 1 else line.len, .kind = .builtin };
    if ((b == 'r' or b == 'b') and rest.len > 1 and rest[1] == '"')
        return .{ .end = quoteEnd(line, at + 2, '"'), .kind = .string };
    if (b == '"') return .{ .end = quoteEnd(line, at + 1, '"'), .kind = .string };
    if (b == '\'') {
        if (rest.len > 1 and rest[1] == '\\') return .{ .end = quoteEnd(line, at + 1, '\''), .kind = .string };
        const w_end = wordEnd(line, at + 1);
        if (w_end > at + 1 and (w_end >= line.len or line[w_end] != '\''))
            return .{ .end = w_end, .kind = .builtin };
        return .{ .end = quoteEnd(line, at + 1, '\''), .kind = .string };
    }
    if (std.ascii.isDigit(b)) return .{ .end = numberEnd(line, at), .kind = .number };
    if (!isWord(b)) return .{ .end = at + 1, .kind = .punctuation };
    const end = wordEnd(line, at);
    const word = line[at..end];
    if (end < line.len and line[end] == '!') return .{ .end = end + 1, .kind = .builtin };
    const kind: Kind = if (rust_keywords.has(word))
        .keyword
    else if (rust_types.has(word) or isIntOrFloat(word))
        .type
    else if (end < line.len and line[end] == '(')
        .function
    else if (std.ascii.isUpper(b))
        .type
    else
        .plain;
    return .{ .end = end, .kind = kind };
}

const go_keywords: std.StaticStringMap(void) = .initComptime(.{
    .{"break"},  .{"case"},   .{"chan"},        .{"const"},   .{"continue"}, .{"default"}, .{"defer"},
    .{"else"},   .{"for"},    .{"fallthrough"}, .{"func"},    .{"go"},       .{"goto"},    .{"if"},
    .{"import"}, .{"map"},    .{"interface"},   .{"package"}, .{"range"},    .{"return"},  .{"select"},
    .{"struct"}, .{"switch"}, .{"type"},        .{"var"},     .{"true"},     .{"false"},   .{"nil"},
    .{"iota"},
});

const go_types: std.StaticStringMap(void) = .initComptime(.{
    .{"any"},     .{"bool"},    .{"byte"}, .{"comparable"}, .{"complex64"}, .{"complex128"}, .{"error"},
    .{"float32"}, .{"float64"}, .{"int"},  .{"int8"},       .{"int16"},     .{"int32"},      .{"int64"},
    .{"rune"},    .{"string"},  .{"uint"}, .{"uint8"},      .{"uint16"},    .{"uint32"},     .{"uint64"},
    .{"uintptr"},
});

const go_builtins: std.StaticStringMap(void) = .initComptime(.{
    .{"append"}, .{"cap"},     .{"clear"}, .{"close"}, .{"complex"}, .{"copy"},  .{"delete"}, .{"imag"},
    .{"len"},    .{"make"},    .{"max"},   .{"min"},   .{"new"},     .{"panic"}, .{"print"},  .{"println"},
    .{"real"},   .{"recover"},
});

fn nextGo(line: []const u8, at: usize, state: *u32) Token {
    if (state.* == '`') {
        if (std.mem.indexOfScalarPos(u8, line, at, '`')) |end| {
            state.* = 0;
            return .{ .end = end + 1, .kind = .string };
        }
        return .{ .end = line.len, .kind = .string };
    }
    if (blockComment(line, at, state)) |tok| return tok;
    const b = line[at];
    const rest = line[at..];
    if (b == ' ' or b == '\t') return .{ .end = blankEnd(line, at) };
    if (std.mem.startsWith(u8, rest, "//")) return .{ .end = line.len, .kind = .comment };
    if (b == '`') {
        if (std.mem.indexOfScalarPos(u8, line, at + 1, '`')) |end| return .{ .end = end + 1, .kind = .string };
        state.* = '`';
        return .{ .end = line.len, .kind = .string };
    }
    if (b == '"' or b == '\'') return .{ .end = quoteEnd(line, at + 1, b), .kind = .string };
    if (std.ascii.isDigit(b)) return .{ .end = numberEnd(line, at), .kind = .number };
    if (!isWord(b)) return .{ .end = at + 1, .kind = .punctuation };
    const end = wordEnd(line, at);
    const word = line[at..end];
    const kind: Kind = if (go_keywords.has(word))
        .keyword
    else if (go_types.has(word))
        .type
    else if (go_builtins.has(word) and end < line.len and line[end] == '(')
        .builtin
    else if (end < line.len and line[end] == '(')
        .function
    else if (std.ascii.isUpper(b))
        .type
    else
        .plain;
    return .{ .end = end, .kind = kind };
}

const python_keywords: std.StaticStringMap(void) = .initComptime(.{
    .{"and"},      .{"as"},   .{"assert"},   .{"async"}, .{"await"},  .{"break"},  .{"case"},  .{"class"},
    .{"continue"}, .{"def"},  .{"del"},      .{"elif"},  .{"else"},   .{"except"}, .{"False"}, .{"finally"},
    .{"for"},      .{"from"}, .{"global"},   .{"if"},    .{"import"}, .{"in"},     .{"is"},    .{"lambda"},
    .{"match"},    .{"None"}, .{"nonlocal"}, .{"not"},   .{"or"},     .{"pass"},   .{"raise"}, .{"return"},
    .{"True"},     .{"try"},  .{"type"},     .{"while"}, .{"with"},   .{"yield"},  .{"self"},  .{"cls"},
});

const python_builtins: std.StaticStringMap(void) = .initComptime(.{
    .{"bool"},  .{"bytes"},  .{"dict"}, .{"enumerate"}, .{"float"}, .{"int"}, .{"isinstance"}, .{"len"},
    .{"list"},  .{"object"}, .{"open"}, .{"print"},     .{"range"}, .{"set"}, .{"str"},        .{"super"},
    .{"tuple"}, .{"zip"},
});

fn nextPython(line: []const u8, at: usize, state: *u32) Token {
    if (state.* == '"' or state.* == '\'') return tripleQuoteRest(line, at, state);
    const b = line[at];
    const rest = line[at..];
    if (b == ' ' or b == '\t') return .{ .end = blankEnd(line, at) };
    if (b == '#') return .{ .end = line.len, .kind = .comment };
    if (b == '@') return .{ .end = @max(wordEnd(line, at + 1), at + 1), .kind = .builtin };
    const prefix: usize = if (std.mem.indexOfScalar(u8, "fFrRbBuU", b) != null and rest.len > 1 and (rest[1] == '"' or rest[1] == '\'')) 1 else 0;
    if (prefix == 1 or b == '"' or b == '\'') {
        const q = line[at + prefix];
        if (at + prefix + 3 <= line.len and line[at + prefix + 1] == q and line[at + prefix + 2] == q) {
            state.* = q;
            return tripleQuoteRest(line, at + prefix + 3, state);
        }
        return .{ .end = quoteEnd(line, at + prefix + 1, q), .kind = .string };
    }
    if (std.ascii.isDigit(b)) return .{ .end = numberEnd(line, at), .kind = .number };
    if (!isWord(b)) return .{ .end = at + 1, .kind = .punctuation };
    const end = wordEnd(line, at);
    const word = line[at..end];
    const kind: Kind = if (python_keywords.has(word))
        .keyword
    else if (python_builtins.has(word))
        .builtin
    else if (end < line.len and line[end] == '(')
        .function
    else if (std.ascii.isUpper(b))
        .type
    else
        .plain;
    return .{ .end = end, .kind = kind };
}

const sql_keywords: std.StaticStringMap(void) = .initComptime(.{
    .{"select"},     .{"from"},        .{"where"},     .{"insert"},    .{"into"},       .{"values"}, .{"update"},
    .{"set"},        .{"delete"},      .{"create"},    .{"drop"},      .{"alter"},      .{"table"},  .{"index"},
    .{"view"},       .{"join"},        .{"inner"},     .{"left"},      .{"right"},      .{"full"},   .{"outer"},
    .{"cross"},      .{"on"},          .{"as"},        .{"and"},       .{"or"},         .{"not"},    .{"null"},
    .{"is"},         .{"in"},          .{"exists"},    .{"between"},   .{"like"},       .{"ilike"},  .{"group"},
    .{"by"},         .{"order"},       .{"asc"},       .{"desc"},      .{"having"},     .{"limit"},  .{"offset"},
    .{"union"},      .{"all"},         .{"distinct"},  .{"case"},      .{"when"},       .{"then"},   .{"else"},
    .{"end"},        .{"with"},        .{"recursive"}, .{"returning"}, .{"primary"},    .{"key"},    .{"foreign"},
    .{"references"}, .{"unique"},      .{"default"},   .{"check"},     .{"constraint"}, .{"begin"},  .{"commit"},
    .{"rollback"},   .{"transaction"}, .{"explain"},   .{"analyze"},   .{"true"},       .{"false"},
});

const sql_types: std.StaticStringMap(void) = .initComptime(.{
    .{"int"},    .{"integer"}, .{"bigint"},  .{"smallint"},  .{"serial"},      .{"real"}, .{"float"},
    .{"double"}, .{"numeric"}, .{"decimal"}, .{"text"},      .{"varchar"},     .{"char"}, .{"boolean"},
    .{"bool"},   .{"date"},    .{"time"},    .{"timestamp"}, .{"timestamptz"}, .{"uuid"}, .{"json"},
    .{"jsonb"},  .{"blob"},    .{"bytea"},
});

fn sqlQuoteEnd(line: []const u8, from: usize, quote: u8) usize {
    var i = from;
    while (i < line.len) : (i += 1) {
        if (line[i] == quote) {
            if (i + 1 < line.len and line[i + 1] == quote) {
                i += 1;
                continue;
            }
            return i + 1;
        }
    }
    return line.len;
}

fn nextSql(line: []const u8, at: usize, state: *u32) Token {
    if (blockComment(line, at, state)) |tok| return tok;
    const b = line[at];
    const rest = line[at..];
    if (b == ' ' or b == '\t') return .{ .end = blankEnd(line, at) };
    if (std.mem.startsWith(u8, rest, "--")) return .{ .end = line.len, .kind = .comment };
    if (b == '\'') return .{ .end = sqlQuoteEnd(line, at + 1, '\''), .kind = .string };
    if (b == '"' or b == '`') return .{ .end = sqlQuoteEnd(line, at + 1, b), .kind = .key };
    if ((b == '$' or b == ':') and rest.len > 1 and isWord(rest[1]))
        return .{ .end = wordEnd(line, at + 1), .kind = .builtin };
    if (b == '?') return .{ .end = at + 1, .kind = .builtin };
    if (std.ascii.isDigit(b)) return .{ .end = numberEnd(line, at), .kind = .number };
    if (!isWord(b)) return .{ .end = at + 1, .kind = .punctuation };
    const end = wordEnd(line, at);
    const word = line[at..end];
    var lower_buf: [24]u8 = undefined;
    const lower: ?[]const u8 = if (word.len <= lower_buf.len) blk: {
        for (word, 0..) |ch, i| lower_buf[i] = std.ascii.toLower(ch);
        break :blk lower_buf[0..word.len];
    } else null;
    const kind: Kind = if (lower != null and sql_keywords.has(lower.?))
        .keyword
    else if (lower != null and sql_types.has(lower.?))
        .type
    else if (end < line.len and line[end] == '(')
        .function
    else
        .plain;
    return .{ .end = end, .kind = kind };
}

fn nextToml(line: []const u8, at: usize, state: *u32) Token {
    if (state.* == '"' or state.* == '\'') return tripleQuoteRest(line, at, state);
    const b = line[at];
    const rest = line[at..];
    if (b == ' ' or b == '\t') return .{ .end = blankEnd(line, at) };
    if (b == '#' or (b == ';' and (at == 0 or line[at - 1] == ' ' or line[at - 1] == '\t')))
        return .{ .end = line.len, .kind = .comment };
    if (b == '"' or b == '\'') {
        if (rest.len >= 3 and rest[1] == b and rest[2] == b) {
            state.* = b;
            return tripleQuoteRest(line, at + 3, state);
        }
        return .{ .end = if (b == '"') quoteEnd(line, at + 1, '"') else sqlQuoteEnd(line, at + 1, '\''), .kind = .string };
    }
    if (b == '[' and std.mem.trim(u8, line[0..at], " \t").len == 0) {
        const end = if (std.mem.indexOfScalarPos(u8, line, at, ']')) |i|
            if (i + 1 < line.len and line[i + 1] == ']') i + 2 else i + 1
        else
            line.len;
        return .{ .end = end, .kind = .type };
    }
    if (std.ascii.isDigit(b) or ((b == '-' or b == '+') and rest.len > 1 and std.ascii.isDigit(rest[1]))) {
        var end = at + 1;
        while (end < line.len and (isWord(line[end]) or std.mem.indexOfScalar(u8, ".-+:", line[end]) != null)) end += 1;
        const after = blankEnd(line, end);
        if (after < line.len and line[after] == '=') return .{ .end = end, .kind = .key };
        return .{ .end = end, .kind = .number };
    }
    if (isWord(b) or b == '-') {
        var end = at;
        while (end < line.len and (isWord(line[end]) or line[end] == '-')) end += 1;
        const word = line[at..end];
        const after = blankEnd(line, end);
        if (after < line.len and (line[after] == '=' or line[after] == '.')) return .{ .end = end, .kind = .key };
        if (std.mem.eql(u8, word, "true") or std.mem.eql(u8, word, "false")) return .{ .end = end, .kind = .keyword };
        return .{ .end = end };
    }
    return .{ .end = at + 1, .kind = .punctuation };
}

fn nextYaml(line: []const u8, at: usize, _: *u32) Token {
    const b = line[at];
    const rest = line[at..];
    if (b == ' ' or b == '\t') return .{ .end = blankEnd(line, at) };
    if (b == '#' and (at == 0 or line[at - 1] == ' ' or line[at - 1] == '\t'))
        return .{ .end = line.len, .kind = .comment };
    if (at == 0 and (std.mem.eql(u8, rest, "---") or std.mem.eql(u8, rest, "...") or std.mem.startsWith(u8, rest, "--- ") or std.mem.startsWith(u8, rest, "... ")))
        return .{ .end = at + 3, .kind = .keyword };
    if (b == '"' or b == '\'') {
        const end = if (b == '"') quoteEnd(line, at + 1, '"') else sqlQuoteEnd(line, at + 1, '\'');
        const after = blankEnd(line, end);
        return .{ .end = end, .kind = if (after < line.len and line[after] == ':') .key else .string };
    }
    if ((b == '&' or b == '*' or b == '!') and rest.len > 1 and isWord(rest[1]))
        return .{ .end = wordEnd(line, at + 1), .kind = .builtin };
    if (!isWord(b) and b != '-' and b != '~') return .{ .end = at + 1, .kind = .punctuation };
    if (b == '-' and (rest.len == 1 or rest[1] == ' ' or rest[1] == '\t'))
        return .{ .end = at + 1, .kind = .punctuation };
    var end = at + 1;
    while (end < line.len and std.mem.indexOfScalar(u8, ":#[]{}, \t\"'", line[end]) == null) end += 1;
    const word = line[at..end];
    const after = blankEnd(line, end);
    if (after < line.len and line[after] == ':' and (after + 1 == line.len or line[after + 1] == ' ' or line[after + 1] == '\t'))
        return .{ .end = end, .kind = .key };
    if (std.mem.eql(u8, word, "true") or std.mem.eql(u8, word, "false") or std.mem.eql(u8, word, "null") or std.mem.eql(u8, word, "~"))
        return .{ .end = end, .kind = .keyword };
    if (std.ascii.isDigit(b) or (b == '-' and word.len > 1 and std.ascii.isDigit(word[1])))
        return .{ .end = end, .kind = .number };
    return .{ .end = end };
}

fn nextMarkdown(line: []const u8, at: usize, state: *u32) Token {
    const b = line[at];
    const rest = line[at..];
    const leading = std.mem.trim(u8, line[0..at], " \t").len == 0;
    if (leading and std.mem.startsWith(u8, rest, "```")) {
        state.* = @intFromBool(state.* == 0);
        return .{ .end = line.len, .kind = .builtin };
    }
    if (state.* == 1) return .{ .end = line.len, .kind = .string };
    if (b == ' ' or b == '\t') return .{ .end = blankEnd(line, at) };
    if (leading and b == '#') return .{ .end = line.len, .kind = .type };
    if (leading and b == '>') return .{ .end = at + 1, .kind = .comment };
    if (leading and (b == '-' or b == '*' or b == '+') and rest.len > 1 and (rest[1] == ' ' or rest[1] == '\t'))
        return .{ .end = at + 1, .kind = .keyword };
    if (b == '`') {
        const end = if (std.mem.indexOfScalarPos(u8, line, at + 1, '`')) |i| i + 1 else line.len;
        return .{ .end = end, .kind = .string };
    }
    if (b == '[') {
        if (std.mem.indexOfScalarPos(u8, line, at + 1, ']')) |close| {
            return .{ .end = close + 1, .kind = .key };
        }
    }
    if (b == '(' and at > 0 and line[at - 1] == ']') {
        if (std.mem.indexOfScalarPos(u8, line, at + 1, ')')) |close| {
            return .{ .end = close + 1, .kind = .builtin };
        }
    }
    if (std.mem.startsWith(u8, rest, "**") or std.mem.startsWith(u8, rest, "__"))
        return .{ .end = at + 2, .kind = .keyword };
    var end = at + 1;
    while (end < line.len and std.mem.indexOfScalar(u8, " \t`[]()*_", line[end]) == null) end += 1;
    return .{ .end = end };
}

fn nextDiff(line: []const u8, at: usize, _: *u32) Token {
    const rest = line[at..];
    if (at == 0) {
        if (std.mem.startsWith(u8, rest, "+++") or std.mem.startsWith(u8, rest, "---") or std.mem.startsWith(u8, rest, "diff ") or std.mem.startsWith(u8, rest, "index "))
            return .{ .end = line.len, .kind = .key };
        if (std.mem.startsWith(u8, rest, "@@")) {
            if (std.mem.indexOfPos(u8, line, 2, "@@")) |end| return .{ .end = end + 2, .kind = .builtin };
            return .{ .end = line.len, .kind = .builtin };
        }
        if (rest[0] == '+') return .{ .end = line.len, .kind = .string };
        if (rest[0] == '-') return .{ .end = line.len, .kind = .keyword };
        if (rest[0] == '\\') return .{ .end = line.len, .kind = .comment };
    }
    return .{ .end = line.len };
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

test "c, rust, go and python" {
    try testing.expectEqual(&c, Language.named("cpp").?);
    try expectKinds(&c, "  #include", "#include:builtin");
    try expectKinds(&c, "static uint32_t run(int n) { return 0; } /* ok */", "static:keyword uint32_t:type run:function (:punctuation int:type n:plain ):punctuation {:punctuation return:keyword 0:number ;:punctuation }:punctuation /* ok */:comment");
    try testing.expectEqual(1, stateAfter(&c, "/* open\nstill open"));
    try testing.expectEqual(0, stateAfter(&c, "/* open\nclosed */"));

    try testing.expectEqual(&rust, Language.named("rs").?);
    try expectKinds(&rust, "#[test] pub fn f<'a>(x: &'a u32) { println!(\"x\"); }", "#[test]:builtin pub:keyword fn:keyword f:plain <:punctuation 'a:builtin >:punctuation (:punctuation x:plain ::punctuation &:punctuation 'a:builtin u32:type ):punctuation {:punctuation println!:builtin (:punctuation \"x\":string ):punctuation ;:punctuation }:punctuation");

    try testing.expectEqual(&go, Language.named("golang").?);
    try expectKinds(&go, "func main() { s := make([]byte, 8) }", "func:keyword main:function (:punctuation ):punctuation {:punctuation s:plain ::punctuation =:punctuation make:builtin (:punctuation [:punctuation ]:punctuation byte:type ,:punctuation 8:number ):punctuation }:punctuation");
    try testing.expectEqual('`', stateAfter(&go, "s := `raw\nline"));
    try testing.expectEqual(0, stateAfter(&go, "s := `raw\nline`"));

    try testing.expectEqual(&python, Language.named("py").?);
    try expectKinds(&python, "@cache", "@cache:builtin");
    try expectKinds(&python, "def total(xs: list) -> int: return len(f\"hi\") # ok", "def:keyword total:function (:punctuation xs:plain ::punctuation list:builtin ):punctuation -:punctuation >:punctuation int:builtin ::punctuation return:keyword len:builtin (:punctuation f\"hi\":string ):punctuation # ok:comment");
    try testing.expectEqual('"', stateAfter(&python, "doc = \"\"\"hello\nworld"));
    try testing.expectEqual(0, stateAfter(&python, "doc = \"\"\"hello\nworld\"\"\""));
}

test "sql, toml, yaml, markdown and diff" {
    try testing.expectEqual(&sql, Language.named("postgres").?);
    try expectKinds(&sql, "SELECT count(\"id\"), 'it''s' FROM items WHERE qty >= $1 -- q", "SELECT:keyword count:function (:punctuation \"id\":key ):punctuation ,:punctuation 'it''s':string FROM:keyword items:plain WHERE:keyword qty:plain >:punctuation =:punctuation $1:builtin -- q:comment");

    try testing.expectEqual(&toml, Language.named("ini").?);
    try expectKinds(&toml, "[[servers]]", "[[servers]]:type");
    try expectKinds(&toml, "port = 8080 # main", "port:key =:punctuation 8080:number # main:comment");

    try testing.expectEqual(&yaml, Language.named("yml").?);
    try expectKinds(&yaml, "host: \"db\" # primary", "host:key ::punctuation \"db\":string # primary:comment");
    try expectKinds(&yaml, "enabled: true", "enabled:key ::punctuation true:keyword");

    try testing.expectEqual(&markdown, Language.named("md").?);
    try expectKinds(&markdown, "# Guide", "# Guide:type");
    try expectKinds(&markdown, "- **See** `zui` at [docs](https://zig.guide)", "-:keyword **:keyword See:plain **:keyword `zui`:string at:plain [docs]:key (https://zig.guide):builtin");
    try testing.expectEqual(1, stateAfter(&markdown, "```zig\nconst x = 1;"));
    try testing.expectEqual(0, stateAfter(&markdown, "```zig\nconst x = 1;\n```"));

    try testing.expectEqual(&diff, Language.named("patch").?);
    try expectKinds(&diff, "@@ -1,2 +1,3 @@ fn main", "@@ -1,2 +1,3 @@:builtin  fn main:plain");
    try expectKinds(&diff, "+added", "+added:string");
    try expectKinds(&diff, "-removed", "-removed:keyword");
}

test "any bytes end in finite time" {
    var random: std.Random.DefaultPrng = .init(1);
    var line: [40]u8 = undefined;
    const all_languages = [_]*const Language{ &zig, &c, &rust, &go, &python, &sql, &json, &toml, &yaml, &markdown, &diff, &shell };
    for (0..2000) |_| {
        for (&line) |*b| b.* = "ab1.\"'`\\$#{}@[]()-+*:;/ \t\xc3\xff"[random.random().uintLessThan(usize, 27)];
        for (all_languages) |language| {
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
