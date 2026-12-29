//! The editing that `TextInput` and `TextArea` have in common: selection,
//! undo, clipboard, and moving by character, word and line.
//!
//! These functions work on any struct with the fields `value`, `allocator`,
//! `cursor`, `anchor`, `history` and `clipboard`.

const std = @import("std");
const bidi = @import("bidi.zig");
const buffer_mod = @import("buffer.zig");
const event_mod = @import("event.zig");
const txt = @import("text.zig");

const Allocator = std.mem.Allocator;
const Key = event_mod.Key;

/// What was changed, for undo and redo.
pub const History = struct {
    done: std.ArrayList(Change) = .empty,
    undone: std.ArrayList(Change) = .empty,
    /// The next change starts a new step, even if it follows the last one.
    sealed: bool = true,

    /// Steps kept.
    pub const limit = 500;

    const Change = struct {
        at: usize,
        /// The removed text, then the text put in its place.
        bytes: std.ArrayList(u8),
        removed: usize,
        cursor: usize,

        fn before(self: Change) []const u8 {
            return self.bytes.items[0..self.removed];
        }

        fn after(self: Change) []const u8 {
            return self.bytes.items[self.removed..];
        }
    };

    pub fn deinit(self: *History, allocator: Allocator) void {
        self.clear(allocator);
        self.done.deinit(allocator);
        self.undone.deinit(allocator);
    }

    pub fn clear(self: *History, allocator: Allocator) void {
        drop(allocator, &self.done);
        drop(allocator, &self.undone);
        self.sealed = true;
    }

    fn drop(allocator: Allocator, list: *std.ArrayList(Change)) void {
        for (list.items) |*change| {
            // A field may hold a password.
            std.crypto.secureZero(u8, change.bytes.items);
            change.bytes.deinit(allocator);
        }
        list.clearRetainingCapacity();
    }

    fn record(self: *History, allocator: Allocator, at: usize, removed: []const u8, added: []const u8, cursor: usize) !void {
        drop(allocator, &self.undone);
        // Letters typed one after the other are one step, up to a space.
        if (!self.sealed and removed.len == 0 and self.done.items.len > 0) {
            const last = &self.done.items[self.done.items.len - 1];
            const text = last.after();
            const same_word = text.len > 0 and (isBlank(added[0]) or !isBlank(text[text.len - 1]));
            if (last.at + text.len == at and same_word) return last.bytes.appendSlice(allocator, added);
        }
        var bytes: std.ArrayList(u8) = try .initCapacity(allocator, removed.len + added.len);
        errdefer bytes.deinit(allocator);
        bytes.appendSliceAssumeCapacity(removed);
        bytes.appendSliceAssumeCapacity(added);
        if (self.done.items.len == limit) {
            var oldest = self.done.orderedRemove(0);
            oldest.bytes.deinit(allocator);
        }
        try self.done.append(allocator, .{ .at = at, .bytes = bytes, .removed = removed.len, .cursor = cursor });
        self.sealed = false;
    }
};

fn isBlank(byte: u8) bool {
    return byte == ' ' or byte == '\n' or byte == '\t';
}

pub const Range = struct { start: usize, end: usize };

/// The selected bytes, or null when nothing is selected.
pub fn selection(self: anytype) ?Range {
    const anchor = @min(self.anchor orelse return null, self.value.items.len);
    if (anchor == self.cursor) return null;
    return .{ .start = @min(anchor, self.cursor), .end = @max(anchor, self.cursor) };
}

/// Puts `new` in place of some bytes, as one step to undo.
pub fn replace(self: anytype, start: usize, end: usize, new: []const u8) !void {
    if (start == end and new.len == 0) return;
    try self.value.ensureUnusedCapacity(self.allocator, new.len);
    try self.history.record(self.allocator, start, self.value.items[start..end], new, self.cursor);
    announce(self, start, self.value.items.len - (end - start) + new.len);
    self.value.replaceRangeAssumeCapacity(start, end - start, new);
    self.cursor = start + new.len;
    self.anchor = null;
}

/// Tells a widget that keeps something about its text that this is about to
/// change from `at` on.
fn announce(self: anytype, at: usize, new_len: usize) void {
    if (@hasDecl(std.meta.Child(@TypeOf(self)), "textChanges")) self.textChanges(at, new_len);
}

/// Types over the selection, or at the cursor.
pub fn insert(self: anytype, new: []const u8) !void {
    const range = selection(self) orelse Range{ .start = self.cursor, .end = self.cursor };
    try replace(self, range.start, range.end, new);
}

/// Deletes the selection, or the bytes up to `other` when there is none.
fn delete(self: anytype, other: usize) !void {
    const range = selection(self) orelse Range{ .start = @min(self.cursor, other), .end = @max(self.cursor, other) };
    try replace(self, range.start, range.end, "");
}

/// Undoes one step. Returns whether there was one.
pub fn undo(self: anytype) !bool {
    const history: *History = &self.history;
    try history.undone.ensureUnusedCapacity(self.allocator, 1);
    const change = history.done.getLastOrNull() orelse return false;
    announce(self, change.at, self.value.items.len - change.after().len + change.before().len);
    try self.value.replaceRange(self.allocator, change.at, change.after().len, change.before());
    history.undone.appendAssumeCapacity(history.done.pop().?);
    history.sealed = true;
    self.cursor = change.cursor;
    self.anchor = null;
    return true;
}

pub fn redo(self: anytype) !bool {
    const history: *History = &self.history;
    try history.done.ensureUnusedCapacity(self.allocator, 1);
    const change = history.undone.getLastOrNull() orelse return false;
    announce(self, change.at, self.value.items.len - change.before().len + change.after().len);
    try self.value.replaceRange(self.allocator, change.at, change.before().len, change.after());
    history.done.appendAssumeCapacity(history.undone.pop().?);
    history.sealed = true;
    self.cursor = change.at + change.after().len;
    self.anchor = null;
    return true;
}

/// Moves the cursor. With `extend` the selection grows to there.
pub fn moveTo(self: anytype, to: usize, extend: bool) void {
    if (!extend) {
        self.anchor = null;
    } else if (self.anchor == null) self.anchor = self.cursor;
    self.cursor = to;
    self.history.sealed = true;
}

/// Byte range of the line containing `index`.
pub fn lineBounds(items: []const u8, index: usize) Range {
    const start = if (std.mem.lastIndexOfScalar(u8, items[0..index], '\n')) |nl| nl + 1 else 0;
    const end = if (std.mem.indexOfScalar(u8, items[index..], '\n')) |nl| index + nl else items.len;
    return .{ .start = start, .end = end };
}

fn isWord(byte: u8) bool {
    return std.ascii.isAlphanumeric(byte) or byte == '_' or byte >= 0x80;
}

/// The start of the word before `index`.
pub fn wordBefore(items: []const u8, index: usize) usize {
    var i = index;
    while (i > 0 and !isWord(items[i - 1])) i -= 1;
    while (i > 0 and isWord(items[i - 1])) i -= 1;
    return i;
}

/// The end of the word after `index`.
pub fn wordAfter(items: []const u8, index: usize) usize {
    var i = index;
    while (i < items.len and !isWord(items[i])) i += 1;
    while (i < items.len and isWord(items[i])) i += 1;
    return i;
}

/// Selects the word at `index`, or the one character there when it is not
/// part of a word. Behind the end of a line that is the last one of it.
pub fn selectWord(self: anytype, index: usize) void {
    const items: []const u8 = self.value.items;
    const at = if (index < items.len and items[index] != '\n')
        index
    else if (index > 0 and items[index - 1] != '\n')
        txt.prevBoundary(items, index)
    else
        return moveTo(self, index, false);
    var start = at;
    var end = txt.nextBoundary(items, at);
    if (isWord(items[at])) {
        while (start > 0 and isWord(items[start - 1])) start -= 1;
        while (end < items.len and isWord(items[end])) end += 1;
    }
    moveTo(self, start, false);
    moveTo(self, end, true);
}

/// Back over blanks and then to the next blank, as Ctrl-W does in a shell.
fn blankBefore(items: []const u8, index: usize) usize {
    var i = index;
    while (i > 0 and items[i - 1] == ' ') i -= 1;
    if (i == index and i > 0 and items[i - 1] == '\n') return i - 1;
    while (i > 0 and !isBlank(items[i - 1])) i -= 1;
    return i;
}

/// Room to draw one row aside, to see where the ordering of right-to-left
/// text puts a column.
pub const RowStorage = [bidi.max_units]buffer_mod.Cell;

pub fn rowBuffer(storage: *RowStorage, width: u16) ?buffer_mod.Buffer {
    if (width == 0 or width > storage.len) return null;
    var row: buffer_mod.Buffer = .{ .area = .init(0, 0, width, 1), .cells = storage[0..width], .allocator = undefined };
    row.reset();
    return row;
}

/// `stored` asks for the column in the order of the text, given one on the
/// screen, and `shown` for the opposite.
pub const Order = enum { stored, shown };

/// `row` has the text in the order it is stored in.
pub fn orderedColumn(row: *buffer_mod.Buffer, direction: ?bidi.Direction, col: u16, to: Order) u16 {
    if (col >= row.cells.len) return col;
    // Each cell takes its number along.
    for (row.cells, 0..) |*cell, i| cell.link = @intCast(i);
    row.orderLine(0, 0, row.area.width, direction);
    if (to == .stored) return @intCast(row.cells[col].link);
    for (row.cells, 0..) |cell, i| if (cell.link == col) return @intCast(i);
    return col;
}

/// The keys both widgets share. Returns whether the key was consumed.
/// `secret` keeps the text out of the clipboard.
pub fn handleKey(self: anytype, key: Key, secret: bool) !bool {
    const items: []const u8 = self.value.items;
    const line = lineBounds(items, self.cursor);
    const shift = key.mods.shift;
    const by_word = key.mods.ctrl or key.mods.alt;

    switch (key.code) {
        .char => |cp| {
            if (key.mods.ctrl) {
                switch (cp) {
                    'a' => moveTo(self, line.start, shift),
                    'e' => moveTo(self, line.end, shift),
                    'u' => try replace(self, line.start, self.cursor, ""),
                    'k' => try replace(self, self.cursor, line.end, ""),
                    'w' => try delete(self, blankBefore(items, self.cursor)),
                    'z' => _ = if (shift) try redo(self) else try undo(self),
                    'y' => _ = try redo(self),
                    'c', 'x' => {
                        // Without a selection these stay free for the app.
                        const range = selection(self) orelse return false;
                        if (secret) return false;
                        self.clipboard.clearRetainingCapacity();
                        try self.clipboard.appendSlice(self.allocator, items[range.start..range.end]);
                        if (cp == 'x') try replace(self, range.start, range.end, "");
                    },
                    else => return false,
                }
                return true;
            }
            if (key.mods.alt) {
                switch (cp) {
                    'b' => moveTo(self, wordBefore(items, self.cursor), false),
                    'f' => moveTo(self, wordAfter(items, self.cursor), false),
                    'd' => try delete(self, wordAfter(items, self.cursor)),
                    else => return false,
                }
                return true;
            }
            return false;
        },
        .backspace => try delete(self, if (by_word)
            wordBefore(items, self.cursor)
        else
            txt.prevBoundary(items, self.cursor)),
        .delete => try delete(self, if (by_word)
            wordAfter(items, self.cursor)
        else
            txt.nextBoundary(items, self.cursor)),
        .left, .right => {
            const right = key.code == .right;
            const content = items[line.start..line.end];
            const ordered = !secret and bidi.hasRtl(content);
            // Where the text itself runs from right to left, it goes on to
            // the left.
            const forward = right != (ordered and bidi.directionOf(content) == .rtl);
            const range = selection(self);
            const to = if (by_word)
                (if (forward) wordAfter(items, self.cursor) else wordBefore(items, self.cursor))
            else if (range != null and !shift)
                (if (forward) range.?.end else range.?.start)
            else blk: {
                if (ordered) if (bidi.step(content, self.cursor - line.start, right)) |at| break :blk line.start + at;
                const from = if (!ordered) self.cursor else if (forward) line.end else line.start;
                break :blk if (forward) txt.nextBoundary(items, from) else txt.prevBoundary(items, from);
            };
            moveTo(self, to, shift);
        },
        .home => moveTo(self, if (key.mods.ctrl) 0 else line.start, shift),
        .end => moveTo(self, if (key.mods.ctrl) items.len else line.end, shift),
        else => return false,
    }
    return true;
}
