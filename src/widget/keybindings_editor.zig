//! `KeybindingsEditor`: VS Code-style Keyboard Shortcuts editor
//! (`Ctrl+K Ctrl+S`) listing commands, key chords, `when` clauses, source
//! tags, conflict badges, and live filtering.

const std = @import("std");
const Buffer = @import("../buffer.zig").Buffer;
const Rect = @import("../geometry.zig").Rect;
const Style = @import("../style.zig").Style;
const Key = @import("../event.zig").Key;
const MouseEvent = @import("../event.zig").MouseEvent;
const Filter = @import("../filter.zig").Filter;
const rows = @import("../rows.zig");

/// Origin of a keybinding rule.
pub const KeybindingSource = enum {
    default,
    user,
    extension,
};

/// One command-to-keybinding mapping row.
pub const KeybindingItem = struct {
    /// Command identifier, e.g. `"workbench.action.quickOpen"`.
    command: []const u8,
    /// Bound key chord, e.g. `"Ctrl+P"` or `"Ctrl+K Ctrl+S"`. Empty if unbound.
    chord: []const u8 = "",
    /// Context expression, e.g. `"editorTextFocus"`.
    when: []const u8 = "",
    source: KeybindingSource = .default,
    /// True if another binding shares the same chord and context.
    conflict: bool = false,
};

/// User intent emitted by `KeybindingsEditor`.
pub const KeybindingAction = enum {
    rebind,
    remove,
    reset,
    edit_when,
};

/// Action paired with the target index in `items`.
pub const KeybindingRequest = struct {
    action: KeybindingAction,
    index: usize,
};

/// Searchable VS Code-style Keyboard Shortcuts table.
pub const KeybindingsEditor = struct {
    items: []const KeybindingItem = &.{},
    conflicts_only: bool = false,
    selected: usize = 0,
    offset: usize = 0,
    query: Filter = .{},
    filtering: bool = false,
    show_header: bool = true,
    empty_text: []const u8 = "No matching keybindings",
    focused: bool = true,
    pending: ?KeybindingRequest = null,

    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    selected_style: Style = Style.default.withReverse(),
    key_style: Style = Style.default.withFg(.cyan).withBold(),
    badge_style: Style = Style.default.withFg(.yellow),
    warning_style: Style = Style.default.withFg(.yellow).withBold(),
    accent_style: Style = Style.default.withFg(.cyan),
    meta_style: Style = Style.default.withDim(),

    /// Returns the last keybinding action request, once.
    pub fn takeRequest(self: *KeybindingsEditor) ?KeybindingRequest {
        return rows.take(&self.pending);
    }

    /// Number of bindings flagged as conflicting.
    pub fn conflictCount(self: KeybindingsEditor) usize {
        var n: usize = 0;
        for (self.items) |it| {
            if (it.conflict) n += 1;
        }
        return n;
    }

    fn matchesItem(self: KeybindingsEditor, it: KeybindingItem) bool {
        if (self.conflicts_only and !it.conflict) return false;
        if (self.query.len == 0) return true;
        return self.query.matches(it.command) or
            self.query.matches(it.chord) or
            self.query.matches(it.when);
    }

    /// Number of rows visible under the active filter.
    pub fn visibleCount(self: KeybindingsEditor) usize {
        var n: usize = 0;
        for (self.items) |it| {
            if (self.matchesItem(it)) n += 1;
        }
        return n;
    }

    /// Original index in `items` for visible row `vis_row`.
    pub fn itemIndexAt(self: KeybindingsEditor, vis_row: usize) ?usize {
        var k: usize = 0;
        for (self.items, 0..) |it, i| {
            if (!self.matchesItem(it)) continue;
            if (k == vis_row) return i;
            k += 1;
        }
        return null;
    }

    fn headerRows(self: KeybindingsEditor, area: Rect) u16 {
        var h: u16 = 0;
        if (self.show_header and area.height > 1) h += 1;
        if ((self.filtering or self.query.len > 0) and area.height > h +| 1) h += 1;
        return h;
    }

    fn sourceLabel(src: KeybindingSource) []const u8 {
        return switch (src) {
            .default => "Default",
            .user => "User",
            .extension => "Ext",
        };
    }

    pub fn handleKey(self: *KeybindingsEditor, key: Key, area: Rect) bool {
        if (!self.focused) return false;

        if (self.filtering) {
            if (key.is(.escape) or key.is(.enter)) {
                self.filtering = false;
                return true;
            }
            if (self.query.handleKey(key)) {
                self.selected = 0;
                self.offset = 0;
                return true;
            }
            return false;
        }

        if (key.matches('/', .{})) {
            self.filtering = true;
            return true;
        }
        if (key.is(.escape) and self.query.len > 0) {
            self.query.clear();
            self.selected = 0;
            self.offset = 0;
            return true;
        }
        if (key.matches('c', .{})) {
            self.conflicts_only = !self.conflicts_only;
            self.selected = 0;
            self.offset = 0;
            return true;
        }

        const total = self.visibleCount();
        if (total == 0) return false;
        const cur_row = @min(self.selected, total - 1);
        const body = rows.below(area, self.headerRows(area));

        if (key.is(.enter)) {
            if (self.itemIndexAt(cur_row)) |idx| {
                self.pending = .{ .action = .rebind, .index = idx };
            }
            return true;
        }
        if (key.is(.delete) or key.matches('x', .{})) {
            if (self.itemIndexAt(cur_row)) |idx| {
                self.pending = .{ .action = .remove, .index = idx };
            }
            return true;
        }
        if (key.matches('r', .{})) {
            if (self.itemIndexAt(cur_row)) |idx| {
                self.pending = .{ .action = .reset, .index = idx };
            }
            return true;
        }
        if (key.matches('w', .{})) {
            if (self.itemIndexAt(cur_row)) |idx| {
                self.pending = .{ .action = .edit_when, .index = idx };
            }
            return true;
        }
        if (key.matches('k', .{})) {
            self.selected = cur_row -| 1;
            self.offset = rows.viewport(self, total, body.height).reveal(self.selected);
            return true;
        }
        if (key.matches('j', .{})) {
            self.selected = @min(cur_row +| 1, total - 1);
            self.offset = rows.viewport(self, total, body.height).reveal(self.selected);
            return true;
        }
        return rows.handleKey(self, key, total, body.height);
    }

    pub fn handleMouse(self: *KeybindingsEditor, event: MouseEvent, area: Rect) bool {
        const total = self.visibleCount();
        if (total == 0 or area.isEmpty() or !area.contains(event.position())) return false;
        const body = rows.below(area, self.headerRows(area));
        const hit = rows.handleMouse(self, event, body, total);
        if (hit == .row and event.clicks >= 2) {
            if (self.itemIndexAt(hit.row)) |idx| {
                self.pending = .{ .action = .rebind, .index = idx };
            }
        }
        return hit != .none;
    }

    pub fn render(self: KeybindingsEditor, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);

        const meta = self.meta_style.over(self.style);
        var y_off: u16 = 0;

        if (self.show_header and area.height > 1) {
            var hdr = rows.rowRect(area, y_off);
            const conflicts = self.conflictCount();
            if (conflicts > 0) {
                hdr = rows.rightFmt(
                    hdr,
                    14,
                    "{s}{d} conflict",
                    .{ if (self.conflicts_only) "[!] " else "! ", conflicts },
                    self.warning_style.over(self.style),
                    buf,
                );
            } else {
                hdr = rows.rightFmt(hdr, 10, "{d} keys", .{self.items.len}, meta, buf);
            }
            rows.cut(hdr, "KEYBOARD SHORTCUTS", self.header_style.over(self.style), buf);
            y_off += 1;
        }

        if ((self.filtering or self.query.len > 0) and area.height > y_off +| 1) {
            var frow = rows.rowRect(area, y_off);
            frow = rows.left(frow, "Filter: ", self.accent_style.over(self.style), buf);
            if (self.query.len > 0) {
                rows.cut(frow, self.query.text(), self.style, buf);
            } else {
                rows.cut(frow, "command, keybinding, or when...", meta, buf);
            }
            y_off += 1;
        }

        const body = rows.below(area, y_off);
        if (body.isEmpty()) return;

        const total = self.visibleCount();
        if (total == 0) {
            rows.cut(rows.rowRect(body, 0), self.empty_text, meta, buf);
            return;
        }

        const sel = @min(self.selected, total - 1);
        const vp = rows.viewport(&self, total, body.height);

        var vis_row: usize = 0;
        var screen_row: u16 = 0;
        for (self.items) |it| {
            if (!self.matchesItem(it)) continue;
            defer vis_row += 1;
            if (vis_row < vp.offset) continue;
            if (screen_row >= body.height) break;

            const is_sel = (vis_row == sel);
            const row_st = if (is_sel) self.selected_style.over(self.style) else self.style;
            var rem = rows.rowRect(body, screen_row);
            buf.fill(rem, " ", row_st);

            // Conflict marker.
            rem = rows.left(
                rem,
                if (it.conflict) "! " else "  ",
                if (it.conflict and !is_sel) self.warning_style.over(row_st) else row_st,
                buf,
            );

            // Right-side source & when clause.
            if (rem.width >= 36) {
                const src_st = if (is_sel) row_st else if (it.source == .user) self.accent_style.over(row_st) else meta;
                rem = rows.right(rem, sourceLabel(it.source), 8, src_st, buf);
            }
            if (rem.width >= 40 and it.when.len > 0) {
                const ww = @min(@as(u16, 18), rem.width / 3);
                rem = rows.right(rem, it.when, ww, if (is_sel) row_st else meta, buf);
            }

            // Keybinding chord badge.
            if (rem.width >= 20) {
                var kbuf: [32]u8 = undefined;
                const chord_txt = if (it.chord.len > 0)
                    std.fmt.bufPrint(&kbuf, "[{s}]", .{it.chord}) catch it.chord
                else
                    "—";
                const kw = @min(@as(u16, 16), rem.width / 2);
                const kst = if (is_sel) row_st else if (it.chord.len > 0) self.key_style.over(row_st) else meta;
                rem = rows.right(rem, chord_txt, kw, kst, buf);
            }

            rows.cut(rem, it.command, row_st, buf);
            screen_row += 1;
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "keybindings editor counts conflicts, filters, and emits actions" {
    var kb: KeybindingsEditor = .{
        .items = &.{
            .{ .command = "workbench.action.quickOpen", .chord = "Ctrl+P", .source = .default },
            .{ .command = "editor.action.formatDocument", .chord = "Shift+Alt+F", .when = "editorTextFocus", .source = .user, .conflict = true },
            .{ .command = "workbench.action.terminal.toggle", .chord = "Ctrl+`", .source = .default },
        },
    };
    const area = Rect.init(0, 0, 72, 6);

    try testing.expectEqual(@as(usize, 1), kb.conflictCount());
    try testing.expectEqual(@as(usize, 3), kb.visibleCount());

    // Filter to conflicts with `c`.
    try testing.expect(kb.handleKey(.{ .code = .{ .char = 'c' } }, area));
    try testing.expectEqual(@as(usize, 1), kb.visibleCount());

    // Press Enter -> rebind index 1.
    try testing.expect(kb.handleKey(.{ .code = .enter }, area));
    const req = kb.takeRequest().?;
    try testing.expectEqual(KeybindingAction.rebind, req.action);
    try testing.expectEqual(@as(usize, 1), req.index);

    // Press `w` -> edit_when, `x` -> remove, `r` -> reset.
    try testing.expect(kb.handleKey(.{ .code = .{ .char = 'w' } }, area));
    try testing.expectEqual(KeybindingAction.edit_when, kb.takeRequest().?.action);
    try testing.expect(kb.handleKey(.{ .code = .{ .char = 'x' } }, area));
    try testing.expectEqual(KeybindingAction.remove, kb.takeRequest().?.action);
    try testing.expect(kb.handleKey(.{ .code = .{ .char = 'r' } }, area));
    try testing.expectEqual(KeybindingAction.reset, kb.takeRequest().?.action);

    // Wide UTF-8 command renders safely.
    const wide: KeybindingsEditor = .{
        .items = &.{.{ .command = "編集.フォーマット", .chord = "Ctrl+K" }},
    };
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 28, 3));
    defer buf.deinit();
    wide.render(buf.area, &buf);

    try expectRender(testing.allocator, 0, 0, kb, "");
    try expectRender(testing.allocator, 1, 1, KeybindingsEditor{}, "N");
}
