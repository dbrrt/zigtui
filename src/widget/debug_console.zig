//! `DebugConsole`: VS Code-style interactive Debug Console combining an
//! expression prompt (`>`) with severity-styled evaluation results, stdout,
//! stderr, and expandable object inspection entries.

const std = @import("std");
const Buffer = @import("../buffer.zig").Buffer;
const Rect = @import("../geometry.zig").Rect;
const Style = @import("../style.zig").Style;
const Key = @import("../event.zig").Key;
const MouseEvent = @import("../event.zig").MouseEvent;
const Filter = @import("../filter.zig").Filter;
const rows = @import("../rows.zig");

/// Entry category inside `DebugConsole`.
pub const DebugConsoleKind = enum {
    input,
    result,
    stdout,
    warning,
    err,
};

/// One line in the debug console transcript.
pub const DebugConsoleEntry = struct {
    kind: DebugConsoleKind = .result,
    text: []const u8,
    /// Optional source location, e.g. `"main.zig:42"`.
    source: []const u8 = "",
    /// Nesting level for expanded structured values.
    depth: u8 = 0,
};

/// User intent emitted by `DebugConsole`.
pub const DebugConsoleAction = enum {
    evaluate,
    clear,
};

/// Interactive VS Code-style Debug Console with expression evaluator prompt.
pub const DebugConsole = struct {
    entries: []const DebugConsoleEntry = &.{},
    input: Filter = .{},
    selected: usize = 0,
    offset: usize = 0,
    follow_tail: bool = true,
    /// True when typing goes to the `>` expression prompt; false navigates history.
    prompt_focused: bool = true,
    placeholder: []const u8 = "Evaluate expression...",
    empty_text: []const u8 = "Debug console is empty",
    focused: bool = true,
    pending: ?DebugConsoleAction = null,

    style: Style = .{},
    selected_style: Style = Style.default.withReverse(),
    active_style: Style = Style.default.withFg(.cyan).withBold(),
    accent_style: Style = Style.default.withFg(.cyan),
    success_style: Style = Style.default.withFg(.green),
    warning_style: Style = Style.default.withFg(.yellow),
    error_style: Style = Style.default.withFg(.red).withBold(),
    border_style: Style = Style.default.withDim(),
    meta_style: Style = Style.default.withDim(),

    /// Returns the last console action (`evaluate` or `clear`), once.
    /// On `evaluate`, read `self.input.text()` before clearing `self.input`.
    pub fn takeAction(self: *DebugConsole) ?DebugConsoleAction {
        return rows.take(&self.pending);
    }

    /// Number of error entries in `entries`.
    pub fn errorCount(self: DebugConsole) usize {
        var n: usize = 0;
        for (self.entries) |e| {
            if (e.kind == .err) n += 1;
        }
        return n;
    }

    fn logRect(area: Rect) Rect {
        if (area.height <= 2) return area;
        return Rect.init(area.x, area.y, area.width, area.height - 2);
    }

    fn kindPrefix(kind: DebugConsoleKind) []const u8 {
        return switch (kind) {
            .input => "> ",
            .result => "← ",
            .stdout => "  ",
            .warning => "! ",
            .err => "✖ ",
        };
    }

    fn kindStyle(self: DebugConsole, kind: DebugConsoleKind) Style {
        return switch (kind) {
            .input => self.accent_style.over(self.style),
            .result => self.success_style.over(self.style),
            .stdout => self.style,
            .warning => self.warning_style.over(self.style),
            .err => self.error_style.over(self.style),
        };
    }

    pub fn handleKey(self: *DebugConsole, key: Key, area: Rect) bool {
        if (!self.focused) return false;

        if (key.matches('l', .{ .ctrl = true })) {
            self.pending = .clear;
            return true;
        }
        if (key.is(.tab)) {
            self.prompt_focused = !self.prompt_focused;
            return true;
        }

        if (self.prompt_focused) {
            if (key.is(.enter)) {
                if (self.input.len > 0) {
                    self.pending = .evaluate;
                    self.follow_tail = true;
                    return true;
                }
                return false;
            }
            if (key.is(.escape) and self.input.len > 0) {
                self.input.clear();
                return true;
            }
            if (self.input.handleKey(key)) return true;
            return false;
        }

        const n = self.entries.len;
        if (n == 0) return false;
        const body = logRect(area);
        const cur = @min(self.selected, n - 1);

        if (key.matches('k', .{})) {
            self.follow_tail = false;
            self.selected = cur -| 1;
            self.offset = rows.viewport(self, n, body.height).reveal(self.selected);
            return true;
        }
        if (key.matches('j', .{})) {
            self.selected = @min(cur +| 1, n - 1);
            self.follow_tail = (self.selected +| 1 >= n);
            self.offset = rows.viewport(self, n, body.height).reveal(self.selected);
            return true;
        }
        if (rows.handleKey(self, key, n, body.height)) {
            self.follow_tail = (self.selected +| 1 >= n);
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *DebugConsole, event: MouseEvent, area: Rect) bool {
        if (area.isEmpty() or !area.contains(event.position())) return false;
        if (area.height > 2 and event.row == area.bottom() - 1 and event.isLeft(.press)) {
            self.prompt_focused = true;
            return true;
        }
        const n = self.entries.len;
        if (n == 0) return false;
        const body = logRect(area);
        const hit = rows.handleMouse(self, event, body, n);
        if (hit != .none) {
            self.prompt_focused = false;
            self.follow_tail = (self.selected +| 1 >= n);
            return true;
        }
        return false;
    }

    pub fn render(self: DebugConsole, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);

        const meta = self.meta_style.over(self.style);
        const body = logRect(area);

        if (self.entries.len == 0) {
            rows.cut(rows.rowRect(body, 0), self.empty_text, meta, buf);
        } else {
            var copy = self;
            if (copy.follow_tail and copy.entries.len > body.height) {
                copy.offset = copy.entries.len - body.height;
            }
            const sel = @min(copy.selected, copy.entries.len - 1);
            const vp = rows.viewport(&copy, copy.entries.len, body.height);

            var r: u16 = 0;
            while (r < body.height and vp.offset + r < copy.entries.len) : (r += 1) {
                const idx = vp.offset + r;
                const entry = copy.entries[idx];
                const is_sel = (!copy.prompt_focused and idx == sel);
                const row_st = if (is_sel) copy.selected_style.over(copy.style) else copy.style;
                var rem = rows.rowRect(body, r);
                buf.fill(rem, " ", row_st);

                if (entry.source.len > 0 and rem.width >= 24) {
                    rem = rows.right(rem, entry.source, @min(@as(u16, 16), rem.width / 3), if (is_sel) row_st else meta, buf);
                }

                var d: u8 = 0;
                while (d < entry.depth and rem.width >= 3) : (d += 1) {
                    rem = rows.left(rem, "  ", row_st, buf);
                }

                const kst = if (is_sel) row_st else copy.kindStyle(entry.kind);
                rem = rows.left(rem, kindPrefix(entry.kind), kst, buf);
                rows.cut(rem, entry.text, kst, buf);
            }
        }

        if (area.height > 2) {
            buf.fill(rows.rowRect(area, area.height - 2), "─", self.border_style.over(self.style));
            var prow = rows.rowRect(area, area.height - 1);
            const pst = if (self.prompt_focused) self.active_style.over(self.style) else meta;
            prow = rows.left(prow, "> ", pst, buf);
            if (self.input.len > 0) {
                rows.cut(prow, self.input.text(), self.style, buf);
            } else {
                rows.cut(prow, self.placeholder, meta, buf);
            }
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "debug console evaluates expressions, counts errors, and clears" {
    var dc: DebugConsole = .{
        .entries = &.{
            .{ .kind = .input, .text = "frame.locals" },
            .{ .kind = .result, .text = "{ len: 4, cap: 8 }", .source = "eval" },
            .{ .kind = .err, .text = "ReferenceError: foo is not defined", .source = "vm.zig:19" },
        },
    };
    const area = Rect.init(0, 0, 56, 6);

    try testing.expectEqual(@as(usize, 1), dc.errorCount());

    // Type "x" and Enter -> evaluate.
    try testing.expect(dc.handleKey(.{ .code = .{ .char = 'x' } }, area));
    try testing.expect(dc.handleKey(.{ .code = .enter }, area));
    try testing.expectEqualStrings("x", dc.input.text());
    try testing.expectEqual(DebugConsoleAction.evaluate, dc.takeAction().?);

    // Tab switches to transcript navigation.
    try testing.expect(dc.handleKey(.{ .code = .tab }, area));
    try testing.expect(!dc.prompt_focused);
    try testing.expect(dc.handleKey(.{ .code = .down }, area));
    try testing.expectEqual(@as(usize, 1), dc.selected);

    // Ctrl+L clears.
    try testing.expect(dc.handleKey(.{ .code = .{ .char = 'l' }, .mods = .{ .ctrl = true } }, area));
    try testing.expectEqual(DebugConsoleAction.clear, dc.takeAction().?);

    // Wide UTF-8 transcript renders safely.
    const wide: DebugConsole = .{
        .entries = &.{.{ .kind = .stdout, .text = "デバッグ出力" }},
    };
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 26, 4));
    defer buf.deinit();
    wide.render(buf.area, &buf);

    try expectRender(testing.allocator, 0, 0, dc, "");
    try expectRender(testing.allocator, 1, 1, DebugConsole{}, "D");
}
