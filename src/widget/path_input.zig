//! `PathInput`: a path that completes from the file system.
//!
//! It edits a `TextInput` from your model, and reads the folder when the
//! text changes. The folder is read right away, so on a slow network drive a
//! key can take as long as that. Give it a `reader` to read in the background,
//! see `FolderReader`.

const Block = @import("block.zig").Block;
const BorderSet = @import("block.zig").BorderSet;
const placeBeside = @import("popover.zig").placeBeside;
const TextInput = @import("text_input.zig").TextInput;
const Viewport = @import("../viewport.zig").Viewport;
const std = @import("std");
const buffer_mod = @import("../buffer.zig");
const event_mod = @import("../event.zig");
const folder_mod = @import("../folder.zig");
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

const Dir = std.Io.Dir;
const FileEntry = folder_mod.FileEntry;
const FolderReader = folder_mod.FolderReader;

pub const PathInput = struct {
    input: *TextInput,
    /// Where relative paths start.
    dir: Dir,
    /// Offer only folders.
    only_folders: bool = false,
    /// The home folder, for paths that start with `~`. Get it from `HOME`, or
    /// `USERPROFILE` on Windows, in `init.environ_map`. The text keeps the
    /// `~`, so read the path with `expanded`.
    home: ?[]const u8 = null,
    /// Reads folders in the background.
    reader: ?*FolderReader = null,
    /// Tab was pressed before the names were there.
    tab_waits: bool = false,
    /// The text and the folder that were last asked for from `reader`.
    asked_hash: ?u64 = null,
    folder_hash: ?u64 = null,
    names: [max_bytes]u8 = undefined,
    ranges: [max_names]FileEntry = undefined,
    len: usize = 0,
    /// There were more names than fit.
    truncated: bool = false,
    is_open: bool = false,
    highlight: ?usize = null,
    offset: usize = 0,
    focused: bool = false,
    max_popup_height: u16 = 8,
    borders: BorderSet = .plain,
    popup_style: Style = .{},
    popup_selected_style: Style = Style.default.withReverse(),
    folder_style: Style = Style.default.withFg(.blue),

    /// Names kept at a time.
    pub const max_names = 128;
    pub const max_bytes = 8192;
    pub const max_path = folder_mod.max_path;

    fn nameAt(self: *const PathInput, i: usize) []const u8 {
        return self.names[self.ranges[i].start..][0..self.ranges[i].len];
    }

    /// Where the last part of the text starts.
    fn lastPart(path: []const u8) usize {
        var i = path.len;
        while (i > 0 and !std.fs.path.isSep(path[i - 1])) i -= 1;
        return i;
    }

    /// Reads the names that the last part of the text can be completed to.
    /// The keys do this by themselves.
    pub fn refresh(self: *PathInput, io: std.Io) void {
        self.highlight = null;
        self.offset = 0;
        self.tab_waits = false;
        const typed = self.input.text();
        const split = lastPart(typed);
        const options: folder_mod.Options = .{
            .prefix = typed[split..],
            .only_folders = self.only_folders,
            // Hidden names only when asked for.
            .skip_hidden = split == typed.len,
        };
        var full: [max_path]u8 = undefined;
        const folder = if (split == 0) "." else folder_mod.expandHome(typed[0..split], self.home, &full) orelse {
            self.len = 0;
            return;
        };
        if (self.reader) |reader| {
            // The names stay until there are new ones, unless they are from
            // another folder.
            const hash = std.hash.Wyhash.hash(0, folder);
            if (hash != self.folder_hash) self.len = 0;
            self.folder_hash = hash;
            self.asked_hash = std.hash.Wyhash.hash(0, typed);
            reader.ask(self.dir, folder, options) catch {
                self.len = 0;
            };
            return;
        }
        self.len = 0;
        self.truncated = false;
        var dir = folder_mod.open(io, self.dir, folder) catch return;
        defer dir.close(io);
        const found = folder_mod.list(io, dir, options, &self.names, &self.ranges);
        self.len = found.len;
        self.truncated = found.truncated;
    }

    /// The reader, when there is a folder to read. Start a task that calls
    /// `read` on it, and then `finishRead`. Call this after every event.
    pub fn takeRead(self: *PathInput) ?*FolderReader {
        const reader = self.reader orelse return null;
        return if (reader.take()) reader else null;
    }

    /// Shows the names that a task read, and carries out a Tab that waited
    /// for them.
    pub fn finishRead(self: *PathInput, io: std.Io) !void {
        const reader = self.reader orelse return;
        if (!reader.finish()) return;
        self.len = 0;
        self.truncated = reader.result.truncated;
        self.highlight = null;
        self.offset = 0;
        var used: usize = 0;
        for (reader.entries[0..reader.result.len]) |entry| {
            if (self.len == max_names or used + entry.len > max_bytes) {
                self.truncated = true;
                break;
            }
            @memcpy(self.names[used..][0..entry.len], reader.names[entry.start..][0..entry.len]);
            self.ranges[self.len] = .{ .start = @intCast(used), .len = entry.len, .folder = entry.folder };
            used += entry.len;
            self.len += 1;
        }
        self.is_open = self.is_open and self.len > 0;
        if (self.tab_waits) {
            self.tab_waits = false;
            if (self.focused) _ = try self.complete(io);
        }
    }

    /// Whether the names are still being read.
    pub fn isReading(self: *const PathInput) bool {
        return if (self.reader) |reader| reader.isBusy() else false;
    }

    /// The path that was typed, with `home` in place of `~`. Null when it does
    /// not fit in `out`, which needs `max_path` bytes.
    pub fn expanded(self: *const PathInput, out: []u8) ?[]const u8 {
        return folder_mod.expandHome(self.input.text(), self.home, out);
    }

    fn put(self: *PathInput, name: []const u8, folder: bool) !void {
        var full: [4096]u8 = undefined;
        const path = self.input.text();
        const split = lastPart(path);
        const end = if (folder) std.fs.path.sep_str else "";
        const joined = std.fmt.bufPrint(&full, "{s}{s}{s}", .{ path[0..split], name, end }) catch return;
        try self.input.setText(joined);
    }

    fn take(self: *PathInput, io: std.Io, i: usize) !void {
        const folder = self.ranges[i].folder;
        try self.put(self.nameAt(i), folder);
        self.refresh(io);
        // A folder can be gone into further.
        self.is_open = folder and (self.len > 0 or self.isReading());
    }

    /// What all names start with.
    fn common(self: *const PathInput) []const u8 {
        if (self.len == 0) return "";
        // They are sorted, so the first and the last differ the most.
        const a = self.nameAt(0);
        const b = self.nameAt(self.len - 1);
        var n: usize = 0;
        while (n < a.len and n < b.len and a[n] == b[n]) n += 1;
        while (n > 0 and n < a.len and a[n] & 0xc0 == 0x80) n -= 1;
        return a[0..n];
    }

    fn complete(self: *PathInput, io: std.Io) !bool {
        if (self.len == 0) return false;
        const typed = self.input.text().len - lastPart(self.input.text());
        if (self.len == 1) {
            if (typed == self.nameAt(0).len and !self.ranges[0].folder) return false;
            try self.take(io, 0);
            return true;
        }
        if (self.common().len > typed) {
            try self.put(self.common(), false);
            self.refresh(io);
        }
        self.is_open = true;
        return true;
    }

    /// Tab completes as far as there is no choice, and then opens the list.
    /// There, arrows and Tab move, Enter takes a name and Escape closes.
    /// Returns whether the key was consumed. Tab is not when there is nothing
    /// to complete, so it can go to the next field. With a `reader`, a Tab
    /// that comes before the names is consumed, and completes in `finishRead`.
    pub fn handleKey(self: *PathInput, key: Key, io: std.Io) !bool {
        if (!self.focused) return false;
        const tab = key.is(.tab) and !key.mods.shift;
        if (tab and !self.is_open) {
            const at_home = self.home != null and std.mem.eql(u8, self.input.text(), "~");
            if (at_home) try self.input.setText("~" ++ std.fs.path.sep_str);
            if (self.reader) |reader| {
                if (self.asked_hash != std.hash.Wyhash.hash(0, self.input.text())) self.refresh(io);
                if (reader.isBusy()) {
                    self.tab_waits = true;
                    return true;
                }
            } else self.refresh(io);
            return try self.complete(io) or at_home;
        }
        if (self.is_open) {
            if (key.is(.escape)) {
                self.is_open = false;
                return true;
            }
            // These names are about to go.
            if (self.isReading() and (key.is(.down) or key.is(.up) or tab)) return true;
            if (self.len > 0 and (key.is(.down) or key.is(.up) or tab)) {
                self.highlight = if (key.is(.up))
                    (if (self.highlight) |i| (if (i > 0) @min(i, self.len) - 1 else self.len - 1) else self.len - 1)
                else if (self.highlight) |i| (if (i +| 1 < self.len) i + 1 else 0) else 0;
                self.offset = self.view().reveal(self.highlight.?);
                return true;
            }
            if (key.is(.enter)) if (self.highlight) |i| if (i < self.len) {
                try self.take(io, i);
                return true;
            };
        }
        self.input.focused = true;
        const before = std.hash.Wyhash.hash(0, self.input.text());
        const consumed = try self.input.handleKey(key);
        if (std.hash.Wyhash.hash(0, self.input.text()) != before) {
            self.refresh(io);
            self.is_open = self.is_open and (self.len > 0 or self.isReading());
        }
        return consumed;
    }

    fn view(self: *const PathInput) Viewport {
        return .{ .total = self.len, .height = @intCast(@min(self.len, self.max_popup_height)), .offset = self.offset };
    }

    /// A press on a name takes it, and one elsewhere closes the list.
    /// Returns whether the event was consumed.
    pub fn handleMouse(self: *PathInput, event: MouseEvent, io: std.Io, field: Rect, popup: Rect) !bool {
        if (self.is_open and popup.contains(event.position())) {
            const inner = (Block{ .borders = self.borders }).innerArea(popup);
            var window = self.view();
            window.height = inner.height;
            if (event.scrolled(self.offset, window.maxOffset())) |offset| {
                self.offset = offset;
            } else if (event.isLeft(.press)) {
                if (!self.isReading()) if (window.rowAt(inner, event.position())) |row| try self.take(io, row);
            }
            return true;
        }
        if (self.input.handleMouse(event, field)) return true;
        if (!self.is_open or event.action != .press) return false;
        self.is_open = false;
        return true;
    }

    pub fn cursorPosition(self: *const PathInput, area: Rect) ?geometry.Position {
        return if (self.focused) self.input.cursorPosition(area) else null;
    }

    pub fn render(self: PathInput, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        self.input.focused = self.focused;
        self.input.scrollToCursor(area.width);
        self.input.render(area, buf);
    }

    /// Where the list goes. Empty when it is closed.
    pub fn popupArea(self: *const PathInput, field: Rect, screen: Rect) Rect {
        if (!self.is_open or self.len == 0) return .{};
        return placeBeside(field, screen, .{ .width = field.width, .height = self.view().height + 2 }, .below, .left);
    }

    /// Draws the list. Call it after the rest of the frame.
    pub fn renderPopup(self: *const PathInput, area: Rect, buf: *Buffer) void {
        if (!self.is_open or area.isEmpty()) return;
        buf.fill(area, " ", self.popup_style);
        const frame: Block = .{ .borders = self.borders, .style = self.popup_style };
        frame.render(area, buf);
        const inner = frame.innerArea(area);
        for (0..inner.height) |i| {
            const index = self.offset +| i;
            if (index >= self.len) return;
            const row: Rect = .init(inner.x, inner.y + @as(u16, @intCast(i)), inner.width, 1);
            const folder = self.ranges[index].folder;
            const base = if (folder) self.folder_style.over(self.popup_style) else self.popup_style;
            const st = if (index == self.highlight) self.popup_selected_style else base;
            if (index == self.highlight) buf.fill(row, " ", st);
            const x = buf.setString(row.x, row.y, self.nameAt(index), row.width, st);
            if (folder) _ = buf.setString(x, row.y, std.fs.path.sep_str, row.right() - x, st);
        }
    }
};

test "a path completes step by step" {
    const testing = std.testing;
    const io = testing.io;
    var tmp = testing.tmpDir(.{ .iterate = true });
    defer tmp.cleanup();
    try tmp.dir.createDirPath(io, "recipes/soups");
    for ([_][]const u8{ "recipes/ramen.txt", "recipes/ramen-spicy.txt", "recipes/.notes", "bill.txt" }) |name|
        try tmp.dir.writeFile(io, .{ .sub_path = name, .data = "" });
    var input: TextInput = .init(testing.allocator);
    defer input.deinit();
    var path: PathInput = .{ .input = &input, .dir = tmp.dir, .focused = true };
    const tab: Key = .{ .code = .tab };
    const sep = std.fs.path.sep_str;

    try input.setText("re");
    try testing.expect(try path.handleKey(tab, io));
    try testing.expectEqualStrings("recipes" ++ sep, input.text());
    try testing.expectEqual(3, path.len);
    path.is_open = false;
    _ = try path.handleKey(.{ .code = .{ .char = 'r' } }, io);
    _ = try path.handleKey(tab, io);
    try testing.expectEqualStrings("recipes" ++ sep ++ "ramen", input.text());
    try testing.expect(path.is_open);
    const field: Rect = .init(0, 0, 24, 1);
    const popup = path.popupArea(field, .init(0, 0, 24, 9));
    try testing.expectEqual(Rect.init(0, 1, 24, 4), popup);
    var buf = try Buffer.init(testing.allocator, .init(0, 0, 24, 5));
    defer buf.deinit();
    path.render(field, &buf);
    path.renderPopup(popup, &buf);
    _ = try path.handleKey(.{ .code = .down }, io);
    _ = try path.handleKey(.{ .code = .down }, io);
    _ = try path.handleKey(.{ .code = .enter }, io);
    try testing.expectEqualStrings("recipes" ++ sep ++ "ramen.txt", input.text());
    // Nothing is left to complete, so Tab is for the form.
    try testing.expect(!try path.handleKey(tab, io));
    try input.setText("recipes/.");
    path.refresh(io);
    try testing.expectEqualStrings(".notes", path.nameAt(0));
    try input.setText("nowhere/x");
    try testing.expect(!try path.handleKey(tab, io));
    path.only_folders = true;
    try input.setText("");
    path.refresh(io);
    try testing.expectEqual(1, path.len);
}

test "names are read in the background, from the home folder too" {
    const testing = std.testing;
    const io = testing.io;
    var tmp = testing.tmpDir(.{ .iterate = true });
    defer tmp.cleanup();
    try tmp.dir.createDirPath(io, "recipes/soups");
    for ([_][]const u8{ "recipes/ramen.txt", "recipes/ramen-spicy.txt" }) |name| try tmp.dir.writeFile(io, .{ .sub_path = name, .data = "" });
    var home: [PathInput.max_path]u8 = undefined;
    var names: [256]u8 = undefined;
    var entries: [8]FileEntry = undefined;
    var reader: FolderReader = .{ .names = &names, .entries = &entries };
    var input: TextInput = .init(testing.allocator);
    defer input.deinit();
    var path: PathInput = .{
        .input = &input,
        .dir = tmp.dir,
        .focused = true,
        .home = home[0..try tmp.dir.realPath(io, &home)],
        .reader = &reader,
    };
    const tab: Key = .{ .code = .tab };
    const sep = std.fs.path.sep_str;

    // Tab waits for the names.
    try input.setText("~");
    try testing.expect(try path.handleKey(tab, io));
    try testing.expectEqualStrings("~" ++ sep, input.text());
    path.takeRead().?.read(io);
    try testing.expectEqual(null, path.takeRead());
    try path.finishRead(io);
    try testing.expectEqualStrings("~" ++ sep ++ "recipes" ++ sep, input.text());
    try testing.expect(path.is_open);
    const field: Rect = .init(0, 0, 24, 1);
    try testing.expect(path.popupArea(field, .init(0, 0, 24, 9)).isEmpty());
    path.takeRead().?.read(io);
    // Typing meanwhile makes that out of date.
    _ = try path.handleKey(.{ .code = .{ .char = 's' } }, io);
    try path.finishRead(io);
    try testing.expectEqual(0, path.len);
    path.takeRead().?.read(io);
    try path.finishRead(io);
    try testing.expectEqualStrings("soups", path.nameAt(0));
    try testing.expect(!path.isReading());

    // Names that are there already are used at once.
    path.is_open = false;
    try testing.expect(try path.handleKey(tab, io));
    try testing.expectEqualStrings("~" ++ sep ++ "recipes" ++ sep ++ "soups" ++ sep, input.text());
    path.takeRead().?.read(io);
    try path.finishRead(io);
    try testing.expect(!path.is_open);
    try testing.expect(!try path.handleKey(tab, io));
    var out: [PathInput.max_path]u8 = undefined;
    try testing.expect(std.mem.startsWith(u8, path.expanded(&out).?, path.home.?));
}
