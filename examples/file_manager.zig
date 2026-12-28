//! Goes through folders with a preview of each file. F2 renames, F7 makes a
//! folder, and Delete removes a file or an empty folder, after asking.

const std = @import("std");
const zui = @import("zui");

const Rect = zui.Rect;
const Style = zui.Style;
const max_path = zui.FileBrowser.max_path;

const Task = enum { rename, new_folder, remove };

const Model = struct {
    io: std.Io,
    browser: zui.FileBrowser,
    input: zui.TextInput,
    /// What the dialog on screen is for.
    task: ?Task = null,
    dialog: zui.Dialog = .{},
    /// The entry it is about.
    target: [max_path]u8 = undefined,
    target_len: usize = 0,
    message: [256]u8 = undefined,
    toast: zui.Toast = .{},

    /// The start of the file in the preview.
    content: []u8,
    content_len: usize = 0,
    previewed: [max_path]u8 = undefined,
    previewed_len: usize = 0,
    preview: Preview = .{ .note = "" },
    area: Rect = .{},
    dialog_area: Rect = .{},

    const Preview = union(enum) {
        note: []const u8,
        text: zui.Paragraph,
        markdown: zui.Markdown,
        code: zui.CodeView,
        bytes: zui.HexView,
    };

    /// `memory` holds the names and the preview.
    fn init(gpa: std.mem.Allocator, io: std.Io, names: []u8, entries: []zui.FileEntry, content: []u8) Model {
        return .{ .io = io, .browser = .{ .names = names, .entries = entries, .preview = 60 }, .input = .init(gpa), .content = content };
    }

    fn targetPath(self: *const Model) []const u8 {
        return self.target[0..self.target_len];
    }

    fn ask(self: *Model, task: Task) !void {
        if (task == .new_folder) {
            self.target_len = self.browser.path().len;
            @memcpy(self.target[0..self.target_len], self.browser.path());
        } else {
            self.target_len = (self.browser.selectedPath(&self.target) orelse return).len;
        }
        const name = std.fs.path.basename(self.targetPath());
        self.task = task;
        self.dialog = switch (task) {
            .rename => .{ .title = " Rename ", .message = "New name", .buttons = &.{ "Rename", "Cancel" }, .body_height = 1 },
            .new_folder => .{ .title = " New folder ", .message = "Name", .buttons = &.{ "Create", "Cancel" }, .body_height = 1 },
            .remove => .{
                .title = " Delete ",
                .message = std.fmt.bufPrint(&self.message, "Delete {s} for good?", .{name[0..@min(name.len, 200)]}) catch unreachable,
                .buttons = &.{ "Delete", "Cancel" },
                // Enter alone must not delete anything.
                .selected = 1,
            },
        };
        self.dialog.borders = .rounded;
        try self.input.setText(if (task == .rename) name else "");
        self.input.focused = true;
    }

    fn carryOut(self: *Model) void {
        const task = self.task orelse return;
        self.task = null;
        if (self.dialog.selected == 1) return;
        self.perform(task) catch |err| return self.toast.push(.danger, switch (err) {
            error.DirNotEmpty => "The folder is not empty",
            error.PathAlreadyExists => "There is one with that name already",
            error.BadName => "That is not a name",
            else => @errorName(err),
        });
        self.toast.push(.success, switch (task) {
            .rename => "Renamed",
            .new_folder => "Folder created",
            .remove => "Deleted",
        });
        const row = self.browser.selected;
        self.browser.open(self.io, self.browser.path()) catch {};
        self.browser.selected = @min(row, self.browser.count() -| 1);
    }

    fn perform(self: *Model, task: Task) !void {
        const cwd = std.Io.Dir.cwd();
        const path = self.targetPath();
        if (task == .remove) {
            const is_folder = self.browser.selectedIsFolder();
            return if (is_folder) cwd.deleteDir(self.io, path) else cwd.deleteFile(self.io, path);
        }
        const name = self.input.text();
        if (name.len == 0 or std.mem.eql(u8, name, ".") or std.mem.eql(u8, name, "..")) return error.BadName;
        for (name) |c| if (std.fs.path.isSep(c)) return error.BadName;
        const folder = if (task == .rename) std.fs.path.dirname(path) orelse return error.BadName else path;
        var scratch: [2 * max_path]u8 = undefined;
        const new = try std.fmt.bufPrint(&scratch, "{s}{s}{s}", .{ folder, std.fs.path.sep_str, name });
        if (task == .new_folder) return cwd.createDir(self.io, new, .default_dir);
        // Renaming would put it in place of what is there.
        if (cwd.access(self.io, new, .{})) |_| return error.PathAlreadyExists else |_| {}
        try cwd.rename(path, cwd, new, self.io);
    }

    fn updatePreview(self: *Model) void {
        var scratch: [max_path]u8 = undefined;
        const path = self.browser.selectedPath(&scratch) orelse "";
        if (std.mem.eql(u8, path, self.previewed[0..self.previewed_len])) return;
        @memcpy(self.previewed[0..path.len], path);
        self.previewed_len = path.len;
        if (path.len == 0) {
            self.preview = .{ .note = "" };
        } else if (self.browser.selectedIsFolder()) {
            self.preview = .{ .note = "Enter opens the folder" };
        } else if (std.Io.Dir.cwd().readFile(self.io, path, self.content)) |content| {
            self.preview = previewOf(path, content);
        } else |err| self.preview = .{ .note = @errorName(err) };
    }

    fn previewOf(path: []const u8, content: []const u8) Preview {
        if (std.mem.indexOfScalar(u8, content, 0) != null) return .{ .bytes = .{ .content = content, .focused = false } };
        const ending = std.fs.path.extension(path);
        if (std.mem.eql(u8, ending, ".md")) return .{ .markdown = .{ .content = content } };
        const languages = .{ .{ ".zig", &zui.syntax.zig }, .{ ".zon", &zui.syntax.zig }, .{ ".json", &zui.syntax.json }, .{ ".sh", &zui.syntax.shell } };
        inline for (languages) |entry| {
            if (std.mem.eql(u8, ending, entry[0])) return .{ .code = .{ .content = content, .language = entry[1], .focused = false } };
        }
        return .{ .text = .{ .content = content } };
    }

    pub fn update(self: *Model, event: zui.Event) zui.Cmd {
        switch (event) {
            .key => |key| {
                if (key.matches('c', .{ .ctrl = true })) return .quit;
                if (self.task) |task| self.handleDialogKey(task, key) catch {} else switch (key.code) {
                    .f => |number| switch (number) {
                        2 => if (self.browser.count() > 0) self.ask(.rename) catch {},
                        7 => self.ask(.new_folder) catch {},
                        8 => self.browser.show_hidden = !self.browser.show_hidden,
                        10 => return .quit,
                        else => {},
                    },
                    .delete => if (self.browser.count() > 0) self.ask(.remove) catch {},
                    else => _ = self.browser.handleKey(key, self.io, self.area),
                }
            },
            .mouse => |mouse| if (self.task != null) {
                if (self.dialog.handleMouse(mouse, self.dialog_area)) self.carryOut();
            } else {
                _ = self.browser.handleMouse(mouse, self.io, self.area);
            },
            .tick => _ = self.toast.advance(100),
            else => {},
        }
        return .none;
    }

    fn handleDialogKey(self: *Model, task: Task, key: zui.Key) !void {
        if (key.is(.enter)) return self.carryOut();
        if (key.is(.escape)) {
            self.task = null;
        } else if (key.is(.tab) or task == .remove) {
            _ = self.dialog.handleKey(key, self.dialog_area);
        } else _ = try self.input.handleKey(key);
    }

    pub fn view(self: *Model, frame: *zui.Frame) void {
        const buf = frame.buffer;
        const rows = zui.areas(2, frame.area, .vertical, .{ .fill, .{ .length = 1 } }, .{});
        self.area = rows[0];
        self.browser.render(rows[0], buf);
        self.updatePreview();
        const at = self.browser.areas(rows[0]).preview;
        switch (self.preview) {
            .note => |note| (zui.Paragraph{ .content = note, .style = Style.default.withDim() }).render(at, buf),
            inline else => |widget| widget.render(at, buf),
        }
        (zui.KeyHints{ .hints = &.{
            .{ .key = "F2", .description = "rename" },
            .{ .key = "F7", .description = "new folder" },
            .{ .key = "F8", .description = "hidden files" },
            .{ .key = "Del", .description = "delete" },
            .{ .key = "F10", .description = "quit" },
        } }).render(rows[1], buf);

        self.toast.render(rows[0], buf);

        if (self.task) |task| {
            (zui.Clear{ .dim = true }).render(rows[0], buf);
            self.dialog_area = self.dialog.place(frame.area, 50);
            (zui.Clear{}).render(self.dialog_area, buf);
            self.dialog.render(self.dialog_area, buf);
            if (task != .remove) {
                const field = self.dialog.bodyArea(self.dialog_area);
                self.input.style = Style.default.withUnderline();
                self.input.scrollToCursor(field.width);
                self.input.render(field, buf);
                frame.setCursor(self.input.cursorPosition(field));
            }
        }
    }
};

pub fn main(init: std.process.Init) !void {
    const arena = init.arena.allocator();
    const args = try init.minimal.args.toSlice(arena);
    var model: Model = .init(init.gpa, init.io, try arena.alloc(u8, 1 << 20), try arena.alloc(zui.FileEntry, 20_000), try arena.alloc(u8, 256 << 10));
    defer model.input.deinit();
    try model.browser.open(init.io, if (args.len > 1) args[1] else ".");
    try zui.run(Model, &model, .{ .allocator = init.gpa, .io = init.io, .mouse = true, .colors = .detect(init.environ_map) });
}

const testing = std.testing;

test "it renames, creates and deletes, and asks first" {
    const io = testing.io;
    var tmp = testing.tmpDir(.{ .iterate = true });
    defer tmp.cleanup();
    try tmp.dir.writeFile(io, .{ .sub_path = "menu.md", .data = "# Soups\n\nramen" });
    try tmp.dir.writeFile(io, .{ .sub_path = "old.txt", .data = "tacos" });

    var names: [4096]u8 = undefined;
    var entries: [32]zui.FileEntry = undefined;
    var content: [1024]u8 = undefined;
    var model: Model = .init(testing.allocator, io, &names, &entries, &content);
    defer model.input.deinit();
    var path: [max_path]u8 = undefined;
    try model.browser.open(io, path[0..try tmp.dir.realPath(io, &path)]);
    var h = try zui.testing.Harness(Model).init(testing.allocator, &model, 70, 16);
    defer h.deinit();
    try h.expectVisible("Soups");

    _ = h.press(.{ .f = 2 });
    try h.expectVisible("Rename");
    _ = h.pressWith(.{ .char = 'u' }, .{ .ctrl = true });
    // It does not take the place of another file.
    try h.send("old.txt");
    _ = h.press(.enter);
    try h.expectVisible("There is one with that name");
    _ = h.press(.{ .f = 2 });
    _ = h.pressWith(.{ .char = 'u' }, .{ .ctrl = true });
    try h.send("soups.md");
    _ = h.press(.enter);
    try tmp.dir.access(io, "soups.md", .{});

    _ = h.press(.{ .f = 7 });
    try h.send("drinks");
    _ = h.press(.enter);
    try h.expectVisible("drinks");

    // Files come after folders. Enter alone leaves the file.
    _ = h.press(.down);
    try h.expectVisible("tacos");
    _ = h.press(.delete);
    try h.expectVisible("Delete old.txt for good?");
    _ = h.press(.enter);
    try tmp.dir.access(io, "old.txt", .{});
    _ = h.press(.delete);
    h.render();
    _ = h.press(.left);
    _ = h.press(.enter);
    try testing.expectError(error.FileNotFound, tmp.dir.access(io, "old.txt", .{}));
    try h.expectNotVisible("old.txt");
}
