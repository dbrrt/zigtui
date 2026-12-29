//! Reading folders for `PathInput` and `FileBrowser`.
//!
//! Both read a folder while they handle a key, unless they have a
//! `FolderReader`. Then the app reads it in a task, so that a slow drive holds
//! up nothing:
//!
//! ```zig
//! pub const Msg = enum { folder_read };
//!
//! pub fn update(self: *Model, event: zui.EventOf(Msg)) zui.CmdOf(Msg) {
//!     switch (event) {
//!         .key => |key| _ = self.browser.handleKey(key, self.io, self.area),
//!         .message => self.browser.finishRead(),
//!         else => {},
//!     }
//!     return if (self.browser.takeRead()) |reader| .start(reader, readFolder) else .none;
//! }
//!
//! fn readFolder(reader: *zui.FolderReader, io: std.Io) Msg {
//!     reader.read(io);
//!     return .folder_read;
//! }
//! ```

const std = @import("std");

const Dir = std.Io.Dir;

pub const max_path = 4096;

/// A name in a folder, by its place in the bytes of all names.
pub const FileEntry = struct { start: u32, len: u16, folder: bool };

/// What to list, and how.
pub const Options = struct {
    /// Only names that start with this.
    prefix: []const u8 = "",
    only_folders: bool = false,
    skip_hidden: bool = false,
    /// Folders before files, and letters without case. Else by bytes.
    folders_first: bool = false,
};

pub const Listing = struct {
    len: usize = 0,
    /// There was more than memory for it.
    truncated: bool = false,
};

pub fn open(io: std.Io, base: Dir, path: []const u8) !Dir {
    return if (std.fs.path.isAbsolute(path))
        Dir.openDirAbsolute(io, path, .{ .iterate = true })
    else
        base.openDir(io, path, .{ .iterate = true });
}

/// Fills `names` and `entries` with what is in `dir`, sorted.
pub fn list(io: std.Io, dir: Dir, options: Options, names: []u8, entries: []FileEntry) Listing {
    var result: Listing = .{};
    var used: usize = 0;
    var it = dir.iterate();
    while (it.next(io) catch null) |entry| {
        if (!std.mem.startsWith(u8, entry.name, options.prefix)) continue;
        if (options.skip_hidden and entry.name[0] == '.') continue;
        var is_folder = entry.kind == .directory;
        if (entry.kind == .sym_link) {
            if (dir.statFile(io, entry.name, .{})) |stat| is_folder = stat.kind == .directory else |_| {}
        }
        if (options.only_folders and !is_folder) continue;
        if (result.len == entries.len or used + entry.name.len > names.len) {
            result.truncated = true;
            break;
        }
        @memcpy(names[used..][0..entry.name.len], entry.name);
        entries[result.len] = .{ .start = @intCast(used), .len = @intCast(entry.name.len), .folder = is_folder };
        used += entry.name.len;
        result.len += 1;
    }
    std.mem.sort(FileEntry, entries[0..result.len], Order{ .names = names, .folders_first = options.folders_first }, Order.lessThan);
    return result;
}

const Order = struct {
    names: []const u8,
    folders_first: bool,

    fn lessThan(self: Order, a: FileEntry, b: FileEntry) bool {
        const x = self.names[a.start..][0..a.len];
        const y = self.names[b.start..][0..b.len];
        if (!self.folders_first) return std.mem.lessThan(u8, x, y);
        if (a.folder != b.folder) return a.folder;
        return std.ascii.lessThanIgnoreCase(x, y);
    }
};

/// Puts `home` in place of a `~` at the start of a path. That is the whole
/// path, or stands before a separator: the `~name` of a shell is left as it
/// is. Null when the result does not fit in `out`.
pub fn expandHome(path: []const u8, home: ?[]const u8, out: []u8) ?[]const u8 {
    const is_home = path.len > 0 and path[0] == '~' and (path.len == 1 or std.fs.path.isSep(path[1]));
    const start, const rest = if (is_home and home != null) .{ home.?, path[1..] } else .{ "", path };
    return std.fmt.bufPrint(out, "{s}{s}", .{ start, rest }) catch null;
}

/// Reads folders in a task, for one widget. Give it to the widget as
/// `reader`, with memory of its own that is as large as that of the widget.
///
/// It reads one folder at a time. Of those asked for meanwhile, the last one
/// is next, and the result in between is dropped.
pub const FolderReader = struct {
    names: []u8,
    entries: []FileEntry,
    /// Asked for, but not started.
    wanted: bool = false,
    reading: bool = false,
    next: Request = .{},

    // From here on it belongs to the task while `reading`.
    current: Request = .{},
    result: Listing = .{},
    /// Why the folder could not be read.
    failure: ?anyerror = null,
    real_bytes: [max_path]u8 = undefined,
    real_len: usize = 0,

    const Request = struct {
        base: ?Dir = null,
        /// The folder, and the prefix right after it.
        bytes: [max_path]u8 = undefined,
        folder_len: usize = 0,
        len: usize = 0,
        options: Options = .{},
    };

    /// Asks for a folder. The widgets do this by themselves.
    pub fn ask(self: *FolderReader, base: Dir, folder: []const u8, options: Options) error{NameTooLong}!void {
        const len = folder.len + options.prefix.len;
        if (len > max_path) return error.NameTooLong;
        self.next.base = base;
        @memcpy(self.next.bytes[0..folder.len], folder);
        @memcpy(self.next.bytes[folder.len..len], options.prefix);
        self.next.folder_len = folder.len;
        self.next.len = len;
        self.next.options = options;
        self.wanted = true;
    }

    pub fn isBusy(self: *const FolderReader) bool {
        return self.wanted or self.reading;
    }

    /// Whether a task should be started now.
    pub fn take(self: *FolderReader) bool {
        if (!self.wanted or self.reading) return false;
        self.current = self.next;
        self.wanted = false;
        self.reading = true;
        return true;
    }

    /// Reads the folder. Call it in the task.
    pub fn read(self: *FolderReader, io: std.Io) void {
        self.result = .{};
        self.failure = null;
        self.readCurrent(io) catch |err| {
            self.failure = err;
        };
    }

    fn readCurrent(self: *FolderReader, io: std.Io) !void {
        const request = &self.current;
        var dir = try open(io, request.base orelse Dir.cwd(), request.bytes[0..request.folder_len]);
        defer dir.close(io);
        self.real_len = try dir.realPath(io, &self.real_bytes);
        var options = request.options;
        options.prefix = request.bytes[request.folder_len..request.len];
        self.result = list(io, dir, options, self.names, self.entries);
    }

    /// Ends a read. Returns whether its result is still wanted.
    pub fn finish(self: *FolderReader) bool {
        if (!self.reading) return false;
        self.reading = false;
        return !self.wanted;
    }

    pub fn realPath(self: *const FolderReader) []const u8 {
        return self.real_bytes[0..self.real_len];
    }
};

const testing = std.testing;

test "a home folder takes the place of ~" {
    var out: [16]u8 = undefined;
    const sep = std.fs.path.sep_str;
    try testing.expectEqualStrings("/home/kim", expandHome("~", "/home/kim", &out).?);
    try testing.expectEqualStrings("/home/kim" ++ sep ++ "a", expandHome("~" ++ sep ++ "a", "/home/kim", &out).?);
    for ([_][]const u8{ "", "~lee/a", "a/~", "/tmp" }) |same| try testing.expectEqualStrings(same, expandHome(same, "/home/kim", &out).?);
    try testing.expectEqualStrings("~", expandHome("~", null, &out).?);
    try testing.expectEqual(null, expandHome("~/tacos/ramen", "/home/kim", &out));
}

test "a reader drops what is no longer wanted" {
    const io = testing.io;
    var tmp = testing.tmpDir(.{ .iterate = true });
    defer tmp.cleanup();
    try tmp.dir.createDirPath(io, "soups");
    for ([_][]const u8{ "b.txt", "A.txt", ".notes" }) |name| try tmp.dir.writeFile(io, .{ .sub_path = name, .data = "" });
    var names: [64]u8 = undefined;
    var entries: [2]FileEntry = undefined;
    var reader: FolderReader = .{ .names = &names, .entries = &entries };
    try testing.expect(!reader.take());
    try reader.ask(tmp.dir, "nowhere", .{});
    try testing.expect(reader.take());
    try reader.ask(tmp.dir, ".", .{ .skip_hidden = true, .folders_first = true });
    // One at a time.
    try testing.expect(!reader.take());
    reader.read(io);
    try testing.expectEqual(error.FileNotFound, reader.failure.?);
    try testing.expect(!reader.finish());
    try testing.expect(reader.take());
    reader.read(io);
    try testing.expect(reader.finish());
    try testing.expect(!reader.isBusy());
    try testing.expectEqual(null, reader.failure);
    try testing.expectEqual(2, reader.result.len);
    try testing.expect(reader.result.truncated);
    try testing.expect(!reader.finish());
    const long: [max_path]u8 = @splat('a');
    try testing.expectError(error.NameTooLong, reader.ask(tmp.dir, &long, .{ .prefix = "b" }));
}
