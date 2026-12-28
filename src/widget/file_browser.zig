//! `FileBrowser`: goes through folders to pick a file, with room for a
//! preview.
//!
//! ```zig
//! var names: [64 * 1024]u8 = undefined;
//! var entries: [2048]zui.FileEntry = undefined;
//! browser: zui.FileBrowser = .{ .names = &names, .entries = &entries },
//! ...
//! try browser.open(io, ".");
//! if (browser.handleKey(key, io, area)) if (browser.takePicked()) |path| ...;
//! ```
//!
//! Folders are read right away, as in `PathInput`.

const Filter = @import("../filter.zig").Filter;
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

const Dir = std.Io.Dir;

pub const FileEntry = struct { start: u32, len: u16, folder: bool };

pub const FileBrowser = struct {
    /// Memory for the names in a folder, and one entry for each.
    names: []u8,
    entries: []FileEntry,
    len: usize = 0,
    /// The folder held more than there was memory for.
    truncated: bool = false,
    path_bytes: [max_path]u8 = undefined,
    path_len: usize = 0,
    /// Typing narrows down the names.
    filter: Filter = .{},
    /// Row as shown.
    selected: usize = 0,
    offset: usize = 0,
    show_hidden: bool = false,
    /// Share of the width for a preview, 0 for none. Draw it yourself in
    /// `areas(area).preview`, for the file at `selectedPath`.
    preview: u16 = 0,
    focused: bool = true,
    picked: bool = false,
    /// Why a folder could not be opened.
    error_message: ?[]const u8 = null,
    header_style: Style = Style.default.withBold(),
    style: Style = .{},
    folder_style: Style = Style.default.withFg(.blue),
    selected_style: Style = Style.default.withReverse(),
    border_style: Style = Style.default.withDim(),
    filter_style: Style = Style.default.withDim(),
    error_style: Style = Style.default.withFg(.red),

    pub const max_path = 4096;

    pub fn path(self: *const FileBrowser) []const u8 {
        return self.path_bytes[0..self.path_len];
    }

    fn nameOf(self: *const FileBrowser, entry: FileEntry) []const u8 {
        return self.names[entry.start..][0..entry.len];
    }

    /// Goes to a folder. A relative path counts from the current directory of
    /// the program. When it cannot be read, the browser stays where it was.
    pub fn open(self: *FileBrowser, io: std.Io, folder: []const u8) !void {
        var dir = if (std.fs.path.isAbsolute(folder))
            try Dir.openDirAbsolute(io, folder, .{ .iterate = true })
        else
            try Dir.cwd().openDir(io, folder, .{ .iterate = true });
        defer dir.close(io);
        // `folder` may be part of `path_bytes`.
        var real: [max_path]u8 = undefined;
        const n = try dir.realPath(io, &real);
        @memcpy(self.path_bytes[0..n], real[0..n]);
        self.path_len = n;
        self.len = 0;
        self.truncated = false;
        self.filter.clear();
        self.selected = 0;
        self.offset = 0;
        self.error_message = null;
        var used: usize = 0;
        var it = dir.iterate();
        while (it.next(io) catch null) |entry| {
            if (self.len == self.entries.len or used + entry.name.len > self.names.len) {
                self.truncated = true;
                break;
            }
            var folder_entry = entry.kind == .directory;
            if (entry.kind == .sym_link) {
                if (dir.statFile(io, entry.name, .{})) |stat| folder_entry = stat.kind == .directory else |_| {}
            }
            @memcpy(self.names[used..][0..entry.name.len], entry.name);
            self.entries[self.len] = .{ .start = @intCast(used), .len = @intCast(entry.name.len), .folder = folder_entry };
            used += entry.name.len;
            self.len += 1;
        }
        std.mem.sort(FileEntry, self.entries[0..self.len], self, lessThan);
    }

    fn lessThan(self: *FileBrowser, a: FileEntry, b: FileEntry) bool {
        if (a.folder != b.folder) return a.folder;
        return std.ascii.lessThanIgnoreCase(self.nameOf(a), self.nameOf(b));
    }

    fn isShown(self: *const FileBrowser, entry: FileEntry) bool {
        const name = self.nameOf(entry);
        const wants_hidden = self.show_hidden or std.mem.startsWith(u8, self.filter.text(), ".");
        return (name[0] != '.' or wants_hidden) and self.filter.matches(name);
    }

    pub fn count(self: *const FileBrowser) usize {
        var n: usize = 0;
        for (self.entries[0..self.len]) |entry| n += @intFromBool(self.isShown(entry));
        return n;
    }

    fn entryAt(self: *const FileBrowser, row: usize) ?FileEntry {
        var left = row;
        for (self.entries[0..self.len]) |entry| {
            if (!self.isShown(entry)) continue;
            if (left == 0) return entry;
            left -= 1;
        }
        return null;
    }

    pub fn selectedIsFolder(self: *const FileBrowser) bool {
        return if (self.entryAt(self.selected)) |entry| entry.folder else false;
    }

    /// The full path of the entry under the cursor. `out` needs `max_path`
    /// bytes.
    pub fn selectedPath(self: *const FileBrowser, out: []u8) ?[]const u8 {
        const entry = self.entryAt(self.selected) orelse return null;
        const here = self.path();
        const between = if (here.len > 0 and std.fs.path.isSep(here[here.len - 1])) "" else std.fs.path.sep_str;
        return std.fmt.bufPrint(out, "{s}{s}{s}", .{ here, between, self.nameOf(entry) }) catch null;
    }

    /// The file that was picked since the last call. `out` needs `max_path`
    /// bytes.
    pub fn takePicked(self: *FileBrowser, out: []u8) ?[]const u8 {
        if (!self.picked) return null;
        self.picked = false;
        return self.selectedPath(out);
    }

    fn enter(self: *FileBrowser, io: std.Io) void {
        const entry = self.entryAt(self.selected) orelse return;
        if (!entry.folder) {
            self.picked = true;
            return;
        }
        var out: [max_path]u8 = undefined;
        const target = self.selectedPath(&out) orelse return;
        self.open(io, target) catch |err| {
            self.error_message = @errorName(err);
        };
    }

    fn leave(self: *FileBrowser, io: std.Io) void {
        const parent = std.fs.path.dirname(self.path()) orelse return;
        var old: [max_path]u8 = undefined;
        const name = std.fs.path.basename(self.path());
        @memcpy(old[0..name.len], name);
        self.open(io, parent) catch |err| {
            self.error_message = @errorName(err);
            return;
        };
        // Back on the folder it came from.
        for (0..self.count()) |row| {
            if (std.mem.eql(u8, self.nameOf(self.entryAt(row).?), old[0..name.len])) self.selected = row;
        }
    }

    /// Up, Down and paging move, Enter or Right opens a folder, and Enter
    /// picks a file. Left, or Backspace without a filter, goes up a folder.
    /// Letters filter, and Escape clears that. Returns whether the key was
    /// consumed. `area` is the one passed to `render`.
    pub fn handleKey(self: *FileBrowser, key: Key, io: std.Io, area: Rect) bool {
        if (!self.focused or key.mods.ctrl or key.mods.alt) return false;
        const height = self.areas(area).list.height;
        if (key.is(.enter)) {
            self.enter(io);
        } else if (key.is(.right)) {
            if (self.selectedIsFolder()) self.enter(io);
        } else if (key.is(.left) or (key.is(.backspace) and self.filter.len == 0)) {
            self.leave(io);
        } else if (key.is(.escape)) {
            if (self.filter.len == 0) return false;
            self.filter.clear();
            self.selected = 0;
        } else if (Viewport.Move.fromKey(key)) |move| {
            const total = self.count();
            if (total > 0) self.selected = (Viewport{ .total = total, .height = height }).moved(self.selected, move);
        } else {
            if (!self.filter.handleKey(key)) return false;
            self.selected = 0;
        }
        self.offset = (Viewport{ .total = self.count(), .height = height, .offset = self.offset }).reveal(self.selected);
        return true;
    }

    /// A left press selects, a second one opens, and the wheel scrolls.
    /// Returns whether the event was consumed.
    pub fn handleMouse(self: *FileBrowser, event: MouseEvent, io: std.Io, area: Rect) bool {
        const list = self.areas(area).list;
        if (!list.contains(event.position())) return false;
        const window: Viewport = .{ .total = self.count(), .height = list.height, .offset = self.offset };
        if (event.scrolled(self.offset, window.maxOffset())) |offset| {
            self.offset = offset;
            return true;
        }
        if (!event.isLeft(.press)) return false;
        const row = window.rowAt(list, event.position()) orelse return false;
        if (row == self.selected) self.enter(io) else self.selected = row;
        return true;
    }

    pub const Areas = struct { list: Rect = .{}, divider: Rect = .{}, preview: Rect = .{} };

    pub fn areas(self: *const FileBrowser, area: Rect) Areas {
        const body: Rect = .init(area.x, area.y + @min(area.height, 1), area.width, area.height -| 1);
        const share: u16 = @intCast(@as(u32, area.width) * @min(self.preview, 90) / 100);
        if (share < 8) return .{ .list = body };
        const w = area.width - share;
        return .{
            .list = .init(body.x, body.y, w - 1, body.height),
            .divider = .init(body.x + w - 1, body.y, 1, body.height),
            .preview = .init(body.x + w, body.y, share, body.height),
        };
    }

    pub fn render(self: FileBrowser, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        self.renderHeader(.init(area.x, area.y, area.width, 1), buf);
        const parts = self.areas(area);
        buf.fill(parts.divider, "│", self.border_style);
        for (0..parts.list.height) |i| {
            const row = self.offset +| i;
            const entry = self.entryAt(row) orelse return;
            const line: Rect = .init(parts.list.x, parts.list.y + @as(u16, @intCast(i)), parts.list.width, 1);
            const base = if (entry.folder) self.folder_style.over(self.style) else self.style;
            const st = if (row == self.selected) self.selected_style else base;
            if (row == self.selected) buf.fill(line, " ", st);
            const symbol = if (entry.folder) "▸ " else "  ";
            const x = buf.setString(line.x, line.y, symbol, line.width, st);
            (Content{ .text = self.nameOf(entry) }).draw(.init(x, line.y, line.right() - x, 1), buf, st, .left, "…");
        }
    }

    fn renderHeader(self: FileBrowser, line: Rect, buf: *Buffer) void {
        const note, const st = if (self.error_message) |message| .{ message, self.error_style } else .{ self.filter.text(), self.filter_style };
        const w = if (note.len == 0) 0 else @min(text.width(note) +| 3, line.width / 2);
        // The end of a path says more than its start.
        var shown = self.path();
        const room = line.width - w;
        var cut = false;
        while (text.width(shown) > room - @intFromBool(cut and room > 0)) {
            cut = true;
            shown = shown[text.nextBoundary(shown, 0)..];
        }
        const x = buf.setString(line.x, line.y, if (cut) "…" else "", room, self.header_style);
        _ = buf.setString(x, line.y, shown, line.x + room - x, self.header_style);
        if (w < 4) return;
        const at = buf.setString(line.x + room, line.y, if (self.error_message == null) " / " else " ! ", w, st);
        _ = buf.setString(at, line.y, note, line.right() - at, st);
    }
};

test "browsing, filtering and picking" {
    const testing = std.testing;
    const io = testing.io;
    var tmp = testing.tmpDir(.{ .iterate = true });
    defer tmp.cleanup();
    try tmp.dir.createDirPath(io, "menu/soups");
    for ([_][]const u8{ "menu/Bill.txt", "menu/apple.txt", "menu/.hidden" }) |name| try tmp.dir.writeFile(io, .{ .sub_path = name, .data = "" });
    var root: [FileBrowser.max_path]u8 = undefined;
    const base = root[0..try tmp.dir.realPath(io, &root)];

    var names: [1024]u8 = undefined;
    var entries: [8]FileEntry = undefined;
    var browser: FileBrowser = .{ .names = &names, .entries = &entries };
    try browser.open(io, base);
    const area: Rect = .init(0, 0, 30, 6);
    try testing.expectEqual(1, browser.count());
    try testing.expect(browser.handleKey(.{ .code = .right }, io, area));
    try testing.expectEqual(3, browser.count());
    var buf = try Buffer.init(testing.allocator, area);
    defer buf.deinit();
    browser.render(area, &buf);
    const shown = try @import("../testing.zig").dump(testing.allocator, &buf);
    defer testing.allocator.free(shown);
    try testing.expect(std.mem.indexOf(u8, shown, "menu") != null);
    for ([_][]const u8{ "▸ soups", "  apple.txt", "  Bill.txt" }, 1..) |expected, y| {
        const row = try @import("../testing.zig").rowText(testing.allocator, &buf, @intCast(y));
        defer testing.allocator.free(row);
        try testing.expectEqualStrings(expected, std.mem.trimEnd(u8, row, " "));
    }
    for ("ill") |c| _ = browser.handleKey(.{ .code = .{ .char = c } }, io, area);
    try testing.expectEqual(1, browser.count());
    var out: [FileBrowser.max_path]u8 = undefined;
    try testing.expectEqual(null, browser.takePicked(&out));
    _ = browser.handleKey(.{ .code = .enter }, io, area);
    try testing.expectEqualStrings("Bill.txt", std.fs.path.basename(browser.takePicked(&out).?));
    _ = browser.handleKey(.{ .code = .escape }, io, area);
    _ = browser.handleKey(.{ .code = .enter }, io, area);
    try testing.expectEqualStrings("soups", std.fs.path.basename(browser.path()));
    try testing.expectEqual(0, browser.count());
    _ = browser.handleKey(.{ .code = .left }, io, area);
    _ = browser.handleKey(.{ .code = .backspace }, io, area);
    try testing.expectEqualStrings(base, browser.path());
    try testing.expectError(error.FileNotFound, browser.open(io, "no-such-folder-here"));
    try testing.expectEqualStrings(base, browser.path());
    browser.preview = 50;
    try testing.expectEqual(Rect.init(15, 1, 15, 5), browser.areas(area).preview);
    for (0..12) |w| for (0..4) |h| {
        var small = try Buffer.init(testing.allocator, .init(0, 0, @intCast(w), @intCast(h)));
        defer small.deinit();
        browser.error_message = if (w % 2 == 0) "AccessDenied" else null;
        browser.render(small.area, &small);
    };
}
