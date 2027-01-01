//! A VS Code-like terminal workbench and code editor: collapsible file
//! explorer, fuzzy quick open (`Ctrl+P`), command palette (`F1` / `Ctrl+Shift+P`),
//! multi-tab syntax-highlighted `CodeEditor`, sticky scroll (`StickyContext`),
//! minimap, find & replace (`Ctrl+F` / `Ctrl+H`), workspace search & replace
//! (`Ctrl+Shift+F`), symbol outline, bottom panel (`Ctrl+J`: Problems, TODOs,
//! Output), interactive Settings (`Ctrl+,`), Keyboard Shortcuts (`Ctrl+K`),
//! Welcome page, and right-click context menus.
//!
//! Moving between tiles: `Ctrl+Alt+Arrows` go to the tile on that side from
//! anywhere, `Shift+F6` visits each tile in turn, and `F6` switches between the
//! side bar and the editor. Outside text fields, plain arrows also leave a tile
//! at its edge.
//!
//! Run on a folder or file: `zig build example-vscode -- [path]`
//! `--screenshot [view]` prints one frame as text without a terminal.

const std = @import("std");
const zui = @import("zui");
const icons = @import("vscode_icons.zig");

const Rect = zui.Rect;
const Style = zui.Style;
const max_path = zui.FileBrowser.max_path;
const max_file_bytes = 2 * 1024 * 1024;
const max_workspace_entries = 4096;
const max_search_files = 128;
/// The selected item of the tile that has the focus.
const focused_style = Style.default.withFg(.black).withBg(.bright_cyan).withBold();

/// How an icon of the activity bar looks, with its color.
const IconState = enum {
    inactive,
    active,
    focused,

    fn color(self: IconState) [3]u8 {
        return switch (self) {
            .inactive => .{ 150, 160, 175 },
            .active => .{ 125, 225, 245 },
            .focused => .{ 20, 24, 32 },
        };
    }
};
/// One for each item of the activity bar.
const activity_icons = [_]icons.Icon{ .files, .search, .layers, .outline, .gear };
const IconSet = [activity_icons.len][std.enums.values(IconState).len]icons.Pixels;

const SidebarView = enum(usize) {
    explorer = 0,
    search = 1,
    buffers = 2,
    outline = 3,
};

const FocusZone = enum {
    activity_bar,
    sidebar,
    tabs,
    find_bar,
    editor,
    panel,
};

const EditorSurface = enum {
    buffer,
    settings,
    keybindings,
};

const Direction = enum {
    left,
    right,
    up,
    down,

    fn fromKey(key: zui.Key) ?Direction {
        return switch (key.code) {
            .left => .left,
            .right => .right,
            .up => .up,
            .down => .down,
            else => null,
        };
    }
};

const DialogTask = enum {
    new_file,
    new_folder,
    rename,
    delete_entry,
    unsaved_close,
    unsaved_quit,
};

const CommandId = enum(usize) {
    save = 1,
    save_all = 2,
    new_file = 3,
    new_folder = 4,
    close_tab = 5,
    toggle_sidebar = 6,
    toggle_minimap = 7,
    toggle_wrap = 8,
    toggle_hidden = 9,
    find = 10,
    replace = 11,
    quick_open = 12,
    go_to_line = 13,
    view_explorer = 14,
    view_search = 15,
    view_buffers = 16,
    view_outline = 17,
    focus_explorer = 18,
    focus_editor = 19,
    quit = 20,
    focus_tabs = 21,
    focus_activity_bar = 22,
    go_to_symbol = 23,
    toggle_sticky_scroll = 24,
    toggle_breadcrumbs = 25,
    toggle_panel = 26,
    view_problems = 27,
    view_todos = 28,
    view_output = 29,
    open_settings = 30,
    open_keybindings = 31,
    toggle_comment = 32,
    move_line_up = 33,
    move_line_down = 34,
    duplicate_line = 35,
    toggle_zen_mode = 36,
    close_other_tabs = 37,
    close_saved_tabs = 38,
    pin_tab = 39,
    rename_entry = 40,
    delete_entry = 41,
    open_palette = 42,
};

const palette_commands = [_]zui.Command{
    .{ .id = @intFromEnum(CommandId.save), .name = "Save File", .key = "Ctrl+S", .group = "File" },
    .{ .id = @intFromEnum(CommandId.save_all), .name = "Save All Files", .group = "File" },
    .{ .id = @intFromEnum(CommandId.new_file), .name = "New File", .key = "Ctrl+N", .group = "File" },
    .{ .id = @intFromEnum(CommandId.new_folder), .name = "New Folder", .group = "File" },
    .{ .id = @intFromEnum(CommandId.rename_entry), .name = "Rename File or Folder...", .key = "F2", .group = "File" },
    .{ .id = @intFromEnum(CommandId.delete_entry), .name = "Delete File or Folder...", .group = "File" },
    .{ .id = @intFromEnum(CommandId.close_tab), .name = "Close Editor", .key = "Ctrl+W", .group = "File" },
    .{ .id = @intFromEnum(CommandId.close_other_tabs), .name = "Close Other Editors", .group = "File" },
    .{ .id = @intFromEnum(CommandId.close_saved_tabs), .name = "Close Saved Editors", .group = "File" },
    .{ .id = @intFromEnum(CommandId.pin_tab), .name = "Pin / Unpin Editor", .group = "File" },
    .{ .id = @intFromEnum(CommandId.quick_open), .name = "Go to File...", .key = "Ctrl+P", .group = "Go" },
    .{ .id = @intFromEnum(CommandId.go_to_symbol), .name = "Go to Symbol in Editor...", .key = "Ctrl+Shift+O", .group = "Go" },
    .{ .id = @intFromEnum(CommandId.go_to_line), .name = "Go to Line...", .key = "Ctrl+G", .group = "Go" },
    .{ .id = @intFromEnum(CommandId.find), .name = "Find in File", .key = "Ctrl+F", .group = "Edit" },
    .{ .id = @intFromEnum(CommandId.replace), .name = "Find and Replace", .key = "Ctrl+H", .group = "Edit" },
    .{ .id = @intFromEnum(CommandId.toggle_comment), .name = "Toggle Line Comment", .key = "Ctrl+/", .group = "Edit" },
    .{ .id = @intFromEnum(CommandId.move_line_up), .name = "Move Line Up", .key = "Alt+Up", .group = "Edit" },
    .{ .id = @intFromEnum(CommandId.move_line_down), .name = "Move Line Down", .key = "Alt+Down", .group = "Edit" },
    .{ .id = @intFromEnum(CommandId.duplicate_line), .name = "Duplicate Line Down", .key = "Shift+Alt+Down", .group = "Edit" },
    .{ .id = @intFromEnum(CommandId.toggle_sidebar), .name = "Toggle Primary Side Bar", .key = "Ctrl+B", .group = "View" },
    .{ .id = @intFromEnum(CommandId.toggle_panel), .name = "Toggle Bottom Panel", .key = "Ctrl+J", .group = "View" },
    .{ .id = @intFromEnum(CommandId.view_problems), .name = "Show Problems", .key = "Ctrl+Shift+M", .group = "View" },
    .{ .id = @intFromEnum(CommandId.view_todos), .name = "Show Workspace TODOs", .group = "View" },
    .{ .id = @intFromEnum(CommandId.view_output), .name = "Show Output", .key = "Ctrl+Shift+U", .group = "View" },
    .{ .id = @intFromEnum(CommandId.focus_explorer), .name = "Focus File Explorer", .key = "F6", .group = "View" },
    .{ .id = @intFromEnum(CommandId.focus_editor), .name = "Focus Code Editor", .key = "Tab", .group = "View" },
    .{ .id = @intFromEnum(CommandId.focus_tabs), .name = "Focus Editor Tabs", .group = "View" },
    .{ .id = @intFromEnum(CommandId.focus_activity_bar), .name = "Focus Activity Bar", .group = "View" },
    .{ .id = @intFromEnum(CommandId.toggle_minimap), .name = "Toggle Minimap", .key = "Alt+M", .group = "View" },
    .{ .id = @intFromEnum(CommandId.toggle_sticky_scroll), .name = "Toggle Sticky Scroll", .group = "View" },
    .{ .id = @intFromEnum(CommandId.toggle_breadcrumbs), .name = "Toggle Breadcrumbs", .group = "View" },
    .{ .id = @intFromEnum(CommandId.toggle_wrap), .name = "Toggle Word Wrap", .key = "Alt+Z", .group = "View" },
    .{ .id = @intFromEnum(CommandId.toggle_hidden), .name = "Toggle Hidden Files", .group = "View" },
    .{ .id = @intFromEnum(CommandId.toggle_zen_mode), .name = "Toggle Zen Mode", .key = "Alt+Shift+Z", .group = "View" },
    .{ .id = @intFromEnum(CommandId.view_explorer), .name = "Show Explorer", .group = "View" },
    .{ .id = @intFromEnum(CommandId.view_search), .name = "Show Search", .key = "Ctrl+Shift+F", .group = "View" },
    .{ .id = @intFromEnum(CommandId.view_buffers), .name = "Show Open Editors", .group = "View" },
    .{ .id = @intFromEnum(CommandId.view_outline), .name = "Show Outline", .group = "View" },
    .{ .id = @intFromEnum(CommandId.open_settings), .name = "Open Settings", .key = "Ctrl+,", .group = "Preferences" },
    .{ .id = @intFromEnum(CommandId.open_keybindings), .name = "Open Keyboard Shortcuts", .key = "Ctrl+K", .group = "Preferences" },
    .{ .id = @intFromEnum(CommandId.quit), .name = "Quit Workbench", .key = "Ctrl+Q", .group = "File" },
};

const welcome_actions = [_]zui.code.StartAction{
    .{ .id = "new_file", .icon = "+", .label = "New File...", .shortcut = "Ctrl+N" },
    .{ .id = "quick_open", .icon = "▸", .label = "Go to File...", .shortcut = "Ctrl+P" },
    .{ .id = "search", .icon = "⌕", .label = "Find in Files...", .shortcut = "Ctrl+Shift+F" },
    .{ .id = "panel", .icon = "▤", .label = "Problems & Output Panel", .shortcut = "Ctrl+J" },
    .{ .id = "settings", .icon = "⚙", .label = "Open Settings", .shortcut = "Ctrl+," },
    .{ .id = "keybindings", .icon = "⌘", .label = "Keyboard Shortcuts", .shortcut = "Ctrl+K" },
};

const keybinding_items = [_]zui.code.KeybindingItem{
    .{ .command = "workbench.action.showCommands", .chord = "F1 / Ctrl+Shift+P", .when = "global" },
    .{ .command = "workbench.action.quickOpen", .chord = "Ctrl+P", .when = "global" },
    .{ .command = "workbench.action.gotoSymbol", .chord = "Ctrl+Shift+O", .when = "editorFocus" },
    .{ .command = "workbench.action.gotoLine", .chord = "Ctrl+G", .when = "editorFocus" },
    .{ .command = "workbench.action.files.save", .chord = "Ctrl+S", .when = "editorFocus" },
    .{ .command = "workbench.action.files.newFile", .chord = "Ctrl+N", .when = "global" },
    .{ .command = "workbench.action.closeActiveEditor", .chord = "Ctrl+W", .when = "global" },
    .{ .command = "actions.find", .chord = "Ctrl+F", .when = "editorFocus" },
    .{ .command = "editor.action.startFindReplaceAction", .chord = "Ctrl+H", .when = "editorFocus" },
    .{ .command = "workbench.view.search", .chord = "Ctrl+Shift+F", .when = "global" },
    .{ .command = "editor.action.commentLine", .chord = "Ctrl+/", .when = "editorTextFocus" },
    .{ .command = "editor.action.moveLinesUpAction", .chord = "Alt+Up", .when = "editorTextFocus" },
    .{ .command = "editor.action.moveLinesDownAction", .chord = "Alt+Down", .when = "editorTextFocus" },
    .{ .command = "editor.action.copyLinesDownAction", .chord = "Shift+Alt+Down", .when = "editorTextFocus" },
    .{ .command = "workbench.action.toggleSidebarVisibility", .chord = "Ctrl+B", .when = "global" },
    .{ .command = "workbench.action.togglePanel", .chord = "Ctrl+J", .when = "global" },
    .{ .command = "workbench.actions.view.problems", .chord = "Ctrl+Shift+M", .when = "global" },
    .{ .command = "workbench.action.output.toggleOutput", .chord = "Ctrl+Shift+U", .when = "global" },
    .{ .command = "editor.action.toggleMinimap", .chord = "Alt+M", .when = "global" },
    .{ .command = "editor.action.toggleWordWrap", .chord = "Alt+Z", .when = "editorFocus" },
    .{ .command = "workbench.action.toggleZenMode", .chord = "Alt+Shift+Z", .when = "global" },
    .{ .command = "workbench.action.openSettings", .chord = "Ctrl+,", .when = "global" },
    .{ .command = "workbench.action.openGlobalKeybindings", .chord = "Ctrl+K", .when = "global" },
    .{ .command = "workbench.action.focusSideBar", .chord = "F6", .when = "global" },
    .{ .command = "workbench.action.navigateTiles", .chord = "Ctrl+Alt+Arrows", .when = "global" },
    .{ .command = "workbench.action.quit", .chord = "Ctrl+Q", .when = "global" },
};

const keybinding_commands = [keybinding_items.len]CommandId{
    .open_palette,
    .quick_open,
    .go_to_symbol,
    .go_to_line,
    .save,
    .new_file,
    .close_tab,
    .find,
    .replace,
    .view_search,
    .toggle_comment,
    .move_line_up,
    .move_line_down,
    .duplicate_line,
    .toggle_sidebar,
    .toggle_panel,
    .view_problems,
    .view_output,
    .toggle_minimap,
    .toggle_wrap,
    .toggle_zen_mode,
    .open_settings,
    .open_keybindings,
    .focus_explorer,
    .focus_editor,
    .quit,
};

const PanelTab = enum(usize) {
    problems = 0,
    todos = 1,
    output = 2,
};

const editor_context_items = [_]zui.MenuItem{
    .{ .label = "Go to Symbol...", .key = "Ctrl+Shift+O", .id = @intFromEnum(CommandId.go_to_symbol) },
    .{ .label = "Go to Line...", .key = "Ctrl+G", .id = @intFromEnum(CommandId.go_to_line) },
    zui.MenuItem.separator,
    .{ .label = "Toggle Line Comment", .key = "Ctrl+/", .id = @intFromEnum(CommandId.toggle_comment) },
    .{ .label = "Move Line Up", .key = "Alt+Up", .id = @intFromEnum(CommandId.move_line_up) },
    .{ .label = "Move Line Down", .key = "Alt+Down", .id = @intFromEnum(CommandId.move_line_down) },
    .{ .label = "Duplicate Line", .key = "Shift+Alt+Down", .id = @intFromEnum(CommandId.duplicate_line) },
    zui.MenuItem.separator,
    .{ .label = "Find", .key = "Ctrl+F", .id = @intFromEnum(CommandId.find) },
    .{ .label = "Replace", .key = "Ctrl+H", .id = @intFromEnum(CommandId.replace) },
    zui.MenuItem.separator,
    .{ .label = "Save", .key = "Ctrl+S", .id = @intFromEnum(CommandId.save) },
};

const explorer_context_items = [_]zui.MenuItem{
    .{ .label = "New File...", .key = "Ctrl+N", .id = @intFromEnum(CommandId.new_file) },
    .{ .label = "New Folder...", .id = @intFromEnum(CommandId.new_folder) },
    zui.MenuItem.separator,
    .{ .label = "Rename...", .id = @intFromEnum(CommandId.rename_entry) },
    .{ .label = "Delete", .id = @intFromEnum(CommandId.delete_entry) },
    zui.MenuItem.separator,
    .{ .label = "Toggle Hidden Files", .id = @intFromEnum(CommandId.toggle_hidden) },
};

const tab_context_items = [_]zui.MenuItem{
    .{ .label = "Pin / Unpin Tab", .id = @intFromEnum(CommandId.pin_tab) },
    zui.MenuItem.separator,
    .{ .label = "Close Tab", .key = "Ctrl+W", .id = @intFromEnum(CommandId.close_tab) },
    .{ .label = "Close Other Tabs", .id = @intFromEnum(CommandId.close_other_tabs) },
    .{ .label = "Close Saved Tabs", .id = @intFromEnum(CommandId.close_saved_tabs) },
};

fn wildcardMatch(pattern: []const u8, candidate: []const u8) bool {
    var pi: usize = 0;
    var ci: usize = 0;
    var star_pi: ?usize = null;
    var star_ci: usize = 0;
    while (ci < candidate.len) {
        if (pi < pattern.len and (pattern[pi] == '?' or pattern[pi] == candidate[ci])) {
            pi += 1;
            ci += 1;
        } else if (pi < pattern.len and pattern[pi] == '*') {
            star_pi = pi;
            pi += 1;
            star_ci = ci;
        } else if (star_pi) |sp| {
            pi = sp + 1;
            star_ci += 1;
            ci = star_ci;
        } else {
            return false;
        }
    }
    while (pi < pattern.len and pattern[pi] == '*') pi += 1;
    return pi == pattern.len;
}

fn matchesGlobList(rel_path: []const u8, raw_csv: []const u8) bool {
    const base = std.fs.path.basename(rel_path);
    var parts = std.mem.splitScalar(u8, raw_csv, ',');
    while (parts.next()) |raw| {
        const pat = std.mem.trim(u8, raw, " \t");
        if (pat.len == 0) continue;
        const target = if (std.mem.indexOfScalar(u8, pat, '/') != null) rel_path else base;
        if (wildcardMatch(pat, target)) return true;
    }
    return false;
}

const ParsedTodo = struct {
    kind: @FieldType(zui.code.TodoComment, "kind"),
    author: []const u8,
    text: []const u8,
};

fn extractTodoTag(line: []const u8) ?ParsedTodo {
    const tags = [_]struct { label: []const u8, kind: @FieldType(zui.code.TodoComment, "kind") }{
        .{ .label = "FIXME", .kind = .fixme },
        .{ .label = "TODO", .kind = .todo },
        .{ .label = "HACK", .kind = .hack },
        .{ .label = "NOTE", .kind = .note },
    };
    const comment_pos = std.mem.indexOf(u8, line, "//") orelse
        std.mem.indexOfScalar(u8, line, '#') orelse
        std.mem.indexOf(u8, line, "--") orelse
        std.mem.indexOf(u8, line, "/*") orelse return null;
    const scope = line[comment_pos..];

    for (tags) |t| {
        const idx = std.mem.indexOf(u8, scope, t.label) orelse continue;
        if (idx > 0) {
            const prev = scope[idx - 1];
            if (std.ascii.isAlphanumeric(prev) or prev == '_') continue;
        }
        var rest = scope[idx + t.label.len ..];
        if (rest.len == 0) continue;
        const next_c = rest[0];
        if (next_c != ':' and next_c != '(' and next_c != ' ' and next_c != '\t') continue;

        var author: []const u8 = "";
        if (rest[0] == '(') {
            if (std.mem.indexOfScalar(u8, rest[1..], ')')) |close_idx| {
                author = std.mem.trim(u8, rest[1 .. 1 + close_idx], " \t");
                rest = rest[2 + close_idx ..];
            }
        }
        rest = std.mem.trimStart(u8, rest, ": \t-");
        rest = std.mem.trimEnd(u8, rest, " \t\r*/");
        if (rest.len == 0) rest = t.label;
        return .{ .kind = t.kind, .author = author, .text = rest };
    }
    return null;
}

const LanguageInfo = struct {
    name: []const u8,
    syntax: ?*const zui.syntax.Language,
    comment: []const u8,
};

fn languageForPath(path: []const u8) LanguageInfo {
    const ext = std.fs.path.extension(path);
    if (ext.len > 1) {
        const bare = ext[1..];
        if (zui.syntax.Language.named(bare)) |lang| {
            const comment: []const u8 = if (std.mem.eql(u8, lang.name, "python") or
                std.mem.eql(u8, lang.name, "shell") or
                std.mem.eql(u8, lang.name, "toml") or
                std.mem.eql(u8, lang.name, "yaml"))
                "#"
            else if (std.mem.eql(u8, lang.name, "sql"))
                "--"
            else if (std.mem.eql(u8, lang.name, "json") or
                std.mem.eql(u8, lang.name, "markdown") or
                std.mem.eql(u8, lang.name, "diff"))
                ""
            else
                "//";
            return .{ .name = lang.name, .syntax = lang, .comment = comment };
        }
    }
    const base = std.fs.path.basename(path);
    if (std.mem.eql(u8, base, "Justfile") or std.mem.eql(u8, base, "Makefile")) {
        return .{ .name = "shell", .syntax = &zui.syntax.shell, .comment = "#" };
    }
    return .{ .name = "text", .syntax = null, .comment = "//" };
}

const BufferDoc = struct {
    allocator: std.mem.Allocator,
    path: []u8,
    abs_path: []u8,
    title: []u8,
    area: zui.TextArea,
    lang: LanguageInfo,
    saved_hash: u64,
    pinned: bool = false,
    preview: bool = false,
    symbols: std.ArrayList(zui.code.Symbol) = .empty,
    symbol_strings: std.ArrayList([]u8) = .empty,
    symbol_hash: u64 = 0,

    fn init(allocator: std.mem.Allocator, rel_path: []const u8, abs_path: []const u8, text: []const u8) !BufferDoc {
        var area = zui.TextArea.init(allocator);
        errdefer area.deinit();
        const lang = languageForPath(rel_path);
        area.language = lang.syntax;
        area.line_numbers = true;
        area.auto_indent = true;
        area.tab_key = .spaces;
        try area.setText(text);
        area.cursor = 0;

        const path_copy = try allocator.dupe(u8, rel_path);
        errdefer allocator.free(path_copy);
        const abs_copy = try allocator.dupe(u8, abs_path);
        errdefer allocator.free(abs_copy);
        const title_copy = try allocator.dupe(u8, std.fs.path.basename(rel_path));
        errdefer allocator.free(title_copy);

        var doc: BufferDoc = .{
            .allocator = allocator,
            .path = path_copy,
            .abs_path = abs_copy,
            .title = title_copy,
            .area = area,
            .lang = lang,
            .saved_hash = hashText(text),
        };
        try doc.refreshSymbols();
        return doc;
    }

    fn deinit(self: *BufferDoc) void {
        self.clearSymbols();
        self.symbols.deinit(self.allocator);
        self.symbol_strings.deinit(self.allocator);
        self.area.deinit();
        self.allocator.free(self.path);
        self.allocator.free(self.abs_path);
        self.allocator.free(self.title);
    }

    fn clearSymbols(self: *BufferDoc) void {
        for (self.symbol_strings.items) |s| self.allocator.free(s);
        self.symbol_strings.clearRetainingCapacity();
        self.symbols.clearRetainingCapacity();
    }

    fn isDirty(self: *const BufferDoc) bool {
        return hashText(self.area.text()) != self.saved_hash;
    }

    fn markSaved(self: *BufferDoc) void {
        self.saved_hash = hashText(self.area.text());
        self.preview = false;
    }

    fn setPaths(self: *BufferDoc, rel_path: []const u8, abs_path: []const u8) !void {
        const new_path = try self.allocator.dupe(u8, rel_path);
        errdefer self.allocator.free(new_path);
        const new_abs = try self.allocator.dupe(u8, abs_path);
        errdefer self.allocator.free(new_abs);
        const new_title = try self.allocator.dupe(u8, std.fs.path.basename(rel_path));
        errdefer self.allocator.free(new_title);

        self.allocator.free(self.path);
        self.allocator.free(self.abs_path);
        self.allocator.free(self.title);
        self.path = new_path;
        self.abs_path = new_abs;
        self.title = new_title;
        self.lang = languageForPath(rel_path);
        self.area.language = self.lang.syntax;
        self.symbol_hash = 0;
        try self.refreshSymbols();
    }

    fn refreshSymbols(self: *BufferDoc) !void {
        const content = self.area.text();
        const h = hashText(content);
        if (h == self.symbol_hash and self.symbols.items.len > 0) return;
        self.symbol_hash = h;
        self.clearSymbols();

        var line_no: usize = 1;
        var lines = std.mem.splitScalar(u8, content, '\n');
        while (lines.next()) |raw| : (line_no += 1) {
            const trimmed = std.mem.trimStart(u8, raw, " \t");
            if (trimmed.len == 0) continue;
            const indent = raw.len - trimmed.len;
            const depth: u16 = @intCast(@min(indent / 4, 4));
            if (extractSymbol(self.lang.name, trimmed)) |sym| {
                const name_copy = try self.allocator.dupe(u8, sym.name);
                errdefer self.allocator.free(name_copy);
                try self.symbol_strings.append(self.allocator, name_copy);
                const detail_copy: []const u8 = if (sym.detail.len > 0) blk: {
                    const d = try self.allocator.dupe(u8, sym.detail);
                    errdefer self.allocator.free(d);
                    try self.symbol_strings.append(self.allocator, d);
                    break :blk d;
                } else "";
                try self.symbols.append(self.allocator, .{
                    .name = name_copy,
                    .kind = sym.kind,
                    .line = line_no,
                    .depth = depth,
                    .detail = detail_copy,
                });
            }
        }
    }
};

const ParsedSymbol = struct {
    name: []const u8,
    kind: zui.code.Symbol.Kind,
    detail: []const u8 = "",
};

fn extractSymbol(lang_name: []const u8, trimmed: []const u8) ?ParsedSymbol {
    if (std.mem.eql(u8, lang_name, "markdown")) {
        if (trimmed[0] == '#') {
            const text = std.mem.trim(u8, trimmed, "# \t\r");
            if (text.len > 0) return .{ .name = text, .kind = .module };
        }
        return null;
    }

    const rest_pub = if (std.mem.startsWith(u8, trimmed, "pub ")) trimmed[4..] else trimmed;
    if (std.mem.startsWith(u8, rest_pub, "fn ")) {
        const name = identPrefix(rest_pub[3..]);
        if (name.len > 0) return .{ .name = name, .kind = .function };
    }
    if (std.mem.startsWith(u8, rest_pub, "def ")) {
        const name = identPrefix(rest_pub[4..]);
        if (name.len > 0) return .{ .name = name, .kind = .function };
    }
    if (std.mem.startsWith(u8, rest_pub, "func ")) {
        const name = identPrefix(rest_pub[5..]);
        if (name.len > 0) return .{ .name = name, .kind = .function };
    }
    if (std.mem.startsWith(u8, rest_pub, "class ") or std.mem.startsWith(u8, rest_pub, "struct ")) {
        const skip: usize = if (std.mem.startsWith(u8, rest_pub, "class ")) 6 else 7;
        const name = identPrefix(rest_pub[skip..]);
        if (name.len > 0) return .{ .name = name, .kind = .type };
    }
    if (std.mem.startsWith(u8, rest_pub, "const ")) {
        const after = std.mem.trimStart(u8, rest_pub[6..], " ");
        const name = identPrefix(after);
        if (name.len > 0) {
            if (std.mem.indexOf(u8, after, "struct") != null or
                std.mem.indexOf(u8, after, "enum") != null or
                std.mem.indexOf(u8, after, "union") != null)
            {
                return .{ .name = name, .kind = .type };
            }
            return .{ .name = name, .kind = .constant };
        }
    }
    if (std.mem.startsWith(u8, trimmed, "test \"")) {
        const body = trimmed[6..];
        if (std.mem.indexOfScalar(u8, body, '"')) |end| {
            if (end > 0) return .{ .name = body[0..end], .kind = .@"test" };
        }
    }
    return null;
}

fn identPrefix(s: []const u8) []const u8 {
    const start = std.mem.trimStart(u8, s, " \t");
    var i: usize = 0;
    while (i < start.len) : (i += 1) {
        const c = start[i];
        if (!(std.ascii.isAlphanumeric(c) or c == '_' or c == '-')) break;
    }
    return start[0..i];
}

fn replaceSelection(area: *zui.TextArea, rep: []const u8) !void {
    if (rep.len == 0) {
        if (area.anchor != null and area.anchor.? != area.cursor) {
            _ = try area.handleKey(.{ .code = .backspace });
        }
    } else {
        try area.paste(rep);
    }
}

fn hashText(s: []const u8) u64 {
    return std.hash.Wyhash.hash(0, s);
}

const RawEntry = struct {
    name: []const u8,
    is_dir: bool,
    is_symlink: bool,
};

fn rawEntryLess(_: void, a: RawEntry, b: RawEntry) bool {
    if (a.is_dir != b.is_dir) return a.is_dir;
    return std.ascii.lessThanIgnoreCase(a.name, b.name);
}

pub const Model = struct {
    allocator: std.mem.Allocator,
    io: std.Io,
    root_path: []u8,
    root_name: []u8,
    show_hidden: bool = false,
    show_minimap: bool = true,
    show_sticky_scroll: bool = true,
    show_breadcrumbs: bool = true,
    word_wrap: bool = false,
    line_numbers: bool = true,
    auto_indent: bool = true,
    auto_close_brackets: bool = true,
    tab_width: u16 = 4,

    zen_mode: bool = false,
    zen_saved_sidebar: bool = true,
    zen_saved_minimap: bool = true,
    zen_saved_panel: bool = false,
    zen_saved_breadcrumbs: bool = true,

    focus: FocusZone = .editor,
    editor_surface: EditorSurface = .buffer,
    sidebar_view: SidebarView = .explorer,
    need_fit: bool = true,

    // Workbench chrome
    activity_bar: zui.code.ActivityBar = .{
        .items = &.{
            .{ .id = "explorer", .tile = .files, .label = "Explorer" },
            .{ .id = "search", .tile = .search, .label = "Search" },
            .{ .id = "buffers", .tile = .layers, .label = "Buffers" },
            .{ .id = "outline", .tile = .outline, .label = "Outline" },
            .{ .id = "commands", .tile = .settings, .label = "Commands", .bottom = true },
        },
        .sidebar_open = true,
        .inactive_style = zui.Style.default.withFg(.rgbOf(150, 160, 175)),
        .badge_style = zui.Style.default.withFg(.cyan).withBold(),
    },
    activity_items: [5]zui.code.ActivityItem = .{
        .{ .id = "explorer", .tile = .files, .label = "Explorer" },
        .{ .id = "search", .tile = .search, .label = "Search" },
        .{ .id = "buffers", .tile = .layers, .label = "Buffers" },
        .{ .id = "outline", .tile = .outline, .label = "Outline" },
        .{ .id = "commands", .tile = .settings, .label = "Commands", .bottom = true },
    },
    /// Set when the terminal shows images.
    icon_set: ?*IconSet = null,
    sidebar_split: zui.SplitPane = undefined, // initialized in `init`
    /// The row of the mouse while it is on the divider or drags it.
    divider_hover: ?u16 = null,
    panel_split: zui.SplitPane = undefined, // initialized in `init`
    panel_divider_hover: ?u16 = null,
    /// Last reported mouse position, for live pointer shapes.
    mouse_pos: ?zui.Position = null,

    // Sidebar views
    explorer: zui.code.FileExplorer = .{ .title = "EXPLORER", .show_header = false },
    explorer_entries: std.ArrayList(zui.code.ExplorerEntry) = .empty,
    explorer_strings: std.ArrayList([]u8) = .empty,
    expanded_dirs: std.ArrayList([]u8) = .empty,

    workspace_search: zui.code.WorkspaceSearch = .{ .show_header = false },
    ws_search_focused_input: bool = true,
    search_results: zui.code.SearchResults = .{ .empty_text = "Type to search workspace" },
    search_files: std.ArrayList(zui.code.SearchFile) = .empty,
    search_hits: std.ArrayList([]zui.code.SearchHit) = .empty,
    search_folded: std.ArrayList(bool) = .empty,
    search_strings: std.ArrayList([]u8) = .empty,

    buffers_view: zui.code.WorkspaceBuffers = .{},
    buffer_items: std.ArrayList(zui.code.BufferEntry) = .empty,
    buffer_lang_strings: std.ArrayList([]u8) = .empty,

    outline: zui.code.SymbolOutline = .{},

    // Editor, tabs, sticky scroll & workbench surfaces
    buffers: std.ArrayList(BufferDoc) = .empty,
    active_buffer: usize = 0,
    tabs_bar: zui.code.EditorTabs = .{ .show_split_button = false },
    tab_items: std.ArrayList(zui.code.EditorTab) = .empty,
    sticky_context: zui.code.StickyContext = .{},
    minimap: zui.code.Minimap = .{},
    minimap_marks: std.ArrayList(zui.code.Minimap.Mark) = .empty,

    welcome_page: zui.code.WelcomePage = .{
        .title = "ZigCode",
        .subtitle = "Editing evolved, in the terminal",
        .actions = &welcome_actions,
    },
    welcome_recent: [5]zui.code.RecentWorkspace = undefined,
    welcome_recent_len: usize = 0,
    welcome_walkthroughs: [3]zui.code.WalkthroughItem = .{
        .{ .id = "explore", .title = "Navigate files & symbols (Ctrl+P / Ctrl+Shift+O)", .done = 0, .total = 1 },
        .{ .id = "search", .title = "Search & replace across workspace (Ctrl+Shift+F)", .done = 0, .total = 1 },
        .{ .id = "customize", .title = "Inspect Problems/TODOs & Settings (Ctrl+J / Ctrl+,)", .done = 0, .total = 1 },
    },

    settings_editor: zui.code.SettingsEditor = .{},
    settings_items: [9]zui.code.SettingItem = undefined,
    keybindings_editor: zui.code.KeybindingsEditor = .{ .items = &keybinding_items },

    // Bottom panel (Problems / TODOs / Output)
    panel_open: bool = false,
    output_panel: zui.code.OutputPanel = .{
        .channel = "Workbench",
    },
    panel_tabs: [3]zui.code.OutputPanelTab = .{
        .{ .title = "PROBLEMS" },
        .{ .title = "TODOS" },
        .{ .title = "OUTPUT" },
    },
    diagnostics_list: zui.code.DiagnosticsList = .{ .empty_text = "No problems detected in workspace" },
    diag_files: std.ArrayList(zui.code.DiagnosticFile) = .empty,
    diag_slices: std.ArrayList([]zui.code.Diagnostic) = .empty,
    diag_folded: std.ArrayList(bool) = .empty,
    diag_strings: std.ArrayList([]u8) = .empty,

    todo_scanner: zui.code.TodoScanner = .{ .empty_text = "No TODO/FIXME comments found in workspace" },
    todo_items: std.ArrayList(zui.code.TodoComment) = .empty,
    todo_strings: std.ArrayList([]u8) = .empty,

    output_lines: std.ArrayList(zui.code.OutputLine) = .empty,
    output_strings: std.ArrayList([]u8) = .empty,
    log_seq: u32 = 0,
    analysis_dirty: bool = true,

    // In-file find & replace
    find_open: bool = false,
    find_replace_mode: bool = false,
    find_query: zui.TextInput,
    find_replace: zui.TextInput,
    find_bar: zui.code.FindReplaceBar = undefined,

    // Overlays
    quick_open: zui.code.QuickOpen = .{},
    quick_open_items: std.ArrayList(zui.code.QuickOpenItem) = .empty,
    quick_open_strings: std.ArrayList([]u8) = .empty,
    quick_open_mode_cache: zui.code.QuickOpenMode = .files,
    palette: zui.CommandPalette = .{ .commands = &palette_commands },
    context_menu: zui.ContextMenu = .{},

    // Modal dialog (file ops / unsaved changes)
    dialog_task: ?DialogTask = null,
    dialog: zui.Dialog = .{},
    dialog_input: zui.TextInput,
    dialog_target_rel: [max_path]u8 = undefined,
    dialog_target_len: usize = 0,
    dialog_pending_tab: usize = 0,
    dialog_message_buf: [256]u8 = undefined,

    // Feedback
    toast: zui.Toast = .{},
    status_note: [128]u8 = undefined,
    status_note_len: usize = 0,

    // Layout rects from last `view` for mouse & key dispatch
    screen_area: Rect = .{},
    activity_area: Rect = .{},
    split_area: Rect = .{},
    main_split_area: Rect = .{},
    sidebar_area: Rect = .{},
    sidebar_body_area: Rect = .{},
    search_input_area: Rect = .{},
    search_list_area: Rect = .{},
    tabs_area: Rect = .{},
    breadcrumbs_area: Rect = .{},
    find_area: Rect = .{},
    sticky_area: Rect = .{},
    editor_area: Rect = .{},
    minimap_area: Rect = .{},
    panel_area: Rect = .{},
    dialog_area: Rect = .{},

    pub fn init(allocator: std.mem.Allocator, io: std.Io, start_path: []const u8) !Model {
        const cwd = std.Io.Dir.cwd();
        var is_file = false;
        var dir_path: []const u8 = start_path;
        var open_file_rel: ?[]const u8 = null;

        if (cwd.statFile(io, start_path, .{})) |stat| {
            if (stat.kind != .directory) {
                is_file = true;
                dir_path = std.fs.path.dirname(start_path) orelse ".";
                open_file_rel = std.fs.path.basename(start_path);
            }
        } else |_| {}

        var dir = try zui.folder.open(io, cwd, dir_path);
        defer dir.close(io);
        var real_buf: [max_path]u8 = undefined;
        const real_len = try dir.realPath(io, &real_buf);
        const root_copy = try allocator.dupe(u8, real_buf[0..real_len]);
        errdefer allocator.free(root_copy);
        const name_copy = try allocator.dupe(u8, std.fs.path.basename(root_copy));
        errdefer allocator.free(name_copy);

        var m: Model = .{
            .allocator = allocator,
            .io = io,
            .root_path = root_copy,
            .root_name = name_copy,
            .sidebar_split = .{
                .ratio = 0.25,
                .min_first = 18,
                .min_second = 24,
                .style = Style.default.withDim(),
                .focused_style = Style.default.withFg(.bright_cyan).withBold(),
            },
            .panel_split = .{
                .direction = .vertical,
                .ratio = 0.66,
                .min_first = 6,
                .min_second = 5,
                .style = Style.default.withDim(),
                .focused_style = Style.default.withFg(.bright_cyan).withBold(),
            },
            .find_query = .init(allocator),
            .find_replace = .init(allocator),
            .dialog_input = .init(allocator),
        };
        m.find_bar = .{ .query = &m.find_query };
        try m.expanded_dirs.append(allocator, try allocator.dupe(u8, "src"));
        try m.expanded_dirs.append(allocator, try allocator.dupe(u8, "examples"));
        try m.refreshWorkspace();
        m.appendLog(.info, "workspace", "Loaded {s} ({d} entries)", .{ m.root_name, m.explorer_entries.items.len });

        if (open_file_rel) |rel| {
            try m.openFile(rel, false);
        } else {
            m.openInitialFile();
        }
        m.refreshSettingsItems();
        m.ensureAnalysisFresh();
        m.wire();
        return m;
    }

    /// Draws the activity bar with images instead of characters.
    fn useImages(self: *Model) !void {
        const set = try self.allocator.create(IconSet);
        for (activity_icons, set) |icon, *states| {
            for (std.enums.values(IconState), states) |state, *pixels| icons.draw(icon, state.color(), pixels);
        }
        self.icon_set = set;
        self.activity_bar.image_size = .{ .width = 4, .height = 2 };
    }

    pub fn deinit(self: *Model) void {
        if (self.icon_set) |set| self.allocator.destroy(set);
        self.find_query.deinit();
        self.find_replace.deinit();
        self.dialog_input.deinit();

        for (self.buffers.items) |*b| b.deinit();
        self.buffers.deinit(self.allocator);
        self.tab_items.deinit(self.allocator);
        self.buffer_items.deinit(self.allocator);
        for (self.buffer_lang_strings.items) |s| self.allocator.free(s);
        self.buffer_lang_strings.deinit(self.allocator);
        self.minimap_marks.deinit(self.allocator);

        self.clearExplorer();
        self.explorer_entries.deinit(self.allocator);
        self.explorer_strings.deinit(self.allocator);
        for (self.expanded_dirs.items) |s| self.allocator.free(s);
        self.expanded_dirs.deinit(self.allocator);

        self.clearSearchResults();
        self.search_files.deinit(self.allocator);
        self.search_hits.deinit(self.allocator);
        self.search_folded.deinit(self.allocator);
        self.search_strings.deinit(self.allocator);

        self.clearAnalysis();
        self.diag_files.deinit(self.allocator);
        self.diag_slices.deinit(self.allocator);
        self.diag_folded.deinit(self.allocator);
        self.diag_strings.deinit(self.allocator);
        self.todo_items.deinit(self.allocator);
        self.todo_strings.deinit(self.allocator);

        self.clearOutput();
        self.output_lines.deinit(self.allocator);
        self.output_strings.deinit(self.allocator);

        self.clearQuickOpen();
        self.quick_open_items.deinit(self.allocator);
        self.quick_open_strings.deinit(self.allocator);

        self.allocator.free(self.root_path);
        self.allocator.free(self.root_name);
    }

    fn wire(self: *Model) void {
        self.find_bar.query = &self.find_query;
        self.find_bar.replacement = if (self.find_replace_mode) &self.find_replace else null;
        self.find_bar.focused = (self.focus == .find_bar);

        self.explorer.entries = self.explorer_entries.items;
        self.explorer.focused = (self.focus == .sidebar and self.sidebar_view == .explorer);
        self.explorer.active_index = self.findExplorerIndexForActive();

        self.search_results.files = self.search_files.items;
        self.search_results.folded = self.search_folded.items;
        self.search_results.focused = (self.focus == .sidebar and self.sidebar_view == .search and !self.ws_search_focused_input);
        self.workspace_search.focused = (self.focus == .sidebar and self.sidebar_view == .search and self.ws_search_focused_input);
        self.workspace_search.match_count = self.search_results.count();
        self.workspace_search.file_count = self.search_files.items.len;

        self.activity_items[0].badge = 0;
        self.activity_items[1].badge = @intCast(@min(self.search_results.count(), 999));
        self.activity_items[2].badge = @intCast(@min(self.buffers.items.len, 999));
        self.activity_items[3].badge = if (self.activeBuffer()) |b| @intCast(@min(b.symbols.items.len, 999)) else 0;
        self.activity_bar.items = &self.activity_items;
        self.activity_bar.active = @intFromEnum(self.sidebar_view);
        self.activity_bar.focused = (self.focus == .activity_bar);
        const bar_defaults: zui.code.ActivityBar = .{};
        self.activity_bar.active_style = if (self.activity_bar.focused) focused_style else bar_defaults.active_style;
        self.activity_bar.indicator_style = if (self.activity_bar.focused) focused_style else bar_defaults.indicator_style;
        self.activity_bar.border_style = if (self.activity_bar.focused)
            Style.default.withFg(.bright_cyan).withBold()
        else
            bar_defaults.border_style;

        self.buffers_view.buffers = self.buffer_items.items;
        self.buffers_view.focused = (self.focus == .sidebar and self.sidebar_view == .buffers);

        self.outline.symbols = if (self.activeBuffer()) |b| b.symbols.items else &.{};
        self.outline.line = if (self.activeBuffer()) |b| b.area.cursorRowCol().row + 1 else null;
        self.outline.focused = (self.focus == .sidebar and self.sidebar_view == .outline);

        self.tabs_bar.tabs = self.tab_items.items;
        self.tabs_bar.active = if (self.buffers.items.len > 0) @min(self.active_buffer, self.buffers.items.len - 1) else 0;
        self.tabs_bar.focused = (self.focus == .tabs);
        const tab_defaults: zui.code.EditorTabs = .{};
        self.tabs_bar.active_style = if (self.tabs_bar.focused) focused_style else tab_defaults.active_style;
        self.tabs_bar.pinned_style = if (self.focus == .editor or self.focus == .tabs)
            Style.default.withFg(.bright_cyan).withBold()
        else
            Style.default.withDim();

        self.refreshWelcomeData();
        self.welcome_page.focused = (self.focus == .editor and self.editor_surface == .buffer and self.buffers.items.len == 0);

        self.refreshSettingsItems();
        self.settings_editor.items = &self.settings_items;
        self.settings_editor.focused = (self.focus == .editor and self.editor_surface == .settings);

        self.keybindings_editor.items = &keybinding_items;
        self.keybindings_editor.focused = (self.focus == .editor and self.editor_surface == .keybindings);

        if (self.panel_open) self.ensureAnalysisFresh();
        self.diagnostics_list.files = self.diag_files.items;
        self.diagnostics_list.folded = self.diag_folded.items;
        self.diagnostics_list.focused = (self.focus == .panel and self.output_panel.active_tab == @intFromEnum(PanelTab.problems));

        self.todo_scanner.items = self.todo_items.items;
        self.todo_scanner.focused = (self.focus == .panel and self.output_panel.active_tab == @intFromEnum(PanelTab.todos));

        const total_probs = self.diagnostics_list.count(.@"error") + self.diagnostics_list.count(.warning) + self.diagnostics_list.count(.info) + self.diagnostics_list.count(.hint);
        self.panel_tabs[0].badge = @intCast(@min(total_probs, 999));
        self.panel_tabs[1].badge = @intCast(@min(self.todo_items.items.len, 999));
        self.panel_tabs[2].badge = 0;
        self.output_panel.tabs = &self.panel_tabs;
        self.output_panel.focused = (self.focus == .panel);

        self.quick_open.items = self.quick_open_items.items;
    }

    fn setWorkspaceQuery(self: *Model, q: []const u8) void {
        const n = @min(q.len, self.workspace_search.query.bytes.len);
        @memcpy(self.workspace_search.query.bytes[0..n], q[0..n]);
        self.workspace_search.query.len = n;
    }

    fn setWorkspaceReplace(self: *Model, rep: []const u8) void {
        const n = @min(rep.len, self.workspace_search.replace.bytes.len);
        @memcpy(self.workspace_search.replace.bytes[0..n], rep[0..n]);
        self.workspace_search.replace.len = n;
    }

    fn workspaceSearchHeight(self: *const Model) u16 {
        var h: u16 = if (self.workspace_search.show_header) 2 else 1;
        if (self.workspace_search.show_replace) h += 1;
        if (self.workspace_search.show_files) h += 2;
        return h;
    }

    fn refreshWelcomeData(self: *Model) void {
        var n: usize = 0;
        for (self.explorer_entries.items) |e| {
            if (e.kind != .file) continue;
            self.welcome_recent[n] = .{ .name = e.name, .path = e.path };
            n += 1;
            if (n >= self.welcome_recent.len) break;
        }
        self.welcome_recent_len = n;
        self.welcome_page.recent = self.welcome_recent[0..n];
        if (self.buffers.items.len > 0) self.welcome_walkthroughs[0].done = 1;
        if (self.search_files.items.len > 0) self.welcome_walkthroughs[1].done = 1;
        if (self.panel_open or self.editor_surface == .settings) self.welcome_walkthroughs[2].done = 1;
        self.welcome_page.walkthroughs = &self.welcome_walkthroughs;
    }

    fn refreshSettingsItems(self: *Model) void {
        const tab_str: []const u8 = switch (self.tab_width) {
            2 => "2",
            8 => "8",
            else => "4",
        };
        self.settings_items = .{
            .{
                .id = "editor.minimap.enabled",
                .category = "Editor",
                .title = "Minimap",
                .description = "Render code overview strip beside the editor.",
                .kind = .boolean,
                .value = if (self.show_minimap) "true" else "false",
                .default_value = "true",
                .modified = !self.show_minimap,
            },
            .{
                .id = "editor.stickyScroll.enabled",
                .category = "Editor",
                .title = "Sticky Scroll",
                .description = "Pin enclosing struct and function headers at the top of the editor.",
                .kind = .boolean,
                .value = if (self.show_sticky_scroll) "true" else "false",
                .default_value = "true",
                .modified = !self.show_sticky_scroll,
            },
            .{
                .id = "breadcrumbs.enabled",
                .category = "Workbench",
                .title = "Breadcrumbs",
                .description = "Show file path and active symbol trail under the tab bar.",
                .kind = .boolean,
                .value = if (self.show_breadcrumbs) "true" else "false",
                .default_value = "true",
                .modified = !self.show_breadcrumbs,
            },
            .{
                .id = "editor.wordWrap",
                .category = "Editor",
                .title = "Word Wrap",
                .description = "Wrap long lines within the editor viewport.",
                .kind = .boolean,
                .value = if (self.word_wrap) "true" else "false",
                .default_value = "false",
                .modified = self.word_wrap,
            },
            .{
                .id = "editor.lineNumbers",
                .category = "Editor",
                .title = "Line Numbers",
                .description = "Display line numbers in the editor gutter.",
                .kind = .boolean,
                .value = if (self.line_numbers) "true" else "false",
                .default_value = "true",
                .modified = !self.line_numbers,
            },
            .{
                .id = "editor.autoIndent",
                .category = "Editor",
                .title = "Auto Indent",
                .description = "Preserve indentation when inserting new lines.",
                .kind = .boolean,
                .value = if (self.auto_indent) "true" else "false",
                .default_value = "true",
                .modified = !self.auto_indent,
            },
            .{
                .id = "editor.autoClosingBrackets",
                .category = "Editor",
                .title = "Auto Closing Brackets",
                .description = "Automatically insert matching closing brackets and quotes.",
                .kind = .boolean,
                .value = if (self.auto_close_brackets) "true" else "false",
                .default_value = "true",
                .modified = !self.auto_close_brackets,
            },
            .{
                .id = "editor.tabSize",
                .category = "Editor",
                .title = "Tab Size",
                .description = "Spaces per indentation stop (2, 4, or 8).",
                .kind = .choice,
                .value = tab_str,
                .default_value = "4",
                .modified = self.tab_width != 4,
            },
            .{
                .id = "files.showHidden",
                .category = "Files",
                .title = "Show Hidden Files",
                .description = "Include dotfiles in the file explorer and workspace search.",
                .kind = .boolean,
                .value = if (self.show_hidden) "true" else "false",
                .default_value = "false",
                .modified = self.show_hidden,
            },
        };
    }

    fn applySettingsToBuffers(self: *Model) void {
        for (self.buffers.items) |*b| {
            b.area.wrap = self.word_wrap;
            b.area.line_numbers = self.line_numbers;
            b.area.auto_indent = self.auto_indent;
            b.area.tab_width = self.tab_width;
        }
        self.need_fit = true;
    }

    fn handleSettingsRequest(self: *Model, req: zui.code.SettingsRequest) void {
        if (req.action == .switch_scope) return;
        const reset = (req.action == .reset);
        switch (req.index) {
            0 => self.show_minimap = if (reset) true else !self.show_minimap,
            1 => {
                self.show_sticky_scroll = if (reset) true else !self.show_sticky_scroll;
                self.need_fit = true;
            },
            2 => {
                self.show_breadcrumbs = if (reset) true else !self.show_breadcrumbs;
                self.need_fit = true;
            },
            3 => {
                self.word_wrap = if (reset) false else !self.word_wrap;
                self.applySettingsToBuffers();
            },
            4 => {
                self.line_numbers = if (reset) true else !self.line_numbers;
                self.applySettingsToBuffers();
            },
            5 => {
                self.auto_indent = if (reset) true else !self.auto_indent;
                self.applySettingsToBuffers();
            },
            6 => self.auto_close_brackets = if (reset) true else !self.auto_close_brackets,
            7 => {
                if (reset) {
                    self.tab_width = 4;
                } else if (req.action == .cycle_prev) {
                    self.tab_width = switch (self.tab_width) {
                        8 => 4,
                        4 => 2,
                        else => 8,
                    };
                } else {
                    self.tab_width = switch (self.tab_width) {
                        2 => 4,
                        4 => 8,
                        else => 2,
                    };
                }
                self.applySettingsToBuffers();
            },
            8 => {
                self.show_hidden = if (reset) false else !self.show_hidden;
                self.refreshWorkspace() catch {};
            },
            else => return,
        }
        self.refreshSettingsItems();
        self.appendLog(.info, "settings", "Updated {s} = {s}", .{
            self.settings_items[req.index].id,
            self.settings_items[req.index].value,
        });
    }

    fn clearOutput(self: *Model) void {
        for (self.output_strings.items) |s| self.allocator.free(s);
        self.output_strings.clearRetainingCapacity();
        self.output_lines.clearRetainingCapacity();
    }

    fn appendLog(self: *Model, severity: zui.code.OutputSeverity, source: []const u8, comptime fmt: []const u8, args: anytype) void {
        self.log_seq +|= 1;
        const ts = std.fmt.allocPrint(self.allocator, "#{d:0>3}", .{self.log_seq}) catch return;
        self.output_strings.append(self.allocator, ts) catch {
            self.allocator.free(ts);
            return;
        };
        const msg = std.fmt.allocPrint(self.allocator, fmt, args) catch return;
        self.output_strings.append(self.allocator, msg) catch {
            self.allocator.free(msg);
            return;
        };
        self.output_lines.append(self.allocator, .{
            .timestamp = ts,
            .source = source,
            .message = msg,
            .severity = severity,
        }) catch return;
        if (self.output_panel.follow_tail) {
            self.output_panel.selected = self.output_lines.items.len -| 1;
        }
    }

    fn clearAnalysis(self: *Model) void {
        for (self.diag_slices.items) |sl| self.allocator.free(sl);
        self.diag_slices.clearRetainingCapacity();
        for (self.diag_strings.items) |s| self.allocator.free(s);
        self.diag_strings.clearRetainingCapacity();
        self.diag_files.clearRetainingCapacity();
        self.diag_folded.clearRetainingCapacity();
        self.diagnostics_list.files = &.{};
        self.diagnostics_list.folded = &.{};

        for (self.todo_strings.items) |s| self.allocator.free(s);
        self.todo_strings.clearRetainingCapacity();
        self.todo_items.clearRetainingCapacity();
        self.todo_scanner.items = &.{};
    }

    fn ensureAnalysisFresh(self: *Model) void {
        if (!self.analysis_dirty) return;
        self.scanWorkspaceAnalysis() catch {};
    }

    fn scanWorkspaceAnalysis(self: *Model) !void {
        self.clearAnalysis();
        self.analysis_dirty = false;

        var scanned: usize = 0;
        for (self.explorer_entries.items) |entry| {
            if (entry.kind != .file) continue;
            if (scanned >= max_search_files) break;

            var disk_text: ?[]u8 = null;
            defer if (disk_text) |d| self.allocator.free(d);
            const content: []const u8 = blk: {
                for (self.buffers.items) |*b| {
                    if (std.mem.eql(u8, b.path, entry.path)) break :blk b.area.text();
                }
                const abs = try self.resolveAbsPath(entry.path);
                defer self.allocator.free(abs);
                disk_text = self.readFileText(abs) catch continue;
                break :blk disk_text.?;
            };
            scanned += 1;

            const is_zig = std.mem.endsWith(u8, entry.path, ".zig");
            var file_diags: std.ArrayList(zui.code.Diagnostic) = .empty;
            defer file_diags.deinit(self.allocator);

            var line_no: usize = 1;
            var lines = std.mem.splitScalar(u8, content, '\n');
            while (lines.next()) |line| : (line_no += 1) {
                if (std.mem.startsWith(u8, line, "<<<<<<<") or
                    std.mem.startsWith(u8, line, "=======") or
                    std.mem.startsWith(u8, line, ">>>>>>>"))
                {
                    const msg = try self.allocator.dupe(u8, "Unresolved git merge conflict marker");
                    try self.diag_strings.append(self.allocator, msg);
                    try file_diags.append(self.allocator, .{
                        .severity = .@"error",
                        .message = msg,
                        .line = line_no,
                        .column = 1,
                        .code = "merge-conflict",
                    });
                } else if (is_zig and std.mem.indexOfScalar(u8, line, '\t') != null) {
                    const col = (std.mem.indexOfScalar(u8, line, '\t') orelse 0) + 1;
                    const msg = try self.allocator.dupe(u8, "Tab character in Zig source (zig fmt expects spaces)");
                    try self.diag_strings.append(self.allocator, msg);
                    try file_diags.append(self.allocator, .{
                        .severity = .warning,
                        .message = msg,
                        .line = line_no,
                        .column = col,
                        .code = "zig-fmt",
                    });
                }

                if (extractTodoTag(line)) |parsed| {
                    if (self.todo_items.items.len < 256) {
                        const file_copy = try self.allocator.dupe(u8, entry.path);
                        try self.todo_strings.append(self.allocator, file_copy);
                        const txt_copy = try self.allocator.dupe(u8, parsed.text);
                        try self.todo_strings.append(self.allocator, txt_copy);
                        const author_copy: []const u8 = if (parsed.author.len > 0) blk: {
                            const a = try self.allocator.dupe(u8, parsed.author);
                            try self.todo_strings.append(self.allocator, a);
                            break :blk a;
                        } else "";
                        try self.todo_items.append(self.allocator, .{
                            .kind = parsed.kind,
                            .text = txt_copy,
                            .file = file_copy,
                            .line = @intCast(line_no),
                            .author = author_copy,
                        });
                    }
                    if (parsed.kind == .fixme and file_diags.items.len < 32) {
                        const msg = try std.fmt.allocPrint(self.allocator, "FIXME: {s}", .{parsed.text});
                        try self.diag_strings.append(self.allocator, msg);
                        try file_diags.append(self.allocator, .{
                            .severity = .warning,
                            .message = msg,
                            .line = line_no,
                            .column = 1,
                            .code = "fixme",
                        });
                    }
                }
            }

            if (file_diags.items.len > 0) {
                const slice = try file_diags.toOwnedSlice(self.allocator);
                try self.diag_slices.append(self.allocator, slice);
                const pcopy = try self.allocator.dupe(u8, entry.path);
                try self.diag_strings.append(self.allocator, pcopy);
                try self.diag_files.append(self.allocator, .{
                    .path = pcopy,
                    .items = slice,
                });
                try self.diag_folded.append(self.allocator, false);
            }
        }

        self.diagnostics_list.files = self.diag_files.items;
        self.diagnostics_list.folded = self.diag_folded.items;
        self.diagnostics_list.selected = 0;
        self.diagnostics_list.offset = 0;
        self.todo_scanner.items = self.todo_items.items;
        self.todo_scanner.selected = 0;
        self.todo_scanner.offset = 0;
    }

    fn clearExplorer(self: *Model) void {
        for (self.explorer_strings.items) |s| self.allocator.free(s);
        self.explorer_strings.clearRetainingCapacity();
        self.explorer_entries.clearRetainingCapacity();
        self.explorer.entries = &.{};
    }

    fn clearSearchResults(self: *Model) void {
        for (self.search_hits.items) |slice| self.allocator.free(slice);
        self.search_hits.clearRetainingCapacity();
        for (self.search_strings.items) |s| self.allocator.free(s);
        self.search_strings.clearRetainingCapacity();
        self.search_files.clearRetainingCapacity();
        self.search_folded.clearRetainingCapacity();
        self.search_results.files = &.{};
        self.search_results.folded = &.{};
        self.search_results.selected = 0;
        self.search_results.offset = 0;
    }

    fn clearQuickOpen(self: *Model) void {
        for (self.quick_open_strings.items) |s| self.allocator.free(s);
        self.quick_open_strings.clearRetainingCapacity();
        self.quick_open_items.clearRetainingCapacity();
        self.quick_open.items = &.{};
    }

    fn setStatus(self: *Model, comptime fmt: []const u8, args: anytype) void {
        const s = std.fmt.bufPrint(&self.status_note, fmt, args) catch self.status_note[0..];
        self.status_note_len = s.len;
    }

    fn activeBuffer(self: *Model) ?*BufferDoc {
        if (self.buffers.items.len == 0) return null;
        if (self.active_buffer >= self.buffers.items.len) self.active_buffer = self.buffers.items.len - 1;
        return &self.buffers.items[self.active_buffer];
    }

    fn activeBufferConst(self: *const Model) ?*const BufferDoc {
        if (self.buffers.items.len == 0) return null;
        return &self.buffers.items[@min(self.active_buffer, self.buffers.items.len - 1)];
    }

    fn activeCodeEditor(self: *Model) ?zui.code.CodeEditor {
        const buf = self.activeBuffer() orelse return null;
        return .{
            .area = &buf.area,
            .comment = buf.lang.comment,
            .auto_close = self.auto_close_brackets,
            .focused = (self.focus == .editor and self.editor_surface == .buffer and !self.quick_open.is_open and !self.palette.is_open and !self.context_menu.is_open and self.dialog_task == null),
        };
    }

    fn isDirExpanded(self: *const Model, rel: []const u8) bool {
        for (self.expanded_dirs.items) |d| {
            if (std.mem.eql(u8, d, rel)) return true;
        }
        return false;
    }

    fn toggleExpandedDir(self: *Model, rel: []const u8) !void {
        for (self.expanded_dirs.items, 0..) |d, i| {
            if (std.mem.eql(u8, d, rel)) {
                self.allocator.free(d);
                _ = self.expanded_dirs.orderedRemove(i);
                return;
            }
        }
        try self.expanded_dirs.append(self.allocator, try self.allocator.dupe(u8, rel));
    }

    fn refreshWorkspace(self: *Model) !void {
        self.clearExplorer();
        var root_dir = try zui.folder.open(self.io, std.Io.Dir.cwd(), self.root_path);
        defer root_dir.close(self.io);
        try self.scanDir(root_dir, "", 0);
        try self.syncTabAndBufferMeta();
        self.analysis_dirty = true;
    }

    fn shouldSkipDir(name: []const u8) bool {
        return std.mem.eql(u8, name, ".git") or
            std.mem.eql(u8, name, ".zig-cache") or
            std.mem.eql(u8, name, "zig-out") or
            std.mem.eql(u8, name, "node_modules");
    }

    fn scanDir(self: *Model, dir: std.Io.Dir, rel_prefix: []const u8, depth: u16) !void {
        if (depth > 6 or self.explorer_entries.items.len >= max_workspace_entries) return;

        var raw_list: std.ArrayList(RawEntry) = .empty;
        var raw_names: std.ArrayList([]u8) = .empty;
        defer {
            for (raw_names.items) |n| self.allocator.free(n);
            raw_names.deinit(self.allocator);
            raw_list.deinit(self.allocator);
        }

        var it = dir.iterate();
        while (it.next(self.io) catch null) |entry| {
            if (!self.show_hidden and entry.name.len > 0 and entry.name[0] == '.') continue;
            var is_dir = entry.kind == .directory;
            if (entry.kind == .sym_link) {
                if (dir.statFile(self.io, entry.name, .{})) |st| is_dir = (st.kind == .directory) else |_| {}
            }
            if (is_dir and shouldSkipDir(entry.name)) continue;
            const copy = try self.allocator.dupe(u8, entry.name);
            try raw_names.append(self.allocator, copy);
            try raw_list.append(self.allocator, .{
                .name = copy,
                .is_dir = is_dir,
                .is_symlink = entry.kind == .sym_link,
            });
        }

        std.mem.sort(RawEntry, raw_list.items, {}, rawEntryLess);

        for (raw_list.items) |raw| {
            if (self.explorer_entries.items.len >= max_workspace_entries) break;
            const rel = if (rel_prefix.len == 0)
                try self.allocator.dupe(u8, raw.name)
            else
                try std.fmt.allocPrint(self.allocator, "{s}/{s}", .{ rel_prefix, raw.name });
            try self.explorer_strings.append(self.allocator, rel);

            const name_copy = try self.allocator.dupe(u8, raw.name);
            try self.explorer_strings.append(self.allocator, name_copy);

            const expanded = raw.is_dir and self.isDirExpanded(rel);
            const dirty = if (!raw.is_dir) self.isPathDirty(rel) else false;
            try self.explorer_entries.append(self.allocator, .{
                .name = name_copy,
                .path = rel,
                .depth = depth,
                .kind = if (raw.is_dir) .dir else if (raw.is_symlink) .symlink else .file,
                .expanded = expanded,
                .dirty = dirty,
            });

            if (raw.is_dir) {
                if (dir.openDir(self.io, raw.name, .{ .iterate = true })) |sub_const| {
                    var sub = sub_const;
                    defer sub.close(self.io);
                    try self.scanDir(sub, rel, depth + 1);
                } else |_| {}
            }
        }
    }

    fn isPathDirty(self: *const Model, rel: []const u8) bool {
        for (self.buffers.items) |*b| {
            if (std.mem.eql(u8, b.path, rel) and b.isDirty()) return true;
        }
        return false;
    }

    fn findExplorerIndexForActive(self: *const Model) ?usize {
        const active = self.activeBufferConst() orelse return null;
        for (self.explorer_entries.items, 0..) |e, i| {
            if (e.kind != .dir and std.mem.eql(u8, e.path, active.path)) return i;
        }
        return null;
    }

    fn syncTabAndBufferMeta(self: *Model) !void {
        self.tab_items.clearRetainingCapacity();
        self.buffer_items.clearRetainingCapacity();
        defer {
            self.tabs_bar.tabs = self.tab_items.items;
            self.buffers_view.buffers = self.buffer_items.items;
        }
        for (self.buffer_lang_strings.items) |s| self.allocator.free(s);
        self.buffer_lang_strings.clearRetainingCapacity();

        for (self.buffers.items) |*b| {
            const dirty = b.isDirty();
            try self.tab_items.append(self.allocator, .{
                .title = b.title,
                .language = b.lang.name,
                .dirty = dirty,
                .pinned = b.pinned,
                .preview = b.preview,
            });
            try self.buffer_items.append(self.allocator, .{
                .path = b.path,
                .language = b.lang.name,
                .lines = b.area.lineCount(),
                .dirty = dirty,
                .pinned = b.pinned,
            });
        }

        for (self.explorer_entries.items) |*e| {
            e.dirty = if (e.kind != .dir) self.isPathDirty(e.path) else false;
        }
    }

    fn openInitialFile(self: *Model) void {
        // Prefer root entry points or Zig source files if available.
        const preferred = [_][]const u8{ "src/main.zig", "src/root.zig", "build.zig", "README.md" };
        for (preferred) |want| {
            for (self.explorer_entries.items) |e| {
                if (e.kind == .file and std.mem.eql(u8, e.path, want)) {
                    self.openFile(e.path, false) catch break;
                    return;
                }
            }
        }
        for (self.explorer_entries.items) |e| {
            if (e.kind == .file and (std.mem.endsWith(u8, e.path, ".zig") or std.mem.eql(u8, e.path, "README.md"))) {
                self.openFile(e.path, false) catch continue;
                return;
            }
        }
        for (self.explorer_entries.items) |e| {
            if (e.kind == .file) {
                self.openFile(e.path, false) catch continue;
                return;
            }
        }
    }

    fn resolveAbsPath(self: *const Model, rel_or_abs: []const u8) ![]u8 {
        if (std.fs.path.isAbsolute(rel_or_abs)) {
            return self.allocator.dupe(u8, rel_or_abs);
        }
        return std.fmt.allocPrint(self.allocator, "{s}/{s}", .{ self.root_path, rel_or_abs });
    }

    fn readFileText(self: *Model, abs_path: []const u8) ![]u8 {
        const cwd = std.Io.Dir.cwd();
        const file = try cwd.openFile(self.io, abs_path, .{});
        defer file.close(self.io);
        const len_u64 = try file.length(self.io);
        if (len_u64 > max_file_bytes) return error.FileTooLarge;
        const len: usize = @intCast(len_u64);
        const data = try self.allocator.alloc(u8, len);
        errdefer self.allocator.free(data);
        const read_n = try file.readPositionalAll(self.io, data, 0);
        const slice = data[0..read_n];
        if (std.mem.indexOfScalar(u8, slice, 0) != null) return error.BinaryFile;
        if (!std.unicode.utf8ValidateSlice(slice)) return error.InvalidUtf8;
        return self.allocator.realloc(data, read_n);
    }

    fn openFile(self: *Model, rel_path: []const u8, preview: bool) !void {
        for (self.buffers.items, 0..) |*b, i| {
            if (std.mem.eql(u8, b.path, rel_path)) {
                self.active_buffer = i;
                if (!preview) b.preview = false;
                self.editor_surface = .buffer;
                self.focus = .editor;
                self.need_fit = true;
                try self.syncTabAndBufferMeta();
                return;
            }
        }

        const abs_path = try self.resolveAbsPath(rel_path);
        defer self.allocator.free(abs_path);

        const content = self.readFileText(abs_path) catch |err| {
            self.toast.push(.warning, switch (err) {
                error.BinaryFile => "Cannot open binary file",
                error.FileTooLarge => "File is larger than 2 MiB",
                error.InvalidUtf8 => "File is not valid UTF-8",
                else => @errorName(err),
            });
            self.appendLog(.warning, "files", "Failed to open {s}: {s}", .{ rel_path, @errorName(err) });
            return err;
        };
        defer self.allocator.free(content);

        var doc = try BufferDoc.init(self.allocator, rel_path, abs_path, content);
        doc.preview = preview;
        doc.area.wrap = self.word_wrap;
        doc.area.line_numbers = self.line_numbers;
        doc.area.auto_indent = self.auto_indent;
        doc.area.tab_width = self.tab_width;
        const lang_name = doc.lang.name;
        try self.buffers.append(self.allocator, doc);
        self.active_buffer = self.buffers.items.len - 1;
        self.editor_surface = .buffer;
        self.focus = .editor;
        self.need_fit = true;
        try self.syncTabAndBufferMeta();
        self.appendLog(.info, "editor", "Opened {s} ({s})", .{ rel_path, lang_name });
        self.setStatus("Opened {s}", .{rel_path});
    }

    fn saveBufferAt(self: *Model, idx: usize) !void {
        if (idx >= self.buffers.items.len) return;
        const b = &self.buffers.items[idx];
        const cwd = std.Io.Dir.cwd();
        try cwd.writeFile(self.io, .{ .sub_path = b.abs_path, .data = b.area.text() });
        b.markSaved();
        try b.refreshSymbols();
        try self.syncTabAndBufferMeta();
        self.analysis_dirty = true;
        self.ensureAnalysisFresh();
        self.appendLog(.info, "files", "Saved {s}", .{b.path});
        self.toast.push(.success, "Saved file");
        self.setStatus("Saved {s}", .{b.path});
    }

    fn saveAllDirty(self: *Model) !void {
        var count: usize = 0;
        for (self.buffers.items, 0..) |*b, i| {
            if (b.isDirty()) {
                try self.saveBufferAt(i);
                count += 1;
            }
        }
        if (count == 0) self.toast.push(.info, "All files already saved");
    }

    fn dirtyBufferCount(self: *const Model) usize {
        var n: usize = 0;
        for (self.buffers.items) |*b| {
            if (b.isDirty()) n += 1;
        }
        return n;
    }

    fn requestCloseTab(self: *Model, idx: usize) void {
        if (idx >= self.buffers.items.len) return;
        if (self.buffers.items[idx].isDirty()) {
            self.dialog_task = .unsaved_close;
            self.dialog_pending_tab = idx;
            const title = self.buffers.items[idx].title;
            self.dialog = .{
                .title = " Unsaved Changes ",
                .message = std.fmt.bufPrint(&self.dialog_message_buf, "Save changes to {s} before closing?", .{title[0..@min(title.len, 180)]}) catch "Save changes?",
                .buttons = &.{ "Save", "Discard", "Cancel" },
                .selected = 0,
                .borders = .rounded,
            };
            return;
        }
        self.forceCloseTab(idx);
    }

    fn forceCloseTab(self: *Model, idx: usize) void {
        if (idx >= self.buffers.items.len) return;
        var removed = self.buffers.orderedRemove(idx);
        removed.deinit();
        if (self.buffers.items.len == 0) {
            self.active_buffer = 0;
            if (self.focus == .tabs) self.focus = .editor;
        } else if (self.active_buffer >= self.buffers.items.len) {
            self.active_buffer = self.buffers.items.len - 1;
        } else if (idx < self.active_buffer) {
            self.active_buffer -= 1;
        }
        self.need_fit = true;
        self.syncTabAndBufferMeta() catch {};
    }

    fn requestQuit(self: *Model) zui.Cmd {
        const dirty = self.dirtyBufferCount();
        if (dirty == 0) return .quit;
        self.dialog_task = .unsaved_quit;
        self.dialog = .{
            .title = " Unsaved Files ",
            .message = std.fmt.bufPrint(&self.dialog_message_buf, "{d} file(s) have unsaved changes. Save before quitting?", .{dirty}) catch "Save before quitting?",
            .buttons = &.{ "Save All", "Discard", "Cancel" },
            .selected = 0,
            .borders = .rounded,
        };
        return .none;
    }

    fn gotoLine(self: *Model, line_1based: usize) void {
        const b = self.activeBuffer() orelse return;
        const target = if (line_1based == 0) 1 else line_1based;
        const items = b.area.text();
        var cur_line: usize = 1;
        var offset: usize = 0;
        while (cur_line < target and offset < items.len) {
            if (std.mem.indexOfScalarPos(u8, items, offset, '\n')) |nl| {
                offset = nl + 1;
                cur_line += 1;
            } else {
                offset = items.len;
                break;
            }
        }
        b.area.anchor = null;
        b.area.cursor = offset;
        self.editor_surface = .buffer;
        self.focus = .editor;
        self.need_fit = true;
        self.setStatus("Line {d}", .{cur_line});
    }

    fn jumpToFileLine(self: *Model, rel_path: []const u8, line_1based: usize) void {
        self.openFile(rel_path, false) catch return;
        self.gotoLine(line_1based);
    }

    fn closeOtherTabs(self: *Model) void {
        if (self.buffers.items.len <= 1) return;
        const keep_path = self.allocator.dupe(u8, self.buffers.items[self.active_buffer].path) catch return;
        defer self.allocator.free(keep_path);
        var i: usize = self.buffers.items.len;
        while (i > 0) {
            i -= 1;
            const b = &self.buffers.items[i];
            if (std.mem.eql(u8, b.path, keep_path) or b.pinned or b.isDirty()) continue;
            self.forceCloseTab(i);
        }
    }

    fn closeSavedTabs(self: *Model) void {
        var i: usize = self.buffers.items.len;
        while (i > 0) {
            i -= 1;
            const b = &self.buffers.items[i];
            if (b.pinned or b.isDirty()) continue;
            self.forceCloseTab(i);
        }
    }

    fn togglePinActiveTab(self: *Model) void {
        if (self.active_buffer >= self.buffers.items.len) return;
        self.buffers.items[self.active_buffer].pinned = !self.buffers.items[self.active_buffer].pinned;
        self.buffers.items[self.active_buffer].preview = false;
        self.syncTabAndBufferMeta() catch {};
    }

    fn toggleLineComment(self: *Model) void {
        const b = self.activeBuffer() orelse return;
        var ed: zui.code.CodeEditor = .{
            .area = &b.area,
            .comment = b.lang.comment,
            .auto_close = self.auto_close_brackets,
            .focused = true,
        };
        if (ed.handleKey(.{ .code = .{ .char = '/' }, .mods = .{ .ctrl = true } }) catch false) {
            b.preview = false;
            b.refreshSymbols() catch {};
            self.syncTabAndBufferMeta() catch {};
            self.analysis_dirty = true;
            self.need_fit = true;
        }
    }

    fn moveLine(self: *Model, up: bool) !void {
        const b = self.activeBuffer() orelse return;
        const items = b.area.text();
        const line_start = if (std.mem.lastIndexOfScalar(u8, items[0..b.area.cursor], '\n')) |nl| nl + 1 else 0;
        const line_end = std.mem.indexOfScalarPos(u8, items, b.area.cursor, '\n') orelse items.len;
        const col_off = b.area.cursor - line_start;

        if (up) {
            if (line_start == 0) return;
            const prev_end = line_start - 1;
            const prev_start = if (std.mem.lastIndexOfScalar(u8, items[0..prev_end], '\n')) |nl| nl + 1 else 0;
            const swapped = try std.fmt.allocPrint(self.allocator, "{s}\n{s}", .{ items[line_start..line_end], items[prev_start..prev_end] });
            defer self.allocator.free(swapped);
            const new_cursor = prev_start + col_off;
            b.area.anchor = prev_start;
            b.area.cursor = line_end;
            try replaceSelection(&b.area, swapped);
            b.area.anchor = null;
            b.area.cursor = new_cursor;
        } else {
            if (line_end >= items.len) return;
            const next_start = line_end + 1;
            const next_end = std.mem.indexOfScalarPos(u8, items, next_start, '\n') orelse items.len;
            const next_len = next_end - next_start;
            const swapped = try std.fmt.allocPrint(self.allocator, "{s}\n{s}", .{ items[next_start..next_end], items[line_start..line_end] });
            defer self.allocator.free(swapped);
            const new_cursor = line_start + next_len + 1 + col_off;
            b.area.anchor = line_start;
            b.area.cursor = next_end;
            try replaceSelection(&b.area, swapped);
            b.area.anchor = null;
            b.area.cursor = new_cursor;
        }
        b.preview = false;
        b.refreshSymbols() catch {};
        self.syncTabAndBufferMeta() catch {};
        self.analysis_dirty = true;
        self.need_fit = true;
    }

    fn duplicateLine(self: *Model) !void {
        const b = self.activeBuffer() orelse return;
        const items = b.area.text();
        const line_start = if (std.mem.lastIndexOfScalar(u8, items[0..b.area.cursor], '\n')) |nl| nl + 1 else 0;
        const line_end = std.mem.indexOfScalarPos(u8, items, b.area.cursor, '\n') orelse items.len;
        const col_off = b.area.cursor - line_start;
        const ins = try std.fmt.allocPrint(self.allocator, "\n{s}", .{items[line_start..line_end]});
        defer self.allocator.free(ins);
        b.area.anchor = null;
        b.area.cursor = line_end;
        try b.area.paste(ins);
        b.area.anchor = null;
        b.area.cursor = line_end + 1 + col_off;
        b.preview = false;
        b.refreshSymbols() catch {};
        self.syncTabAndBufferMeta() catch {};
        self.analysis_dirty = true;
        self.need_fit = true;
    }

    fn toggleZenMode(self: *Model) void {
        if (!self.zen_mode) {
            self.zen_saved_sidebar = self.activity_bar.sidebar_open;
            self.zen_saved_minimap = self.show_minimap;
            self.zen_saved_panel = self.panel_open;
            self.zen_saved_breadcrumbs = self.show_breadcrumbs;
            self.zen_mode = true;
            self.activity_bar.sidebar_open = false;
            self.show_minimap = false;
            self.panel_open = false;
            self.show_breadcrumbs = false;
            self.focus = .editor;
            self.toast.push(.info, "Zen Mode enabled (Alt+Shift+Z to exit)");
        } else {
            self.zen_mode = false;
            self.activity_bar.sidebar_open = self.zen_saved_sidebar;
            self.show_minimap = self.zen_saved_minimap;
            self.panel_open = self.zen_saved_panel;
            self.show_breadcrumbs = self.zen_saved_breadcrumbs;
            self.toast.push(.info, "Zen Mode exited");
        }
        self.need_fit = true;
    }

    fn openPanelTab(self: *Model, tab: PanelTab) void {
        self.panel_open = true;
        self.output_panel.active_tab = @intFromEnum(tab);
        self.focus = .panel;
        self.ensureAnalysisFresh();
        self.need_fit = true;
    }

    fn runInFileSearch(self: *Model, advance_from: ?usize, backwards: bool) void {
        const b = self.activeBuffer() orelse {
            self.find_bar.matches = 0;
            self.find_bar.match = null;
            return;
        };
        const q = self.find_query.text();
        const text = b.area.text();
        self.minimap_marks.clearRetainingCapacity();

        if (q.len == 0) {
            self.find_bar.matches = 0;
            self.find_bar.match = null;
            return;
        }

        var total: usize = 0;
        var pos: usize = 0;
        var first_hit: ?[2]usize = null;
        var chosen: ?[2]usize = null;
        var chosen_idx: usize = 0;
        var prev_hit: ?[2]usize = null;
        var prev_idx: usize = 0;
        const anchor_pos = advance_from orelse b.area.cursor;
        var line: usize = 0;
        var counted: usize = 0;

        while (zui.code.findNext(text, q, pos, self.find_bar.options)) |hit| {
            if (first_hit == null) first_hit = hit;
            if (!backwards and chosen == null and hit[0] >= anchor_pos) {
                chosen = hit;
                chosen_idx = total;
            }
            if (backwards and hit[0] < anchor_pos) {
                prev_hit = hit;
                prev_idx = total;
            }
            line += std.mem.count(u8, text[counted..hit[0]], "\n");
            counted = hit[0];
            self.minimap_marks.append(self.allocator, .{
                .line = line,
                .style = Style.default.withFg(.yellow),
            }) catch {};
            total += 1;
            pos = hit[0] + 1;
        }

        self.find_bar.matches = total;
        if (total == 0) {
            self.find_bar.match = null;
            return;
        }

        if (backwards) {
            if (prev_hit) |hit| {
                chosen = hit;
                chosen_idx = prev_idx;
            } else {
                // Wrap to last match.
                var last_hit = first_hit.?;
                var p: usize = last_hit[0] + 1;
                while (zui.code.findNext(text, q, p, self.find_bar.options)) |h| {
                    last_hit = h;
                    p = h[0] + 1;
                }
                chosen = last_hit;
                chosen_idx = total - 1;
            }
        } else if (chosen == null) {
            chosen = first_hit;
            chosen_idx = 0;
        }

        if (chosen) |hit| {
            self.find_bar.match = chosen_idx;
            b.area.anchor = hit[0];
            b.area.cursor = hit[1];
            self.need_fit = true;
        }
    }

    fn handleFindAction(self: *Model, action: zui.code.FindReplaceBar.Action) void {
        const b = self.activeBuffer() orelse return;
        switch (action) {
            .close => {
                self.find_open = false;
                self.focus = .editor;
                self.minimap_marks.clearRetainingCapacity();
            },
            .search => self.runInFileSearch(0, false),
            .next => self.runInFileSearch(b.area.cursor, false),
            .previous => {
                const from = if (b.area.anchor) |a| @min(a, b.area.cursor) else b.area.cursor;
                self.runInFileSearch(from, true);
            },
            .replace => {
                const q = self.find_query.text();
                if (q.len == 0) return;
                const rep = self.find_replace.text();
                const sel = b.area.selected();
                if (sel.len > 0 and zui.code.findNext(sel, q, 0, self.find_bar.options) != null) {
                    replaceSelection(&b.area, rep) catch return;
                    b.preview = false;
                    self.analysis_dirty = true;
                    self.syncTabAndBufferMeta() catch {};
                }
                self.runInFileSearch(b.area.cursor, false);
            },
            .replace_all => {
                const q = self.find_query.text();
                if (q.len == 0) return;
                const rep = self.find_replace.text();
                var replaced: usize = 0;
                var pos: usize = 0;
                while (zui.code.findNext(b.area.text(), q, pos, self.find_bar.options)) |hit| {
                    b.area.anchor = hit[0];
                    b.area.cursor = hit[1];
                    replaceSelection(&b.area, rep) catch break;
                    pos = hit[0] + rep.len;
                    replaced += 1;
                }
                if (replaced > 0) {
                    b.preview = false;
                    self.analysis_dirty = true;
                    b.refreshSymbols() catch {};
                    self.syncTabAndBufferMeta() catch {};
                    self.toast.push(.info, "Replaced all matches");
                }
                self.runInFileSearch(0, false);
            },
        }
    }

    fn workspaceFindOptions(self: *const Model) zui.code.FindOptions {
        return .{
            .match_case = self.workspace_search.match_case,
            .whole_word = self.workspace_search.whole_word,
            .regex = self.workspace_search.use_regex,
        };
    }

    fn fileMatchesSearchGlobs(self: *const Model, rel_path: []const u8) bool {
        const inc = std.mem.trim(u8, self.workspace_search.include.text(), " \t");
        if (inc.len > 0 and !matchesGlobList(rel_path, inc)) return false;
        const exc = std.mem.trim(u8, self.workspace_search.exclude.text(), " \t");
        if (exc.len > 0 and matchesGlobList(rel_path, exc)) return false;
        return true;
    }

    fn runWorkspaceSearch(self: *Model) !void {
        self.clearSearchResults();
        defer {
            self.search_results.files = self.search_files.items;
            self.search_results.folded = self.search_folded.items;
        }
        const q = self.workspace_search.query.text();
        if (q.len == 0) return;
        const opts = self.workspaceFindOptions();

        for (self.explorer_entries.items) |entry| {
            if (entry.kind != .file) continue;
            if (!self.fileMatchesSearchGlobs(entry.path)) continue;
            if (self.search_files.items.len >= max_search_files) break;

            // Search in-memory buffer if open, else disk file.
            var disk_text: ?[]u8 = null;
            defer if (disk_text) |d| self.allocator.free(d);
            const content: []const u8 = blk: {
                for (self.buffers.items) |*b| {
                    if (std.mem.eql(u8, b.path, entry.path)) break :blk b.area.text();
                }
                const abs = try self.resolveAbsPath(entry.path);
                defer self.allocator.free(abs);
                disk_text = self.readFileText(abs) catch continue;
                break :blk disk_text.?;
            };

            var hits: std.ArrayList(zui.code.SearchHit) = .empty;
            defer hits.deinit(self.allocator);

            // Search the whole text at once, and take the first match of a line.
            var line_no: usize = 1;
            var pos: usize = 0;
            while (zui.code.findNext(content, q, pos, opts)) |m| {
                line_no += std.mem.count(u8, content[pos..m[0]], "\n");
                const line_start = if (std.mem.lastIndexOfScalar(u8, content[0..m[0]], '\n')) |nl| nl + 1 else 0;
                const line_end = std.mem.indexOfScalarPos(u8, content, m[1], '\n') orelse content.len;
                const line_copy = try self.allocator.dupe(u8, content[line_start..line_end]);
                try self.search_strings.append(self.allocator, line_copy);
                try hits.append(self.allocator, .{
                    .line = line_no,
                    .text = line_copy,
                    .start = m[0] - line_start,
                    .end = m[1] - line_start,
                });
                if (hits.items.len >= 32 or line_end == content.len) break;
                line_no += std.mem.count(u8, content[m[0]..line_end], "\n") + 1;
                pos = line_end + 1;
            }

            if (hits.items.len > 0) {
                const hit_slice = try hits.toOwnedSlice(self.allocator);
                try self.search_hits.append(self.allocator, hit_slice);
                const path_copy = try self.allocator.dupe(u8, entry.path);
                try self.search_strings.append(self.allocator, path_copy);
                try self.search_files.append(self.allocator, .{
                    .path = path_copy,
                    .items = hit_slice,
                });
                try self.search_folded.append(self.allocator, false);
            }
        }
        self.search_results.selected = 0;
        self.search_results.offset = 0;
    }

    fn replaceAllInWorkspace(self: *Model) !void {
        const q = self.workspace_search.query.text();
        if (q.len == 0) return;
        const rep = self.workspace_search.replace.text();
        const opts = self.workspaceFindOptions();
        const cwd = std.Io.Dir.cwd();

        var total_replaced: usize = 0;
        var files_touched: usize = 0;

        for (self.explorer_entries.items) |entry| {
            if (entry.kind != .file) continue;
            if (!self.fileMatchesSearchGlobs(entry.path)) continue;

            // If buffer is open, edit in memory via TextArea selection/replace.
            var handled_open = false;
            for (self.buffers.items) |*b| {
                if (!std.mem.eql(u8, b.path, entry.path)) continue;
                handled_open = true;
                var pos: usize = 0;
                var count: usize = 0;
                while (zui.code.findNext(b.area.text(), q, pos, opts)) |hit| {
                    b.area.anchor = hit[0];
                    b.area.cursor = hit[1];
                    replaceSelection(&b.area, rep) catch break;
                    pos = hit[0] + rep.len;
                    count += 1;
                }
                if (count > 0) {
                    b.preview = false;
                    b.refreshSymbols() catch {};
                    total_replaced += count;
                    files_touched += 1;
                }
                break;
            }
            if (handled_open) continue;

            const abs = try self.resolveAbsPath(entry.path);
            defer self.allocator.free(abs);
            const content = self.readFileText(abs) catch continue;
            defer self.allocator.free(content);

            if (zui.code.findNext(content, q, 0, opts) == null) continue;

            var out: std.ArrayList(u8) = .empty;
            defer out.deinit(self.allocator);
            var pos: usize = 0;
            var count: usize = 0;
            while (zui.code.findNext(content, q, pos, opts)) |hit| {
                try out.appendSlice(self.allocator, content[pos..hit[0]]);
                try out.appendSlice(self.allocator, rep);
                pos = hit[1];
                count += 1;
            }
            try out.appendSlice(self.allocator, content[pos..]);
            try cwd.writeFile(self.io, .{ .sub_path = abs, .data = out.items });
            total_replaced += count;
            files_touched += 1;
        }

        if (total_replaced > 0) {
            try self.syncTabAndBufferMeta();
            self.analysis_dirty = true;
            self.ensureAnalysisFresh();
            self.appendLog(.info, "search", "Replaced {d} match(es) across {d} file(s)", .{ total_replaced, files_touched });
            self.setStatus("Replaced {d} in {d} file(s)", .{ total_replaced, files_touched });
            self.toast.push(.success, "Workspace replace complete");
        }
        try self.runWorkspaceSearch();
    }

    fn populateQuickOpen(self: *Model, mode: zui.code.QuickOpenMode) !void {
        self.clearQuickOpen();
        self.quick_open_mode_cache = mode;
        switch (mode) {
            .files => {
                var id: usize = 0;
                // Open buffers first as recent.
                for (self.buffers.items) |*b| {
                    const name = try self.allocator.dupe(u8, b.title);
                    try self.quick_open_strings.append(self.allocator, name);
                    const dir = std.fs.path.dirname(b.path) orelse ".";
                    const dir_copy = try self.allocator.dupe(u8, dir);
                    try self.quick_open_strings.append(self.allocator, dir_copy);
                    const rel_copy = try self.allocator.dupe(u8, b.path);
                    try self.quick_open_strings.append(self.allocator, rel_copy);
                    try self.quick_open_items.append(self.allocator, .{
                        .id = id,
                        .name = name,
                        .path = dir_copy,
                        .badge = if (b.isDirty()) "●" else "open",
                        .recent = true,
                    });
                    id += 1;
                }
                for (self.explorer_entries.items) |e| {
                    if (e.kind != .file) continue;
                    var already = false;
                    for (self.buffers.items) |*b| {
                        if (std.mem.eql(u8, b.path, e.path)) {
                            already = true;
                            break;
                        }
                    }
                    if (already) continue;
                    const name = try self.allocator.dupe(u8, e.name);
                    try self.quick_open_strings.append(self.allocator, name);
                    const dir = std.fs.path.dirname(e.path) orelse ".";
                    const dir_copy = try self.allocator.dupe(u8, dir);
                    try self.quick_open_strings.append(self.allocator, dir_copy);
                    try self.quick_open_items.append(self.allocator, .{
                        .id = id,
                        .name = name,
                        .path = dir_copy,
                    });
                    id += 1;
                }
            },
            .commands => {
                for (palette_commands) |cmd| {
                    try self.quick_open_items.append(self.allocator, .{
                        .id = cmd.id,
                        .name = cmd.name,
                        .path = cmd.group,
                        .badge = cmd.key,
                    });
                }
            },
            .symbols => {
                if (self.activeBuffer()) |b| {
                    for (b.symbols.items, 0..) |sym, i| {
                        const ln = try std.fmt.allocPrint(self.allocator, ":{d}", .{sym.line});
                        try self.quick_open_strings.append(self.allocator, ln);
                        try self.quick_open_items.append(self.allocator, .{
                            .id = i,
                            .name = sym.name,
                            .path = @tagName(sym.kind),
                            .badge = ln,
                        });
                    }
                }
            },
            .line => {
                const max_l = if (self.activeBuffer()) |b| b.area.lineCount() else 1;
                const badge = try std.fmt.allocPrint(self.allocator, "1..{d}", .{max_l});
                try self.quick_open_strings.append(self.allocator, badge);
                try self.quick_open_items.append(self.allocator, .{
                    .id = 0,
                    .name = "Type a line number and press Enter",
                    .badge = badge,
                });
            },
        }
        self.quick_open.items = self.quick_open_items.items;
    }

    fn openQuickOpen(self: *Model, initial_prefix: []const u8) void {
        self.palette.is_open = false;
        self.quick_open.open();
        for (initial_prefix) |c| {
            _ = self.quick_open.query.handleKey(.{ .code = .{ .char = c } });
        }
        self.populateQuickOpen(self.quick_open.mode()) catch {};
    }

    fn openDialogTask(self: *Model, task: DialogTask, target_rel: []const u8) void {
        self.dialog_task = task;
        const len = @min(target_rel.len, self.dialog_target_rel.len);
        @memcpy(self.dialog_target_rel[0..len], target_rel[0..len]);
        self.dialog_target_len = len;
        const base = std.fs.path.basename(self.dialog_target_rel[0..len]);

        self.dialog = switch (task) {
            .new_file => .{ .title = " New File ", .message = "File name", .buttons = &.{ "Create", "Cancel" }, .body_height = 1, .borders = .rounded },
            .new_folder => .{ .title = " New Folder ", .message = "Folder name", .buttons = &.{ "Create", "Cancel" }, .body_height = 1, .borders = .rounded },
            .rename => .{ .title = " Rename ", .message = "New name", .buttons = &.{ "Rename", "Cancel" }, .body_height = 1, .borders = .rounded },
            .delete_entry => .{
                .title = " Delete ",
                .message = std.fmt.bufPrint(&self.dialog_message_buf, "Delete {s}?", .{base[0..@min(base.len, 180)]}) catch "Delete?",
                .buttons = &.{ "Delete", "Cancel" },
                .selected = 1,
                .borders = .rounded,
            },
            .unsaved_close, .unsaved_quit => unreachable,
        };
        self.dialog_input.setText(if (task == .rename) base else "") catch {};
        self.dialog_input.focused = true;
    }

    fn executeDialog(self: *Model) zui.Cmd {
        const task = self.dialog_task orelse return .none;
        self.dialog_task = null;

        switch (task) {
            .unsaved_close => {
                if (self.dialog.selected == 0) {
                    self.saveBufferAt(self.dialog_pending_tab) catch |err| {
                        self.toast.push(.danger, @errorName(err));
                        return .none;
                    };
                    self.forceCloseTab(self.dialog_pending_tab);
                } else if (self.dialog.selected == 1) {
                    self.forceCloseTab(self.dialog_pending_tab);
                }
                return .none;
            },
            .unsaved_quit => {
                if (self.dialog.selected == 0) {
                    self.saveAllDirty() catch |err| {
                        self.toast.push(.danger, @errorName(err));
                        return .none;
                    };
                    return .quit;
                } else if (self.dialog.selected == 1) {
                    return .quit;
                }
                return .none;
            },
            else => {},
        }

        if (self.dialog.selected == 1) return .none;
        self.performFileOp(task) catch |err| {
            self.toast.push(.danger, switch (err) {
                error.DirNotEmpty => "Folder is not empty",
                error.PathAlreadyExists => "Already exists",
                error.BadName => "Invalid name",
                else => @errorName(err),
            });
            return .none;
        };
        self.refreshWorkspace() catch {};
        return .none;
    }

    fn performFileOp(self: *Model, task: DialogTask) !void {
        const cwd = std.Io.Dir.cwd();
        const target_rel = self.dialog_target_rel[0..self.dialog_target_len];
        const target_abs = try self.resolveAbsPath(target_rel);
        defer self.allocator.free(target_abs);

        if (task == .delete_entry) {
            var is_dir = false;
            for (self.explorer_entries.items) |e| {
                if (std.mem.eql(u8, e.path, target_rel)) {
                    is_dir = (e.kind == .dir);
                    break;
                }
            }
            if (is_dir) {
                try cwd.deleteDir(self.io, target_abs);
            } else {
                try cwd.deleteFile(self.io, target_abs);
                for (self.buffers.items, 0..) |*b, i| {
                    if (std.mem.eql(u8, b.path, target_rel)) {
                        self.forceCloseTab(i);
                        break;
                    }
                }
            }
            self.appendLog(.info, "files", "Deleted {s}", .{target_rel});
            self.toast.push(.success, "Deleted");
            return;
        }

        const name = std.mem.trim(u8, self.dialog_input.text(), " \t");
        if (name.len == 0 or std.mem.eql(u8, name, ".") or std.mem.eql(u8, name, "..")) return error.BadName;
        for (name) |c| if (std.fs.path.isSep(c)) return error.BadName;

        const new_rel = if (task == .rename) blk: {
            if (std.fs.path.dirname(target_rel)) |parent| {
                break :blk try std.fmt.allocPrint(self.allocator, "{s}/{s}", .{ parent, name });
            } else {
                break :blk try self.allocator.dupe(u8, name);
            }
        } else if (target_rel.len == 0)
            try self.allocator.dupe(u8, name)
        else
            try std.fmt.allocPrint(self.allocator, "{s}/{s}", .{ target_rel, name });
        defer self.allocator.free(new_rel);

        const new_abs = try self.resolveAbsPath(new_rel);
        defer self.allocator.free(new_abs);

        if (task == .new_folder) {
            try cwd.createDir(self.io, new_abs, .default_dir);
            if (target_rel.len > 0 and !self.isDirExpanded(target_rel)) {
                try self.toggleExpandedDir(target_rel);
            }
            self.appendLog(.info, "files", "Created folder {s}", .{new_rel});
            self.toast.push(.success, "Folder created");
            return;
        }
        if (task == .new_file) {
            if (cwd.access(self.io, new_abs, .{})) |_| return error.PathAlreadyExists else |_| {}
            try cwd.writeFile(self.io, .{ .sub_path = new_abs, .data = "" });
            if (target_rel.len > 0 and !self.isDirExpanded(target_rel)) {
                try self.toggleExpandedDir(target_rel);
            }
            try self.refreshWorkspace();
            try self.openFile(new_rel, false);
            self.appendLog(.info, "files", "Created file {s}", .{new_rel});
            self.toast.push(.success, "File created");
            return;
        }
        if (task == .rename) {
            if (cwd.access(self.io, new_abs, .{})) |_| return error.PathAlreadyExists else |_| {}
            try cwd.rename(target_abs, cwd, new_abs, self.io);
            for (self.buffers.items) |*b| {
                if (std.mem.eql(u8, b.path, target_rel)) {
                    try b.setPaths(new_rel, new_abs);
                    break;
                }
            }
            self.appendLog(.info, "files", "Renamed {s} -> {s}", .{ target_rel, new_rel });
            self.toast.push(.success, "Renamed");
        }
    }

    fn selectedFolderRel(self: *const Model) []const u8 {
        if (self.explorer.selectedEntryIndex()) |idx| {
            const e = self.explorer_entries.items[idx];
            if (e.kind == .dir) return e.path;
            return std.fs.path.dirname(e.path) orelse "";
        }
        return "";
    }

    fn executeCommand(self: *Model, raw_id: usize) zui.Cmd {
        const cmd: CommandId = std.enums.fromInt(CommandId, raw_id) orelse return .none;
        switch (cmd) {
            .save => self.saveBufferAt(self.active_buffer) catch |err| self.toast.push(.danger, @errorName(err)),
            .save_all => self.saveAllDirty() catch |err| self.toast.push(.danger, @errorName(err)),
            .new_file => self.openDialogTask(.new_file, self.selectedFolderRel()),
            .new_folder => self.openDialogTask(.new_folder, self.selectedFolderRel()),
            .close_tab => {
                if (self.editor_surface != .buffer) {
                    self.editor_surface = .buffer;
                    self.need_fit = true;
                } else {
                    self.requestCloseTab(self.active_buffer);
                }
            },
            .close_other_tabs => self.closeOtherTabs(),
            .close_saved_tabs => self.closeSavedTabs(),
            .pin_tab => self.togglePinActiveTab(),
            .rename_entry => if (self.explorer.selectedEntryIndex()) |idx| {
                self.openDialogTask(.rename, self.explorer_entries.items[idx].path);
            },
            .delete_entry => if (self.explorer.selectedEntryIndex()) |idx| {
                self.openDialogTask(.delete_entry, self.explorer_entries.items[idx].path);
            },
            .toggle_sidebar => {
                self.activity_bar.sidebar_open = !self.activity_bar.sidebar_open;
                if (!self.activity_bar.sidebar_open and self.focus == .sidebar) self.focus = .editor;
            },
            .toggle_minimap => self.show_minimap = !self.show_minimap,
            .toggle_sticky_scroll => {
                self.show_sticky_scroll = !self.show_sticky_scroll;
                self.need_fit = true;
            },
            .toggle_breadcrumbs => {
                self.show_breadcrumbs = !self.show_breadcrumbs;
                self.need_fit = true;
            },
            .toggle_wrap => {
                self.word_wrap = !self.word_wrap;
                self.applySettingsToBuffers();
            },
            .toggle_hidden => {
                self.show_hidden = !self.show_hidden;
                self.refreshWorkspace() catch {};
            },
            .toggle_zen_mode => self.toggleZenMode(),
            .toggle_panel => {
                self.panel_open = !self.panel_open;
                if (self.panel_open) {
                    self.ensureAnalysisFresh();
                    self.focus = .panel;
                } else if (self.focus == .panel) {
                    self.focus = .editor;
                }
                self.need_fit = true;
            },
            .view_problems => self.openPanelTab(.problems),
            .view_todos => self.openPanelTab(.todos),
            .view_output => self.openPanelTab(.output),
            .open_settings => {
                self.editor_surface = .settings;
                self.focus = .editor;
                self.refreshSettingsItems();
            },
            .open_keybindings => {
                self.editor_surface = .keybindings;
                self.focus = .editor;
            },
            .open_palette => self.palette.open(),
            .toggle_comment => self.toggleLineComment(),
            .move_line_up => self.moveLine(true) catch {},
            .move_line_down => self.moveLine(false) catch {},
            .duplicate_line => self.duplicateLine() catch {},
            .find => {
                self.editor_surface = .buffer;
                self.find_open = true;
                self.find_replace_mode = false;
                self.focus = .find_bar;
                self.find_bar.in_replacement = false;
                if (self.activeBuffer()) |b| {
                    const sel = b.area.selected();
                    if (sel.len > 0 and std.mem.indexOfScalar(u8, sel, '\n') == null) {
                        self.find_query.setText(sel) catch {};
                        self.runInFileSearch(0, false);
                    }
                }
            },
            .replace => {
                self.editor_surface = .buffer;
                self.find_open = true;
                self.find_replace_mode = true;
                self.focus = .find_bar;
                self.find_bar.in_replacement = false;
            },
            .quick_open => self.openQuickOpen(""),
            .go_to_line => self.openQuickOpen(":"),
            .go_to_symbol => self.openQuickOpen("@"),
            .view_explorer => {
                self.sidebar_view = .explorer;
                self.activity_bar.sidebar_open = true;
                self.focus = .sidebar;
            },
            .view_search => {
                self.sidebar_view = .search;
                self.activity_bar.sidebar_open = true;
                self.focus = .sidebar;
                self.ws_search_focused_input = true;
            },
            .view_buffers => {
                self.sidebar_view = .buffers;
                self.activity_bar.sidebar_open = true;
                self.focus = .sidebar;
            },
            .view_outline => {
                self.sidebar_view = .outline;
                self.activity_bar.sidebar_open = true;
                self.focus = .sidebar;
            },
            .focus_explorer => {
                self.sidebar_view = .explorer;
                self.activity_bar.sidebar_open = true;
                self.focus = .sidebar;
            },
            .focus_editor => {
                self.focus = .editor;
            },
            .focus_tabs => if (self.buffers.items.len > 0) {
                self.focus = .tabs;
            },
            .focus_activity_bar => self.focus = .activity_bar,
            .quit => return self.requestQuit(),
        }
        return .none;
    }

    pub fn update(self: *Model, event: zui.Event) zui.Cmd {
        self.wire();
        switch (event) {
            .tick => _ = self.toast.advance(100),
            .resize => self.need_fit = true,
            .key => |key| return self.onKey(key),
            .mouse => |mouse| return self.onMouse(mouse),
            .paste => |pasted| self.onPaste(pasted),
            else => {},
        }
        return .none;
    }

    fn onPaste(self: *Model, pasted: []const u8) void {
        if (self.dialog_task != null) {
            self.dialog_input.paste(pasted) catch {};
            return;
        }
        if (self.focus == .sidebar and self.sidebar_view == .search and self.ws_search_focused_input) {
            for (pasted) |c| {
                if (c == '\n' or c == '\r') break;
                _ = self.workspace_search.handleKey(.{ .code = .{ .char = c } }, self.search_input_area);
            }
            if (self.workspace_search.takeAction()) |_| {
                self.runWorkspaceSearch() catch {};
            }
            return;
        }
        if (self.focus == .editor and self.editor_surface == .buffer) {
            if (self.activeBuffer()) |b| {
                b.area.paste(pasted) catch {};
                b.preview = false;
                self.analysis_dirty = true;
                b.refreshSymbols() catch {};
                self.syncTabAndBufferMeta() catch {};
                self.need_fit = true;
            }
        }
    }

    fn onKey(self: *Model, key: zui.Key) zui.Cmd {
        // Global quit shortcuts.
        if (key.matches('q', .{ .ctrl = true }) or key.code == .f and key.code.f == 10) {
            return self.requestQuit();
        }
        if (key.matches('c', .{ .ctrl = true }) and self.focus != .editor and self.dialog_task == null and !self.quick_open.is_open and !self.palette.is_open and !self.context_menu.is_open) {
            return self.requestQuit();
        }

        // 0. Context Menu overlay owns keys when open.
        if (self.context_menu.is_open) {
            if (self.context_menu.handleKey(key)) {
                if (self.context_menu.takeChosen()) |id| return self.executeCommand(id);
            }
            return .none;
        }

        // 1. Modal Dialog owns all keys when active.
        if (self.dialog_task) |task| {
            if (key.is(.escape)) {
                self.dialog_task = null;
                return .none;
            }
            if (key.is(.enter)) return self.executeDialog();
            const is_text = (task == .new_file or task == .new_folder or task == .rename);
            if (key.is(.tab) or !is_text) {
                _ = self.dialog.handleKey(key, self.dialog_area);
            } else {
                _ = self.dialog_input.handleKey(key) catch {};
            }
            return .none;
        }

        // 2. Command Palette overlay.
        if (self.palette.is_open) {
            if (self.palette.handleKey(key, self.screen_area)) {
                if (self.palette.takeChosen()) |id| return self.executeCommand(id);
            }
            return .none;
        }

        // 3. Quick Open overlay.
        if (self.quick_open.is_open) {
            if (key.is(.enter) and self.quick_open.mode() == .line) {
                const raw = std.mem.trim(u8, self.quick_open.query.text()[1..], " ");
                const line_num = std.fmt.parseInt(usize, raw, 10) catch 1;
                self.quick_open.is_open = false;
                self.gotoLine(line_num);
                return .none;
            }
            if (self.quick_open.handleKey(key)) {
                const cur_mode = self.quick_open.mode();
                if (cur_mode != self.quick_open_mode_cache) {
                    self.populateQuickOpen(cur_mode) catch {};
                }
                if (self.quick_open.takeOpened()) |picked| {
                    switch (self.quick_open_mode_cache) {
                        .files => {
                            if (picked < self.buffers.items.len) {
                                self.active_buffer = picked;
                                self.editor_surface = .buffer;
                                self.focus = .editor;
                                self.need_fit = true;
                                self.syncTabAndBufferMeta() catch {};
                            } else {
                                // Map picked index back to explorer_entries.
                                var file_idx = picked - self.buffers.items.len;
                                for (self.explorer_entries.items) |e| {
                                    if (e.kind != .file) continue;
                                    var is_open_buf = false;
                                    for (self.buffers.items) |*b| {
                                        if (std.mem.eql(u8, b.path, e.path)) {
                                            is_open_buf = true;
                                            break;
                                        }
                                    }
                                    if (is_open_buf) continue;
                                    if (file_idx == 0) {
                                        self.openFile(e.path, false) catch {};
                                        break;
                                    }
                                    file_idx -= 1;
                                }
                            }
                        },
                        .commands => return self.executeCommand(picked),
                        .symbols => {
                            if (self.activeBuffer()) |b| {
                                if (picked < b.symbols.items.len) {
                                    self.gotoLine(b.symbols.items[picked].line);
                                }
                            }
                        },
                        .line => {},
                    }
                }
            }
            return .none;
        }

        // 4. Global workbench shortcuts.
        if (key.code == .f and key.code.f == 1) {
            self.palette.open();
            return .none;
        }
        if (key.code == .f and key.code.f == 8) {
            self.ensureAnalysisFresh();
            const h = if (self.panel_open) self.output_panel.contentArea(self.panel_area).height else 8;
            if (self.diagnostics_list.step(!key.mods.shift, h)) {
                if (self.diagnostics_list.takeOpened()) |place| self.openDiagnosticPlace(place.group, place.item);
            }
            return .none;
        }
        if (key.matches('p', .{ .ctrl = true, .shift = true })) {
            self.palette.open();
            return .none;
        }
        if (key.matches('o', .{ .ctrl = true, .shift = true })) {
            self.openQuickOpen("@");
            return .none;
        }
        if (key.matches('m', .{ .ctrl = true, .shift = true })) {
            _ = self.executeCommand(@intFromEnum(CommandId.view_problems));
            return .none;
        }
        if (key.matches('u', .{ .ctrl = true, .shift = true })) {
            _ = self.executeCommand(@intFromEnum(CommandId.view_output));
            return .none;
        }
        if (key.matches('p', .{ .ctrl = true })) {
            self.openQuickOpen("");
            return .none;
        }
        if (key.matches('g', .{ .ctrl = true })) {
            self.openQuickOpen(":");
            return .none;
        }
        if (key.matches('b', .{ .ctrl = true })) {
            _ = self.executeCommand(@intFromEnum(CommandId.toggle_sidebar));
            return .none;
        }
        if (key.matches('j', .{ .ctrl = true })) {
            _ = self.executeCommand(@intFromEnum(CommandId.toggle_panel));
            return .none;
        }
        if (key.matches(',', .{ .ctrl = true })) {
            _ = self.executeCommand(@intFromEnum(CommandId.open_settings));
            return .none;
        }
        if (key.matches('k', .{ .ctrl = true })) {
            _ = self.executeCommand(@intFromEnum(CommandId.open_keybindings));
            return .none;
        }
        if (key.matches('s', .{ .ctrl = true })) {
            _ = self.executeCommand(@intFromEnum(CommandId.save));
            return .none;
        }
        if (key.matches('n', .{ .ctrl = true })) {
            _ = self.executeCommand(@intFromEnum(CommandId.new_file));
            return .none;
        }
        if (key.matches('w', .{ .ctrl = true })) {
            _ = self.executeCommand(@intFromEnum(CommandId.close_tab));
            return .none;
        }
        if (key.matches('f', .{ .ctrl = true, .shift = true })) {
            _ = self.executeCommand(@intFromEnum(CommandId.view_search));
            return .none;
        }
        if (key.matches('f', .{ .ctrl = true })) {
            _ = self.executeCommand(@intFromEnum(CommandId.find));
            return .none;
        }
        if (key.matches('h', .{ .ctrl = true }) and !(self.focus == .sidebar and self.sidebar_view == .search and self.ws_search_focused_input)) {
            _ = self.executeCommand(@intFromEnum(CommandId.replace));
            return .none;
        }
        if (key.matches('z', .{ .alt = true, .shift = true })) {
            _ = self.executeCommand(@intFromEnum(CommandId.toggle_zen_mode));
            return .none;
        }
        if (key.matches('m', .{ .alt = true })) {
            _ = self.executeCommand(@intFromEnum(CommandId.toggle_minimap));
            return .none;
        }
        if (key.matches('z', .{ .alt = true })) {
            _ = self.executeCommand(@intFromEnum(CommandId.toggle_wrap));
            return .none;
        }
        if (key.code == .page_down and key.mods.ctrl) {
            if (self.buffers.items.len > 0) {
                self.active_buffer = (self.active_buffer + 1) % self.buffers.items.len;
                self.editor_surface = .buffer;
                self.need_fit = true;
            }
            return .none;
        }
        if (key.code == .page_up and key.mods.ctrl) {
            if (self.buffers.items.len > 0) {
                self.active_buffer = if (self.active_buffer == 0) self.buffers.items.len - 1 else self.active_buffer - 1;
                self.editor_surface = .buffer;
                self.need_fit = true;
            }
            return .none;
        }
        if (key.code == .f and key.code.f == 6) {
            if (key.mods.shift) {
                self.cycleFocus();
            } else {
                self.toggleTreeEditorFocus();
            }
            return .none;
        }
        if (key.matches('e', .{ .ctrl = true, .shift = true }) or key.matches('1', .{ .alt = true }) or key.matches('0', .{ .ctrl = true })) {
            _ = self.executeCommand(@intFromEnum(CommandId.focus_explorer));
            return .none;
        }
        if (key.matches('2', .{ .alt = true }) or key.matches('1', .{ .ctrl = true })) {
            _ = self.executeCommand(@intFromEnum(CommandId.focus_editor));
            return .none;
        }

        if (key.mods.ctrl and key.mods.alt and !key.mods.shift) {
            if (Direction.fromKey(key)) |dir| {
                _ = self.moveFocus(dir);
                return .none;
            }
        }

        // 5. Focused pane dispatch.
        switch (self.focus) {
            .find_bar => {
                if (self.find_bar.handleKey(key) catch false) {
                    if (self.find_bar.takeAction()) |act| self.handleFindAction(act);
                    return .none;
                }
            },
            .activity_bar => {
                if (key.is(.tab) or key.is(.right)) {
                    _ = self.moveFocus(.right);
                    return .none;
                }
                if (key.is(.escape)) {
                    self.focus = .editor;
                    return .none;
                }
                if (key.is(.enter) or key.matches(' ', .{})) {
                    self.activity_bar.sidebar_open = true;
                    self.focus = .sidebar;
                    return .none;
                }
                if (self.activity_bar.handleKey(key)) {
                    if (self.activity_bar.takeRequest()) |req| {
                        if (key.code == .char and key.code.char >= '1' and key.code.char <= '9') {
                            self.handleActivityRequest(req);
                        } else if (req.index < self.activity_items.len - 1) {
                            // Walking the bar shows each view without leaving the bar.
                            self.sidebar_view = @enumFromInt(req.index);
                        }
                    }
                    return .none;
                }
            },
            .tabs => {
                if (key.is(.enter) or key.is(.escape) or key.is(.tab)) {
                    self.focus = .editor;
                    return .none;
                }
                if (key.is(.down) or key.is(.up) or (key.is(.left) and self.active_buffer == 0)) {
                    _ = self.moveFocus(Direction.fromKey(key).?);
                    return .none;
                }
                if (self.tabs_bar.handleKey(key)) self.handleTabRequest();
            },
            .sidebar => {
                if (key.is(.tab) and !key.mods.shift and !(self.sidebar_view == .search and self.ws_search_focused_input)) {
                    self.focus = .editor;
                    return .none;
                }
                if (key.is(.escape)) {
                    switch (self.sidebar_view) {
                        .explorer => if (!self.explorer.filtering and self.explorer.filter.len == 0) {
                            self.focus = .editor;
                            return .none;
                        },
                        .search => if (self.ws_search_focused_input and self.workspace_search.query.len == 0 and self.workspace_search.replace.len == 0) {
                            self.focus = .editor;
                            return .none;
                        },
                        .buffers, .outline => {
                            self.focus = .editor;
                            return .none;
                        },
                    }
                }
                if (self.handleSidebarKey(key)) return .none;
                // The view had no use for the arrow: go on to the next tile.
                if (key.is(.left) or key.is(.right)) _ = self.moveFocus(Direction.fromKey(key).?);
                return .none;
            },
            .editor => {
                switch (self.editor_surface) {
                    .settings => {
                        if (self.settings_editor.handleKey(key, self.editor_area)) {
                            if (self.settings_editor.takeRequest()) |req| self.handleSettingsRequest(req);
                            return .none;
                        }
                        if (key.is(.escape)) {
                            self.editor_surface = .buffer;
                            self.need_fit = true;
                            return .none;
                        }
                    },
                    .keybindings => {
                        if (self.keybindings_editor.handleKey(key, self.editor_area)) {
                            if (self.keybindings_editor.takeRequest()) |req| return self.handleKeybindingRequest(req);
                            return .none;
                        }
                        if (key.is(.escape)) {
                            self.editor_surface = .buffer;
                            self.need_fit = true;
                            return .none;
                        }
                    },
                    .buffer => {
                        if (self.buffers.items.len == 0) {
                            if (self.welcome_page.handleKey(key, self.editor_area)) {
                                if (self.welcome_page.takeActivated()) |sel| self.handleWelcomeSelection(sel);
                                return .none;
                            }
                        } else {
                            if (key.mods.alt and !key.mods.ctrl) {
                                if (key.code == .down and key.mods.shift) {
                                    self.duplicateLine() catch {};
                                    return .none;
                                }
                                if (key.code == .up and !key.mods.shift) {
                                    self.moveLine(true) catch {};
                                    return .none;
                                }
                                if (key.code == .down and !key.mods.shift) {
                                    self.moveLine(false) catch {};
                                    return .none;
                                }
                            }
                            if (self.activeCodeEditor()) |*ed_const| {
                                var ed = ed_const.*;
                                const prev_hash = if (self.activeBuffer()) |b| hashText(b.area.text()) else 0;
                                if (ed.handleKey(key) catch false) {
                                    if (self.activeBuffer()) |b| {
                                        if (hashText(b.area.text()) != prev_hash) {
                                            b.preview = false;
                                            self.analysis_dirty = true;
                                            b.refreshSymbols() catch {};
                                            self.syncTabAndBufferMeta() catch {};
                                        }
                                        self.need_fit = true;
                                    }
                                    return .none;
                                }
                            }
                        }
                        if (key.is(.escape)) {
                            if (self.activeBuffer()) |b| {
                                if (b.area.anchor != null) {
                                    b.area.anchor = null;
                                    return .none;
                                }
                            }
                            if (self.find_open) {
                                self.find_open = false;
                                return .none;
                            }
                            if (self.activity_bar.sidebar_open) {
                                self.focus = .sidebar;
                                return .none;
                            }
                        }
                    },
                }
            },
            .panel => {
                const active_tab: PanelTab = @enumFromInt(@min(self.output_panel.active_tab, 2));
                const body = self.output_panel.contentArea(self.panel_area);
                self.output_panel.lines = if (active_tab == .output) self.output_lines.items else &.{};
                if (self.output_panel.handleKey(key, self.panel_area)) {
                    if (self.output_panel.takeAction()) |act| self.handleOutputPanelAction(act);
                    return .none;
                }
                switch (active_tab) {
                    .problems => if (self.diagnostics_list.handleKey(key, body)) {
                        if (self.diagnostics_list.takeOpened()) |place| self.openDiagnosticPlace(place.group, place.item);
                        return .none;
                    },
                    .todos => if (self.todo_scanner.handleKey(key, body)) {
                        if (self.todo_scanner.takePicked()) |idx| self.openTodoIndex(idx);
                        return .none;
                    },
                    .output => {},
                }
            },
        }
        return .none;
    }

    fn toggleTreeEditorFocus(self: *Model) void {
        if (self.focus == .sidebar) {
            self.focus = .editor;
        } else {
            self.activity_bar.sidebar_open = true;
            self.focus = .sidebar;
        }
    }

    /// The next visible tile, in the order they are laid out.
    fn cycleFocus(self: *Model) void {
        const zones = std.enums.values(FocusZone);
        var i: usize = @intFromEnum(self.focus);
        for (0..zones.len) |_| {
            i = (i + 1) % zones.len;
            if (!self.tileArea(zones[i]).isEmpty()) {
                self.focus = zones[i];
                return;
            }
        }
    }

    /// Where a tile was last drawn; empty when it is not on screen.
    fn tileArea(self: *const Model, zone: FocusZone) Rect {
        return switch (zone) {
            .activity_bar => self.activity_area,
            .sidebar => if (self.activity_bar.sidebar_open) self.sidebar_area else .{},
            .tabs => if (self.buffers.items.len > 0) self.tabs_area else .{},
            .find_bar => if (self.find_open) self.find_area else .{},
            .editor => self.editor_area,
            .panel => if (self.panel_open) self.panel_area else .{},
        };
    }

    /// Focuses the nearest tile on that side. Of tiles equally near, the one
    /// that shares the longest edge wins. False when there is none.
    fn moveFocus(self: *Model, dir: Direction) bool {
        const from = self.tileArea(self.focus);
        if (from.isEmpty()) {
            self.focus = .editor;
            return true;
        }
        var best: ?FocusZone = null;
        var best_gap: u16 = 0;
        var best_shared: u16 = 0;
        for (std.enums.values(FocusZone)) |zone| {
            const to = self.tileArea(zone);
            if (zone == self.focus or to.isEmpty()) continue;
            const ahead = switch (dir) {
                .left => to.right() <= from.x,
                .right => to.x >= from.right(),
                .up => to.bottom() <= from.y,
                .down => to.y >= from.bottom(),
            };
            if (!ahead) continue;
            const gap = switch (dir) {
                .left => from.x - to.right(),
                .right => to.x - from.right(),
                .up => from.y - to.bottom(),
                .down => to.y - from.bottom(),
            };
            const shared = switch (dir) {
                .left, .right => @min(from.bottom(), to.bottom()) -| @max(from.y, to.y),
                .up, .down => @min(from.right(), to.right()) -| @max(from.x, to.x),
            };
            if (shared == 0) continue;
            if (best == null or gap < best_gap or (gap == best_gap and shared > best_shared)) {
                best = zone;
                best_gap = gap;
                best_shared = shared;
            }
        }
        self.focus = best orelse return false;
        return true;
    }

    fn handleTabRequest(self: *Model) void {
        const req = self.tabs_bar.takeRequest() orelse return;
        switch (req.action) {
            .select => {
                self.active_buffer = req.index;
                self.editor_surface = .buffer;
                self.need_fit = true;
            },
            .close => self.requestCloseTab(req.index),
            .toggle_pin => {
                if (req.index < self.buffers.items.len) {
                    self.buffers.items[req.index].pinned = !self.buffers.items[req.index].pinned;
                    self.syncTabAndBufferMeta() catch {};
                }
            },
            else => {},
        }
    }

    fn handleActivityRequest(self: *Model, req: zui.code.ActivityRequest) void {
        if (req.index == 4) {
            self.palette.open();
            return;
        }
        self.sidebar_view = @enumFromInt(req.index);
        if (req.action == .select or self.activity_bar.sidebar_open) {
            self.focus = .sidebar;
            if (self.sidebar_view == .search) self.ws_search_focused_input = true;
        } else {
            self.focus = .editor;
        }
    }

    /// False when the view shown has no use for the key.
    fn handleSidebarKey(self: *Model, key: zui.Key) bool {
        const list_area = if (self.sidebar_body_area.isEmpty()) self.sidebar_area else self.sidebar_body_area;
        switch (self.sidebar_view) {
            .explorer => {
                if (self.explorer.handleKey(key, list_area)) {
                    if (self.explorer.takeRequest()) |req| self.handleExplorerRequest(req);
                    return true;
                }
                return self.explorer.filtering;
            },
            .search => {
                if (self.ws_search_focused_input) {
                    if (self.workspace_search.active_field == .replace and key.code == .enter and (key.mods.ctrl or key.mods.alt)) {
                        self.replaceAllInWorkspace() catch {};
                        return true;
                    }
                    if (key.is(.enter)) {
                        if (self.workspace_search.active_field == .replace) {
                            self.replaceAllInWorkspace() catch {};
                        } else {
                            self.runWorkspaceSearch() catch {};
                            if (self.search_files.items.len > 0) self.ws_search_focused_input = false;
                        }
                        return true;
                    }
                    if (key.is(.down)) {
                        if (self.search_files.items.len > 0) self.ws_search_focused_input = false;
                        return true;
                    }
                    if (key.is(.tab) and !self.workspace_search.show_replace and !self.workspace_search.show_files) {
                        if (self.search_files.items.len > 0) {
                            self.ws_search_focused_input = false;
                        } else {
                            self.focus = .editor;
                        }
                        return true;
                    }
                    if (self.workspace_search.handleKey(key, self.search_input_area)) {
                        if (self.workspace_search.takeAction()) |act| switch (act) {
                            .search => self.runWorkspaceSearch() catch {},
                            .replace_all => self.replaceAllInWorkspace() catch {},
                            .clear => self.clearSearchResults(),
                        };
                        return true;
                    }
                    return false;
                } else {
                    if (key.is(.escape) or key.matches('/', .{}) or (key.is(.up) and self.search_results.selected == 0)) {
                        self.ws_search_focused_input = true;
                        return true;
                    }
                    if (self.search_results.handleKey(key, self.search_list_area)) {
                        if (self.search_results.takeOpened()) |place| self.openSearchPlace(place.group, place.item);
                        return true;
                    }
                }
            },
            .buffers => {
                if (self.buffers_view.handleKey(key, list_area)) {
                    if (self.buffers_view.takeRequest()) |req| self.handleBufferRequest(req);
                    return true;
                }
            },
            .outline => {
                if (self.outline.handleKey(key, list_area)) {
                    if (self.outline.takeOpened()) |idx| {
                        if (self.activeBuffer()) |b| {
                            if (idx < b.symbols.items.len) self.gotoLine(b.symbols.items[idx].line);
                        }
                    }
                    return true;
                }
            },
        }
        return false;
    }

    fn handleWelcomeSelection(self: *Model, sel: zui.code.WelcomeSelection) void {
        switch (sel.section) {
            .start => switch (sel.index) {
                0 => _ = self.executeCommand(@intFromEnum(CommandId.new_file)),
                1 => self.openQuickOpen(""),
                2 => _ = self.executeCommand(@intFromEnum(CommandId.view_search)),
                3 => self.openPanelTab(.problems),
                4 => _ = self.executeCommand(@intFromEnum(CommandId.open_settings)),
                5 => _ = self.executeCommand(@intFromEnum(CommandId.open_keybindings)),
                else => {},
            },
            .recent => {
                if (sel.index < self.welcome_recent_len) {
                    self.openFile(self.welcome_recent[sel.index].path, false) catch {};
                }
            },
            .walkthrough => {
                if (sel.index < self.welcome_walkthroughs.len) {
                    self.welcome_walkthroughs[sel.index].done = 1;
                    switch (sel.index) {
                        0 => self.openQuickOpen(""),
                        1 => _ = self.executeCommand(@intFromEnum(CommandId.view_search)),
                        2 => self.openPanelTab(.problems),
                        else => {},
                    }
                }
            },
        }
    }

    fn handleKeybindingRequest(self: *Model, req: zui.code.KeybindingRequest) zui.Cmd {
        if (req.index >= keybinding_commands.len) return .none;
        switch (req.action) {
            .rebind => {
                const cmd = keybinding_commands[req.index];
                self.editor_surface = .buffer;
                self.need_fit = true;
                return self.executeCommand(@intFromEnum(cmd));
            },
            .remove, .reset, .edit_when => {
                self.toast.push(.info, "Default workbench keybindings are read-only");
                return .none;
            },
        }
    }

    fn handleOutputPanelAction(self: *Model, act: zui.code.OutputPanelAction) void {
        switch (act) {
            .switch_tab => {
                self.output_panel.active_tab = @min(self.output_panel.active_tab, 2);
                self.ensureAnalysisFresh();
            },
            .clear => {
                if (self.output_panel.active_tab == @intFromEnum(PanelTab.output)) {
                    self.clearOutput();
                    self.toast.push(.info, "Output log cleared");
                } else {
                    self.analysis_dirty = true;
                    self.ensureAnalysisFresh();
                    self.toast.push(.info, "Workspace diagnostics refreshed");
                }
            },
            .toggle_maximize => {
                self.need_fit = true;
            },
            .close => {
                self.panel_open = false;
                self.output_panel.maximized = false;
                if (self.focus == .panel) self.focus = .editor;
                self.need_fit = true;
            },
        }
    }

    fn openDiagnosticPlace(self: *Model, group: usize, maybe_item: ?usize) void {
        if (group >= self.diag_files.items.len) return;
        const file = self.diag_files.items[group];
        const idx = maybe_item orelse return;
        if (idx >= file.items.len) return;
        const d = file.items[idx];
        self.jumpToFileLine(file.path, d.line);
    }

    fn openTodoIndex(self: *Model, idx: usize) void {
        if (idx >= self.todo_items.items.len) return;
        const item = self.todo_items.items[idx];
        self.jumpToFileLine(item.file, item.line);
    }

    fn openContextMenuAt(self: *Model, items: []const zui.MenuItem, col: u16, row: u16) void {
        self.context_menu.items = items;
        self.context_menu.openAt(Rect.init(col, row, 1, 1));
    }

    fn handleExplorerRequest(self: *Model, req: zui.code.ExplorerRequest) void {
        if (req.index >= self.explorer_entries.items.len) return;
        const entry = self.explorer_entries.items[req.index];
        switch (req.action) {
            .toggle_dir => {
                self.toggleExpandedDir(entry.path) catch {};
                self.refreshWorkspace() catch {};
            },
            .open => self.openFile(entry.path, true) catch {},
            .new_file => {
                const parent = if (entry.kind == .dir) entry.path else (std.fs.path.dirname(entry.path) orelse "");
                self.openDialogTask(.new_file, parent);
            },
            .rename => self.openDialogTask(.rename, entry.path),
            .delete => self.openDialogTask(.delete_entry, entry.path),
        }
    }

    fn handleBufferRequest(self: *Model, req: zui.code.WorkspaceBuffers.Request) void {
        if (req.index >= self.buffers.items.len) return;
        switch (req.action) {
            .open => {
                self.active_buffer = req.index;
                self.editor_surface = .buffer;
                self.focus = .editor;
                self.need_fit = true;
            },
            .close => self.requestCloseTab(req.index),
            .toggle_pin => {
                self.buffers.items[req.index].pinned = !self.buffers.items[req.index].pinned;
                self.buffers.items[req.index].preview = false;
                self.syncTabAndBufferMeta() catch {};
            },
        }
    }

    fn openSearchPlace(self: *Model, group: usize, maybe_item: ?usize) void {
        if (group >= self.search_files.items.len) return;
        const file = self.search_files.items[group];
        const item = maybe_item orelse return;
        if (item >= file.items.len) return;
        const hit = file.items[item];
        self.openFile(file.path, false) catch return;
        self.gotoLine(hit.line);
    }

    fn onMouse(self: *Model, mouse: zui.MouseEvent) zui.Cmd {
        defer {
            const pos = mouse.position();
            self.mouse_pos = pos;
            const on_divider = !self.sidebar_area.isEmpty() and
                self.sidebar_split.panes(self.split_area).divider.contains(pos);
            self.divider_hover = if (on_divider or self.sidebar_split.dragging) mouse.row else null;

            const on_panel_div = self.panel_open and !self.output_panel.maximized and !self.panel_area.isEmpty() and
                self.panel_split.panes(self.main_split_area).divider.contains(pos);
            self.panel_divider_hover = if (on_panel_div or self.panel_split.dragging) mouse.col else null;
        }
        if (self.context_menu.is_open) {
            if (self.context_menu.handleMouse(mouse, self.screen_area)) {
                if (self.context_menu.takeChosen()) |id| return self.executeCommand(id);
            }
            return .none;
        }
        if (self.dialog_task != null) {
            if (self.dialog.handleMouse(mouse, self.dialog_area)) {
                return self.executeDialog();
            }
            return .none;
        }
        if (self.palette.is_open) {
            if (self.palette.handleMouse(mouse, self.screen_area)) {
                if (self.palette.takeChosen()) |id| return self.executeCommand(id);
            }
            return .none;
        }
        if (self.quick_open.is_open) {
            if (self.quick_open.handleMouse(mouse, self.screen_area)) {
                if (self.quick_open.takeOpened()) |picked| {
                    if (self.quick_open_mode_cache == .files and picked < self.buffers.items.len) {
                        self.active_buffer = picked;
                        self.editor_surface = .buffer;
                        self.focus = .editor;
                        self.need_fit = true;
                    }
                }
            }
            return .none;
        }

        if (self.activity_bar.sidebar_open and self.sidebar_split.handleMouse(mouse, self.split_area)) {
            self.need_fit = true;
            return .none;
        }
        if (self.panel_open and !self.output_panel.maximized and self.panel_split.handleMouse(mouse, self.main_split_area)) {
            self.need_fit = true;
            return .none;
        }

        // Keep an active text or minimap drag/release alive even if the pointer moves outside its area.
        if (self.editor_surface == .buffer) {
            if (self.activeBuffer()) |b| {
                if (b.area.dragging) {
                    if (self.activeCodeEditor()) |*ed_const| {
                        var ed = ed_const.*;
                        if (ed.handleMouse(mouse, self.editor_area)) return .none;
                    }
                }
            }
        }
        if (self.minimap.dragging) {
            if (self.minimap.handleMouse(mouse, self.minimap_area)) {
                if (self.activeBuffer()) |b| {
                    b.area.scroll = std.math.lossyCast(u16, self.minimap.top);
                }
                return .none;
            }
        }

        // Right-click opens contextual menus on tabs, explorer, or code editor.
        if (mouse.button == .right and mouse.action == .press) {
            const pos = mouse.position();
            if (self.buffers.items.len > 0 and self.tabs_area.contains(pos)) {
                self.focus = .tabs;
                self.openContextMenuAt(&tab_context_items, mouse.col, mouse.row);
                return .none;
            }
            if (self.activity_bar.sidebar_open and self.sidebar_view == .explorer and self.sidebar_area.contains(pos)) {
                self.focus = .sidebar;
                const list_area = if (self.sidebar_body_area.isEmpty()) self.sidebar_area else self.sidebar_body_area;
                if (self.explorer.entryAt(pos, list_area)) |vis_i| {
                    self.explorer.selected = vis_i;
                }
                self.openContextMenuAt(&explorer_context_items, mouse.col, mouse.row);
                return .none;
            }
            if (self.editor_surface == .buffer and self.buffers.items.len > 0 and self.editor_area.contains(pos)) {
                self.focus = .editor;
                self.openContextMenuAt(&editor_context_items, mouse.col, mouse.row);
                return .none;
            }
        }

        if (self.activity_bar.handleMouse(mouse, self.activity_area)) {
            if (self.activity_bar.takeRequest()) |req| self.handleActivityRequest(req);
            return .none;
        }

        if (self.activity_bar.sidebar_open and self.sidebar_area.contains(mouse.position())) {
            const is_press = (mouse.action == .press);
            if (is_press) self.focus = .sidebar;
            const list_area = if (self.sidebar_body_area.isEmpty()) self.sidebar_area else self.sidebar_body_area;
            switch (self.sidebar_view) {
                .explorer => {
                    if (self.explorer.handleMouse(mouse, list_area)) {
                        if (self.explorer.takeRequest()) |req| {
                            if (req.action == .open and req.index < self.explorer_entries.items.len) {
                                // Double-click opens permanently (non-preview).
                                self.openFile(self.explorer_entries.items[req.index].path, false) catch {};
                            } else {
                                self.handleExplorerRequest(req);
                            }
                        } else if (mouse.isLeft(.press) and list_area.contains(mouse.position())) {
                            // Single-clicking a file previews it while keeping tree focus;
                            // double-clicking opens it permanently and focuses the editor.
                            if (self.explorer.selectedEntryIndex()) |idx| {
                                const entry = self.explorer_entries.items[idx];
                                if (entry.kind != .dir) {
                                    self.openFile(entry.path, true) catch {};
                                    self.focus = .sidebar;
                                }
                            }
                        }
                    }
                },
                .search => {
                    if (self.search_input_area.contains(mouse.position())) {
                        if (is_press) self.ws_search_focused_input = true;
                        if (self.workspace_search.handleMouse(mouse, self.search_input_area)) {
                            if (self.workspace_search.takeAction()) |act| switch (act) {
                                .search => self.runWorkspaceSearch() catch {},
                                .replace_all => self.replaceAllInWorkspace() catch {},
                                .clear => self.clearSearchResults(),
                            };
                        }
                    } else if (self.search_list_area.contains(mouse.position())) {
                        if (is_press) self.ws_search_focused_input = false;
                        if (self.search_results.handleMouse(mouse, self.search_list_area)) {
                            if (self.search_results.takeOpened()) |place| self.openSearchPlace(place.group, place.item);
                        }
                    }
                },
                .buffers => {
                    if (self.buffers_view.handleMouse(mouse, list_area)) {
                        if (self.buffers_view.takeRequest()) |req| {
                            self.handleBufferRequest(req);
                        } else if (mouse.isLeft(.press) and list_area.contains(mouse.position())) {
                            if (self.buffers_view.selected < self.buffers.items.len) {
                                self.active_buffer = self.buffers_view.selected;
                                self.editor_surface = .buffer;
                                self.focus = .editor;
                                self.need_fit = true;
                            }
                        }
                    }
                },
                .outline => {
                    if (self.outline.handleMouse(mouse, list_area)) {
                        if (self.outline.takeOpened()) |idx| {
                            if (self.activeBuffer()) |b| {
                                if (idx < b.symbols.items.len) self.gotoLine(b.symbols.items[idx].line);
                            }
                        }
                    }
                },
            }
            return .none;
        }

        if (self.panel_open and self.panel_area.contains(mouse.position())) {
            if (mouse.action == .press) self.focus = .panel;
            const active_tab: PanelTab = @enumFromInt(@min(self.output_panel.active_tab, 2));
            self.output_panel.lines = if (active_tab == .output) self.output_lines.items else &.{};
            const body = self.output_panel.contentArea(self.panel_area);
            if (!body.contains(mouse.position()) or active_tab == .output) {
                if (self.output_panel.handleMouse(mouse, self.panel_area)) {
                    if (self.output_panel.takeAction()) |act| self.handleOutputPanelAction(act);
                    return .none;
                }
            }
            switch (active_tab) {
                .problems => if (self.diagnostics_list.handleMouse(mouse, body)) {
                    if (self.diagnostics_list.takeOpened()) |place| self.openDiagnosticPlace(place.group, place.item);
                },
                .todos => if (self.todo_scanner.handleMouse(mouse, body)) {
                    if (self.todo_scanner.takePicked()) |idx| self.openTodoIndex(idx);
                },
                .output => {},
            }
            return .none;
        }

        if (self.tabs_area.contains(mouse.position())) {
            if (mouse.action == .press) self.focus = .editor;
            if (self.tabs_bar.handleMouse(mouse, self.tabs_area)) self.handleTabRequest();
            return .none;
        }

        if (self.breadcrumbs_area.contains(mouse.position())) {
            if (mouse.action == .press) self.focus = .editor;
            return .none;
        }

        if (self.find_open and self.find_area.contains(mouse.position())) {
            if (mouse.action == .press) self.focus = .find_bar;
            if (self.find_bar.handleMouse(mouse, self.find_area)) {
                if (self.find_bar.takeAction()) |act| self.handleFindAction(act);
            }
            return .none;
        }

        if (self.show_minimap and self.minimap_area.contains(mouse.position())) {
            if (mouse.isLeft(.press)) self.focus = .editor;
            if (self.minimap.handleMouse(mouse, self.minimap_area)) {
                if (self.activeBuffer()) |b| {
                    b.area.scroll = std.math.lossyCast(u16, self.minimap.top);
                }
            }
            return .none;
        }

        if (!self.sticky_area.isEmpty() and self.sticky_area.contains(mouse.position())) {
            if (mouse.isLeft(.press)) {
                self.focus = .editor;
                if (self.sticky_context.handleMouse(mouse, self.sticky_area)) {
                    if (self.sticky_context.takeOpened()) |line_idx| {
                        self.gotoLine(line_idx + 1);
                    }
                }
                return .none;
            }
        }

        if (self.editor_area.contains(mouse.position()) or self.sticky_area.contains(mouse.position())) {
            if (mouse.action == .press) self.focus = .editor;
            switch (self.editor_surface) {
                .settings => {
                    if (self.settings_editor.handleMouse(mouse, self.editor_area)) {
                        if (self.settings_editor.takeRequest()) |req| self.handleSettingsRequest(req);
                    }
                },
                .keybindings => {
                    if (self.keybindings_editor.handleMouse(mouse, self.editor_area)) {
                        if (self.keybindings_editor.takeRequest()) |req| return self.handleKeybindingRequest(req);
                    }
                },
                .buffer => {
                    if (self.buffers.items.len == 0) {
                        if (self.welcome_page.handleMouse(mouse, self.editor_area)) {
                            if (self.welcome_page.takeActivated()) |sel| self.handleWelcomeSelection(sel);
                        }
                    } else if (self.activeCodeEditor()) |*ed_const| {
                        var ed = ed_const.*;
                        _ = ed.handleMouse(mouse, self.editor_area);
                    }
                },
            }
        }
        return .none;
    }

    pub fn view(self: *Model, frame: *zui.Frame) void {
        self.wire();
        const buf = frame.buffer;
        self.screen_area = frame.area;
        if (frame.area.isEmpty()) return;

        // Top-level vertical split: workspace + 1-row status bar.
        const v_rows = zui.areas(2, frame.area, .vertical, .{ .fill, .{ .length = 1 } }, .{});
        const work_area = v_rows[0];
        const status_area = v_rows[1];

        // Activity bar (7 cols for 4x2 icon tiles or images, 5 when tighter; hidden in Zen Mode) + remaining split area.
        const act_w: u16 = if (self.zen_mode) 0 else if (work_area.width >= 80) 7 else if (work_area.width >= 20) 5 else if (work_area.width >= 8) 3 else 0;
        const h_cols = zui.areas(2, work_area, .horizontal, .{ .{ .length = act_w }, .fill }, .{});
        self.activity_area = h_cols[0];
        self.split_area = h_cols[1];

        self.activity_bar.render(self.activity_area, buf);

        const overlay = self.quick_open.is_open or self.palette.is_open or self.dialog_task != null or self.context_menu.is_open;
        const right_area = if (self.activity_bar.sidebar_open and self.split_area.width >= 44) blk: {
            const p = self.sidebar_split.panes(self.split_area);
            self.sidebar_area = p.first;
            const hover = if (overlay) null else self.divider_hover;
            self.sidebar_split.focused = (hover != null);
            self.sidebar_split.render(self.split_area, buf);
            if (hover) |row| {
                // The handle also shows in terminals that keep their own pointer.
                const y = std.math.clamp(row, p.divider.y, p.divider.bottom() -| 1);
                _ = buf.setCell(p.divider.x, y, "⇔", self.sidebar_split.focused_style);
            }
            self.renderSidebar(self.sidebar_area, buf);
            break :blk p.second;
        } else blk: {
            self.sidebar_area = .{};
            self.sidebar_body_area = .{};
            break :blk self.split_area;
        };

        self.main_split_area = right_area;
        if (self.panel_open and right_area.height >= 8) {
            if (self.output_panel.maximized) {
                self.tabs_area = .{};
                self.breadcrumbs_area = .{};
                self.find_area = .{};
                self.sticky_area = .{};
                self.editor_area = .{};
                self.minimap_area = .{};
                self.panel_area = right_area;
                self.renderBottomPanel(self.panel_area, buf);
            } else {
                const vp = self.panel_split.panes(self.main_split_area);
                const phover = if (overlay) null else self.panel_divider_hover;
                self.panel_split.focused = (phover != null);
                self.panel_split.render(self.main_split_area, buf);
                if (phover) |col| {
                    const x = std.math.clamp(col, vp.divider.x, vp.divider.right() -| 1);
                    _ = buf.setCell(x, vp.divider.y, "⇕", self.panel_split.focused_style);
                }
                self.panel_area = vp.second;
                self.renderEditorGroup(vp.first, buf, frame);
                self.renderBottomPanel(self.panel_area, buf);
            }
        } else {
            self.panel_area = .{};
            self.renderEditorGroup(right_area, buf, frame);
        }

        self.renderStatusBar(status_area, buf);
        self.toast.render(work_area, buf);

        // Overlays rendered last.
        if (self.quick_open.is_open) {
            self.quick_open.render(frame.area, buf);
        }
        if (self.palette.is_open) {
            self.palette.render(frame.area, buf);
            if (self.palette.cursorPosition(frame.area)) |pos| frame.setCursor(pos);
        }
        if (self.dialog_task) |task| {
            (zui.Clear{ .dim = true }).render(frame.area, buf);
            self.dialog_area = self.dialog.place(frame.area, 54);
            (zui.Clear{}).render(self.dialog_area, buf);
            self.dialog.render(self.dialog_area, buf);
            if (task == .new_file or task == .new_folder or task == .rename) {
                const field = self.dialog.bodyArea(self.dialog_area);
                self.dialog_input.style = Style.default.withUnderline();
                self.dialog_input.scrollToCursor(field.width);
                self.dialog_input.render(field, buf);
                frame.setCursor(self.dialog_input.cursorPosition(field));
            }
        }
        if (self.context_menu.is_open) {
            self.context_menu.render(frame.area, buf);
        }
        self.addActivityIcons(frame);
        frame.pointer = self.pointerShape();
    }

    fn pointerShape(self: *Model) zui.PointerShape {
        if (self.quick_open.is_open or self.palette.is_open or self.dialog_task != null or self.context_menu.is_open) return .default;
        if (!self.sidebar_area.isEmpty() and self.divider_hover != null) return .ew_resize;
        if (self.panel_open and !self.panel_area.isEmpty() and self.panel_divider_hover != null) return .ns_resize;
        const pos = self.mouse_pos orelse return .default;
        const selecting = if (self.editor_surface == .buffer) (if (self.activeBuffer()) |b| b.area.dragging else false) else false;
        if (self.sidebar_split.dragging or self.panel_split.dragging or selecting) return .default;
        if (!self.minimap_area.isEmpty() and (self.minimap.dragging or self.minimap_area.contains(pos))) return .pointer;
        if (!self.sticky_area.isEmpty() and self.sticky_area.contains(pos)) return .pointer;
        if (!self.tabs_area.isEmpty() and self.tabs_bar.closeTabAt(pos, self.tabs_area) != null) return .pointer;
        if (self.activity_bar.sidebar_open and self.sidebar_view == .explorer and !self.sidebar_area.isEmpty()) {
            const list_area = if (self.sidebar_body_area.isEmpty()) self.sidebar_area else self.sidebar_body_area;
            if (self.explorer.entryAt(pos, list_area) != null) return .pointer;
        }
        return .default;
    }

    fn addActivityIcons(self: *Model, frame: *zui.Frame) void {
        const set = self.icon_set orelse return;
        const bar = &self.activity_bar;
        for (set, 0..) |*states, i| {
            const area = bar.imageArea(i, self.activity_area) orelse continue;
            // Images are above all text, so leave out what an overlay covers.
            if (!isBlank(frame.buffer, area)) continue;
            const state: IconState = if (i != bar.active or !bar.sidebar_open)
                .inactive
            else if (bar.focused) .focused else .active;
            frame.addImage(.{ .width = icons.size, .height = icons.size, .rgba = &states[@intFromEnum(state)] }, area);
        }
    }

    fn isBlank(buf: *const Buffer, area: Rect) bool {
        for (area.y..area.bottom()) |y| for (area.x..area.right()) |x| {
            if (!std.mem.eql(u8, buf.getCell(@intCast(x), @intCast(y)).bytes(), " ")) return false;
        };
        return true;
    }

    fn renderSidebar(self: *Model, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        const is_focused = (self.focus == .sidebar);
        const hdr_h: u16 = if (area.height >= 4) 2 else 1;
        const parts = zui.areas(2, area, .vertical, .{ .{ .length = hdr_h }, .fill }, .{});
        const hdr_area = parts[0];
        const content_area = parts[1];

        const body_rect = if (content_area.width >= 6)
            Rect.init(content_area.x + 1, content_area.y, content_area.width - 2, content_area.height)
        else
            content_area;
        self.sidebar_body_area = body_rect;

        const title: []const u8 = switch (self.sidebar_view) {
            .explorer => "EXPLORER",
            .search => "SEARCH",
            .buffers => "OPEN EDITORS",
            .outline => "OUTLINE",
        };
        var count_buf: [16]u8 = undefined;
        const count_str: []const u8 = switch (self.sidebar_view) {
            .explorer => std.fmt.bufPrint(&count_buf, "{d}", .{self.explorer.visibleCount()}) catch "",
            .search => std.fmt.bufPrint(&count_buf, "{d}", .{self.search_results.count()}) catch "",
            .buffers => std.fmt.bufPrint(&count_buf, "{d}", .{self.buffers.items.len}) catch "",
            .outline => std.fmt.bufPrint(&count_buf, "{d}", .{self.outline.symbols.len}) catch "",
        };

        const title_st = if (is_focused)
            Style.default.withFg(.bright_cyan).withBold()
        else
            Style.default.withBold().withDim();
        const meta_st = if (is_focused)
            Style.default.withFg(.cyan)
        else
            Style.default.withDim();

        const padded_hdr = if (hdr_area.width >= 4)
            Rect.init(hdr_area.x + 1, hdr_area.y, hdr_area.width - 2, 1)
        else
            Rect.init(hdr_area.x, hdr_area.y, hdr_area.width, 1);

        var title_w = padded_hdr.width;
        const count_w: u16 = zui.text.width(count_str);
        if (count_w > 0 and padded_hdr.width > count_w + 5) {
            _ = buf.setString(padded_hdr.right() - count_w, padded_hdr.y, count_str, count_w, meta_st);
            title_w = padded_hdr.width - count_w - 1;
        }
        _ = buf.setString(padded_hdr.x, padded_hdr.y, title, title_w, title_st);

        if (hdr_h >= 2) {
            const rule_row = Rect.init(hdr_area.x, hdr_area.y + 1, hdr_area.width, 1);
            const rule_st = if (is_focused)
                Style.default.withFg(.bright_cyan).withBold()
            else
                Style.default.withDim();
            buf.fill(rule_row, if (is_focused) "━" else "─", rule_st);
        }

        switch (self.sidebar_view) {
            .explorer => self.explorer.render(self.sidebar_body_area, buf),
            .search => {
                const ws_h = @min(self.workspaceSearchHeight(), self.sidebar_body_area.height);
                const sparts = zui.areas(2, self.sidebar_body_area, .vertical, .{ .{ .length = ws_h }, .fill }, .{});
                self.search_input_area = sparts[0];
                self.search_list_area = sparts[1];
                self.workspace_search.match_count = self.search_results.count();
                self.workspace_search.file_count = self.search_files.items.len;
                self.workspace_search.render(self.search_input_area, buf);
                self.search_results.render(self.search_list_area, buf);
            },
            .buffers => self.buffers_view.render(self.sidebar_body_area, buf),
            .outline => {
                self.outline.follow(self.sidebar_body_area);
                self.outline.render(self.sidebar_body_area, buf);
            },
        }
    }

    fn renderEditorGroup(self: *Model, area: Rect, buf: *Buffer, frame: *zui.Frame) void {
        if (area.isEmpty()) return;

        const has_tabs = self.buffers.items.len > 0;
        const tabs_h: u16 = if (has_tabs) (if (area.height >= 4) 2 else 1) else 0;
        const is_buf_surface = (self.editor_surface == .buffer and self.activeBufferConst() != null);
        const find_h: u16 = if (is_buf_surface and self.find_open and area.height >= 6) (if (self.find_replace_mode) 2 else 1) else 0;
        const crumb_h: u16 = if (is_buf_surface and self.show_breadcrumbs and area.height >= 5) 1 else 0;

        const parts = zui.areas(4, area, .vertical, .{
            .{ .length = tabs_h },
            .{ .length = crumb_h },
            .{ .length = find_h },
            .fill,
        }, .{});
        self.tabs_area = parts[0];
        self.breadcrumbs_area = parts[1];
        self.find_area = parts[2];
        const body = parts[3];

        if (has_tabs) {
            self.tabs_bar.follow(self.tabs_area);
            self.tabs_bar.render(self.tabs_area, buf);
        }

        switch (self.editor_surface) {
            .settings => {
                self.sticky_area = .{};
                self.minimap_area = .{};
                self.editor_area = body;
                self.settings_editor.render(body, buf);
                return;
            },
            .keybindings => {
                self.sticky_area = .{};
                self.minimap_area = .{};
                self.editor_area = body;
                self.keybindings_editor.render(body, buf);
                return;
            },
            .buffer => {},
        }

        if (self.activeBuffer()) |doc| {
            // Breadcrumbs: workspace root + path segments + current symbol.
            if (!self.breadcrumbs_area.isEmpty()) {
                var crumbs_storage: [12][]const u8 = undefined;
                var n_crumbs: usize = 0;
                crumbs_storage[n_crumbs] = self.root_name;
                n_crumbs += 1;
                var segs = std.mem.splitScalar(u8, doc.path, '/');
                while (segs.next()) |seg| {
                    if (seg.len == 0 or n_crumbs >= crumbs_storage.len - 1) continue;
                    crumbs_storage[n_crumbs] = seg;
                    n_crumbs += 1;
                }
                if (self.outline.current()) |sym_idx| {
                    if (sym_idx < doc.symbols.items.len and n_crumbs < crumbs_storage.len) {
                        crumbs_storage[n_crumbs] = doc.symbols.items[sym_idx].name;
                        n_crumbs += 1;
                    }
                }
                const crumbs: zui.Breadcrumbs = .{
                    .items = crumbs_storage[0..n_crumbs],
                    .open = "",
                    .close = " › ",
                    .gap = 0,
                    .ellipsis = "…",
                };
                crumbs.render(self.breadcrumbs_area, buf);
            }

            if (self.find_open and !self.find_area.isEmpty()) {
                self.find_bar.render(self.find_area, buf);
                if (self.find_bar.cursorPosition(self.find_area)) |pos| frame.setCursor(pos);
            }

            const minimap_w: u16 = if (self.show_minimap and body.width >= 42) 8 else 0;
            const ed_cols = zui.areas(2, body, .horizontal, .{ .fill, .{ .length = minimap_w } }, .{});
            const editor_col = ed_cols[0];
            self.minimap_area = ed_cols[1];

            if (self.need_fit) {
                doc.area.fit(editor_col);
            }
            self.sticky_context.content = doc.area.text();
            self.sticky_context.line = doc.area.scroll;
            self.sticky_context.language = doc.lang.syntax;
            self.sticky_context.line_numbers = doc.area.line_numbers;
            self.sticky_context.tab_width = doc.area.tab_width;
            const sticky_h: u16 = if (self.show_sticky_scroll and editor_col.height > 6) self.sticky_context.height() else 0;
            const ed_rows = zui.areas(2, editor_col, .vertical, .{ .{ .length = sticky_h }, .fill }, .{});
            self.sticky_area = ed_rows[0];
            self.editor_area = ed_rows[1];

            if (self.need_fit) {
                if (sticky_h > 0) doc.area.fit(self.editor_area);
                self.need_fit = false;
            }
            if (!self.sticky_area.isEmpty()) {
                self.sticky_context.render(self.sticky_area, buf);
            }

            const ed = self.activeCodeEditor().?;
            ed.render(self.editor_area, buf);
            if (ed.cursorPosition(self.editor_area)) |pos| frame.setCursor(pos);

            if (!self.minimap_area.isEmpty()) {
                self.minimap.content = doc.area.text();
                self.minimap.top = doc.area.scroll;
                self.minimap.visible = self.editor_area.height;
                self.minimap.marks = self.minimap_marks.items;
                self.minimap.render(self.minimap_area, buf);
            }
        } else {
            self.sticky_area = .{};
            self.editor_area = body;
            self.minimap_area = .{};
            self.welcome_page.render(body, buf);
        }
    }

    fn renderBottomPanel(self: *Model, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        const active_tab: PanelTab = @enumFromInt(@min(self.output_panel.active_tab, 2));
        if (active_tab == .output) {
            self.output_panel.lines = self.output_lines.items;
            self.output_panel.empty_text = "No output";
            self.output_panel.render(area, buf);
        } else {
            self.output_panel.lines = &.{};
            self.output_panel.empty_text = "";
            self.output_panel.render(area, buf);
            const body = self.output_panel.contentArea(area);
            switch (active_tab) {
                .problems => self.diagnostics_list.render(body, buf),
                .todos => self.todo_scanner.render(body, buf),
                .output => {},
            }
        }
    }

    fn renderStatusBar(self: *const Model, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        var dirty_buf: [24]u8 = undefined;
        var diag_buf: [32]u8 = undefined;
        var pos_buf: [32]u8 = undefined;
        var file_buf: [96]u8 = undefined;

        const dirty_n = self.dirtyBufferCount();
        const dirty_txt = if (dirty_n > 0)
            std.fmt.bufPrint(&dirty_buf, "● {d} unsaved", .{dirty_n}) catch ""
        else
            "clean";

        const focus_label: []const u8 = switch (self.focus) {
            .sidebar => switch (self.sidebar_view) {
                .explorer => "TREE",
                .search => "SEARCH",
                .buffers => "BUFFERS",
                .outline => "OUTLINE",
            },
            .editor => switch (self.editor_surface) {
                .buffer => "EDITOR",
                .settings => "SETTINGS",
                .keybindings => "KEYBINDINGS",
            },
            .find_bar => "FIND",
            .activity_bar => "BAR",
            .tabs => "TABS",
            .panel => switch (@as(PanelTab, @enumFromInt(@min(self.output_panel.active_tab, 2)))) {
                .problems => "PANEL:PROBLEMS",
                .todos => "PANEL:TODOS",
                .output => "PANEL:OUTPUT",
            },
        };

        const err_n = self.diagnostics_list.count(.@"error");
        const warn_n = self.diagnostics_list.count(.warning);
        const diag_txt = std.fmt.bufPrint(&diag_buf, "✗ {d} ▲ {d}", .{ err_n, warn_n }) catch "";

        var left_segs: [5]zui.StatusSegment = undefined;
        var left_n: usize = 0;
        left_segs[left_n] = .{ .content = .{ .text = self.root_name }, .style = Style.default.withFg(.black).withBg(.cyan).withBold(), .priority = 250 };
        left_n += 1;
        left_segs[left_n] = .{ .content = .{ .text = focus_label }, .style = focused_style, .priority = 210 };
        left_n += 1;
        left_segs[left_n] = .{ .content = .{ .text = dirty_txt }, .style = if (dirty_n > 0) Style.default.withFg(.yellow).withBold() else .{}, .priority = 195 };
        left_n += 1;
        left_segs[left_n] = .{
            .content = .{ .text = diag_txt },
            .style = if (err_n > 0) Style.default.withFg(.red).withBold() else if (warn_n > 0) Style.default.withFg(.yellow) else Style.default.withDim(),
            .priority = if (err_n + warn_n > 0) 185 else 135,
        };
        left_n += 1;
        if (self.status_note_len > 0) {
            left_segs[left_n] = .{ .content = .{ .text = self.status_note[0..self.status_note_len] }, .priority = 40 };
            left_n += 1;
        }

        var center_segs: [1]zui.StatusSegment = undefined;
        var center_n: usize = 0;
        var right_segs: [7]zui.StatusSegment = undefined;
        var right_n: usize = 0;

        if (self.editor_surface == .buffer) {
            if (self.activeBufferConst()) |doc| {
                const rc = doc.area.cursorRowCol();
                const pos_str = std.fmt.bufPrint(&pos_buf, "Ln {d}, Col {d}", .{ rc.row + 1, rc.col + 1 }) catch "";
                const file_str = std.fmt.bufPrint(&file_buf, "{s}{s}", .{ doc.path, if (doc.isDirty()) " ●" else "" }) catch doc.path;
                center_segs[0] = .{ .content = .{ .text = file_str }, .priority = 90 };
                center_n = 1;

                right_segs[right_n] = .{ .content = .{ .text = pos_str }, .priority = 220 };
                right_n += 1;
                right_segs[right_n] = .{ .content = .{ .text = "UTF-8" }, .priority = 50 };
                right_n += 1;
                right_segs[right_n] = .{ .content = .{ .text = doc.lang.name }, .priority = 160 };
                right_n += 1;
            }
        }
        right_segs[right_n] = .{ .content = .{ .text = "^Alt+Arrows Tiles" }, .priority = 155 };
        right_n += 1;
        right_segs[right_n] = .{ .content = .{ .text = "F6 Tree⇄Edit" }, .priority = 150 };
        right_n += 1;
        right_segs[right_n] = .{ .content = .{ .text = "^P Open  ^J Panel  ^Q Quit" }, .priority = 80 };
        right_n += 1;
        right_segs[right_n] = .{ .content = .{ .text = "F1 Cmds" }, .priority = 70 };
        right_n += 1;

        const bar: zui.StatusBar = .{
            .left = left_segs[0..left_n],
            .center = center_segs[0..center_n],
            .right = right_segs[0..right_n],
            .separator = "│",
        };
        bar.render(area, buf);
    }
};

const Buffer = zui.Buffer;

pub fn main(init: std.process.Init) !void {
    // In debug builds `init.gpa` records a stack trace for every allocation,
    // which makes search and scanning the folder slow. The tests find leaks.
    const allocator = std.heap.smp_allocator;
    const args = try init.minimal.args.toSlice(init.arena.allocator());

    var start_path: []const u8 = ".";
    var screenshot_name: ?[]const u8 = null;
    var i: usize = 1;
    while (i < args.len) : (i += 1) {
        if (std.mem.eql(u8, args[i], "--screenshot")) {
            screenshot_name = if (i + 1 < args.len) args[i + 1] else "editor";
            break;
        } else {
            start_path = args[i];
        }
    }

    if (screenshot_name) |shot| {
        return screenshot(allocator, init.io, start_path, shot);
    }

    var model = try Model.init(allocator, init.io, start_path);
    defer model.deinit();
    if (zui.PixelImage.supported(init.environ_map)) try model.useImages();

    try zui.run(Model, &model, .{
        .allocator = allocator,
        .io = init.io,
        .mouse = true,
        .mouse_motion = true,
        .paste = true,
        .colors = .detect(init.environ_map),
    });
}

fn screenshot(allocator: std.mem.Allocator, io: std.Io, start_path: []const u8, shot: []const u8) !void {
    var model = try Model.init(allocator, io, start_path);
    defer model.deinit();

    if (std.mem.eql(u8, shot, "search")) {
        _ = model.executeCommand(@intFromEnum(CommandId.view_search));
        model.setWorkspaceQuery("Model");
        try model.runWorkspaceSearch();
    } else if (std.mem.eql(u8, shot, "outline")) {
        _ = model.executeCommand(@intFromEnum(CommandId.view_outline));
    } else if (std.mem.eql(u8, shot, "buffers")) {
        _ = model.executeCommand(@intFromEnum(CommandId.view_buffers));
    } else if (std.mem.eql(u8, shot, "find")) {
        _ = model.executeCommand(@intFromEnum(CommandId.replace));
        try model.find_query.setText("pub");
        model.runInFileSearch(0, false);
    } else if (std.mem.eql(u8, shot, "quick_open")) {
        model.openQuickOpen("");
    } else if (std.mem.eql(u8, shot, "palette")) {
        model.palette.open();
    } else if (std.mem.eql(u8, shot, "welcome")) {
        while (model.buffers.items.len > 0) model.forceCloseTab(0);
    } else if (std.mem.eql(u8, shot, "settings")) {
        _ = model.executeCommand(@intFromEnum(CommandId.open_settings));
    } else if (std.mem.eql(u8, shot, "keybindings")) {
        _ = model.executeCommand(@intFromEnum(CommandId.open_keybindings));
    } else if (std.mem.eql(u8, shot, "panel")) {
        _ = model.executeCommand(@intFromEnum(CommandId.view_problems));
    } else if (std.mem.eql(u8, shot, "unsaved")) {
        if (model.activeBuffer()) |b| {
            try b.area.paste("// modified\n");
            try model.syncTabAndBufferMeta();
            model.requestCloseTab(model.active_buffer);
        }
    }

    var buffer = try zui.Buffer.init(allocator, Rect.init(0, 0, 100, 28));
    defer buffer.deinit();
    var frame: zui.Frame = .{ .buffer = &buffer, .area = buffer.area };
    model.view(&frame);

    const art = try zui.testing.dump(allocator, &buffer);
    defer allocator.free(art);
    var out_buf: [16 * 1024]u8 = undefined;
    var stdout: std.Io.File.Writer = .init(.stdout(), io, &out_buf);
    try stdout.interface.print("{s}\n", .{art});
    try stdout.interface.flush();
}

// ---------------------------------------------------------------------
// Tests: driven with zui.testing.Harness against real temporary files.
// ---------------------------------------------------------------------

const testing = std.testing;
const Harness = zui.testing.Harness(Model);

fn setupTempWorkspace(io: std.Io) !struct { tmp: std.testing.TmpDir, path_buf: [max_path]u8, path_len: usize } {
    var tmp = testing.tmpDir(.{ .iterate = true });
    errdefer tmp.cleanup();
    try tmp.dir.createDir(io, "src", .default_dir);
    try tmp.dir.writeFile(io, .{ .sub_path = "README.md", .data = "# Demo Project\n\nWelcome to the editor.\n" });
    try tmp.dir.writeFile(io, .{ .sub_path = "src/main.zig", .data = "const std = @import(\"std\");\n\npub fn main() void {\n    const count: usize = 42;\n    _ = count;\n}\n" });
    try tmp.dir.writeFile(io, .{ .sub_path = "src/util.zig", .data = "pub fn add(a: i32, b: i32) i32 {\n    return a + b;\n}\n" });

    var path_buf: [max_path]u8 = undefined;
    const len = try tmp.dir.realPath(io, &path_buf);
    return .{ .tmp = tmp, .path_buf = path_buf, .path_len = len };
}

test "workbench loads workspace, edits and saves file" {
    const io = testing.io;
    var ws = try setupTempWorkspace(io);
    defer ws.tmp.cleanup();

    var model = try Model.init(testing.allocator, io, ws.path_buf[0..ws.path_len]);
    defer model.deinit();

    var h = try Harness.init(testing.allocator, &model, 96, 26);
    defer h.deinit();

    try h.expectVisible("EXPLORER");
    try h.expectVisible("main.zig");
    try h.expectVisible("pub fn main");
    try h.expectVisible("clean");

    // Edit text in active buffer -> dirty marker appears.
    try h.send("// top comment\n");
    try h.expectVisible("1 unsaved");
    try testing.expect(model.activeBuffer().?.isDirty());

    // Ctrl+S saves back to disk.
    _ = h.pressWith(.{ .char = 's' }, .{ .ctrl = true });
    try testing.expect(!model.activeBuffer().?.isDirty());
    try h.expectVisible("Saved");

    var verify_buf: [512]u8 = undefined;
    const saved = try ws.tmp.dir.readFile(io, model.activeBuffer().?.path, &verify_buf);
    try testing.expect(std.mem.startsWith(u8, saved, "// top comment\n"));
}

test "quick open, go to line, and command palette work" {
    const io = testing.io;
    var ws = try setupTempWorkspace(io);
    defer ws.tmp.cleanup();

    var model = try Model.init(testing.allocator, io, ws.path_buf[0..ws.path_len]);
    defer model.deinit();

    var h = try Harness.init(testing.allocator, &model, 96, 26);
    defer h.deinit();

    // Ctrl+P opens QuickOpen; filter for util.zig and open it.
    _ = h.pressWith(.{ .char = 'p' }, .{ .ctrl = true });
    try h.expectVisible("FILE");
    try h.send("util");
    _ = h.press(.enter);
    try testing.expectEqualStrings("src/util.zig", model.activeBuffer().?.path);
    try h.expectVisible("return a + b");

    // Ctrl+G opens Go to Line mode.
    _ = h.pressWith(.{ .char = 'g' }, .{ .ctrl = true });
    try h.expectVisible("LINE");
    try h.send("2");
    _ = h.press(.enter);
    try testing.expectEqual(@as(u16, 1), model.activeBuffer().?.area.cursorRowCol().row);

    // F1 opens CommandPalette; toggle minimap.
    const before_map = model.show_minimap;
    _ = h.press(.{ .f = 1 });
    try h.send("minimap");
    _ = h.press(.enter);
    try testing.expectEqual(!before_map, model.show_minimap);
}

test "find and replace modifies buffer and supports undo" {
    const io = testing.io;
    var ws = try setupTempWorkspace(io);
    defer ws.tmp.cleanup();

    var model = try Model.init(testing.allocator, io, ws.path_buf[0..ws.path_len]);
    defer model.deinit();

    var h = try Harness.init(testing.allocator, &model, 96, 26);
    defer h.deinit();

    try model.openFile("src/util.zig", false);
    _ = h.pressWith(.{ .char = 'h' }, .{ .ctrl = true });
    try h.expectVisible("Replace");
    try h.send("i32");
    _ = h.press(.tab);
    try h.send("i64");
    _ = h.pressWith(.{ .code = .enter }.code, .{ .alt = true });
    try testing.expect(std.mem.indexOf(u8, model.activeBuffer().?.area.text(), "i64") != null);

    // Escape closes find bar and returns focus to editor.
    _ = h.press(.escape);
    try testing.expect(!model.find_open);
    try testing.expectEqual(FocusZone.editor, model.focus);
}

test "workspace search, outline, and unsaved close dialog" {
    const io = testing.io;
    var ws = try setupTempWorkspace(io);
    defer ws.tmp.cleanup();

    var model = try Model.init(testing.allocator, io, ws.path_buf[0..ws.path_len]);
    defer model.deinit();

    var h = try Harness.init(testing.allocator, &model, 100, 28);
    defer h.deinit();

    // Workspace search via Ctrl+Shift+F.
    _ = h.pressWith(.{ .char = 'f' }, .{ .ctrl = true, .shift = true });
    try h.expectVisible("SEARCH");
    try h.send("add");
    _ = h.press(.enter);
    try h.expectVisible("src/util.zig");

    // One hit for each line, with its number and where the match is.
    model.setWorkspaceQuery("COUNT");
    try model.runWorkspaceSearch();
    try testing.expectEqual(@as(usize, 1), model.search_files.items.len);
    const hits = model.search_files.items[0].items;
    try testing.expectEqual(@as(usize, 2), hits.len);
    try testing.expectEqual(@as(usize, 4), hits[0].line);
    try testing.expectEqualStrings("    const count: usize = 42;", hits[0].text);
    try testing.expectEqual(@as(usize, 5), hits[1].line);
    try testing.expectEqualStrings("count", hits[1].text[hits[1].start..hits[1].end]);

    // Outline view shows symbols.
    _ = model.executeCommand(@intFromEnum(CommandId.view_outline));
    try h.expectVisible("OUTLINE");

    // Unsaved changes dialog blocks accidental close until Discard/Save.
    try model.openFile("README.md", false);
    try h.send("draft ");
    _ = h.pressWith(.{ .char = 'w' }, .{ .ctrl = true });
    try h.expectVisible("Unsaved Changes");
    _ = h.press(.right); // Discard
    _ = h.press(.enter);
    try testing.expect(model.dialog_task == null);
}

test "file explorer creates and deletes files and survives tiny terminals" {
    const io = testing.io;
    var ws = try setupTempWorkspace(io);
    defer ws.tmp.cleanup();

    var model = try Model.init(testing.allocator, io, ws.path_buf[0..ws.path_len]);
    defer model.deinit();

    var h = try Harness.init(testing.allocator, &model, 96, 26);
    defer h.deinit();

    // Create a new file via Command Palette -> New File.
    _ = model.executeCommand(@intFromEnum(CommandId.new_file));
    try h.expectVisible("New File");
    try h.send("notes.txt");
    _ = h.press(.enter);
    try h.expectVisible("notes.txt");

    // Tiny terminal sizes must not panic or overflow.
    _ = try h.resize(12, 6);
    h.render();
    _ = try h.resize(1, 1);
    h.render();
}

test "focus switches cleanly between file tree and editor" {
    const io = testing.io;
    var ws = try setupTempWorkspace(io);
    defer ws.tmp.cleanup();

    var model = try Model.init(testing.allocator, io, ws.path_buf[0..ws.path_len]);
    defer model.deinit();

    var h = try Harness.init(testing.allocator, &model, 96, 26);
    defer h.deinit();

    try testing.expectEqual(FocusZone.editor, model.focus);
    try h.expectVisible("EDITOR");

    // F6 toggles directly between editor and file tree.
    _ = h.press(.{ .f = 6 });
    try testing.expectEqual(FocusZone.sidebar, model.focus);
    try h.expectVisible("TREE");

    _ = h.press(.{ .f = 6 });
    try testing.expectEqual(FocusZone.editor, model.focus);

    // Tab from tree jumps to editor; Esc from clean editor jumps to tree and back.
    _ = h.press(.{ .f = 6 });
    try testing.expectEqual(FocusZone.sidebar, model.focus);
    _ = h.press(.tab);
    try testing.expectEqual(FocusZone.editor, model.focus);

    _ = h.press(.escape);
    try testing.expectEqual(FocusZone.sidebar, model.focus);
    _ = h.press(.escape);
    try testing.expectEqual(FocusZone.editor, model.focus);

    // Alt+1 opens/focuses explorer even when sidebar was closed; Alt+2 focuses editor.
    _ = h.pressWith(.{ .char = 'b' }, .{ .ctrl = true });
    try testing.expect(!model.activity_bar.sidebar_open);
    _ = h.pressWith(.{ .char = '1' }, .{ .alt = true });
    try testing.expect(model.activity_bar.sidebar_open);
    try testing.expectEqual(FocusZone.sidebar, model.focus);
    _ = h.pressWith(.{ .char = '2' }, .{ .alt = true });
    try testing.expectEqual(FocusZone.editor, model.focus);

    // Shift+F6 cycles through activity_bar -> sidebar -> tabs -> editor.
    _ = h.pressWith(.{ .f = 6 }, .{ .shift = true });
    try testing.expectEqual(FocusZone.activity_bar, model.focus);
    _ = h.pressWith(.{ .f = 6 }, .{ .shift = true });
    try testing.expectEqual(FocusZone.sidebar, model.focus);
    _ = h.pressWith(.{ .f = 6 }, .{ .shift = true });
    try testing.expectEqual(FocusZone.tabs, model.focus);
    _ = h.pressWith(.{ .f = 6 }, .{ .shift = true });
    try testing.expectEqual(FocusZone.editor, model.focus);
}

test "focus moves from tile to tile with the arrows" {
    const io = testing.io;
    var ws = try setupTempWorkspace(io);
    defer ws.tmp.cleanup();

    var model = try Model.init(testing.allocator, io, ws.path_buf[0..ws.path_len]);
    defer model.deinit();
    try model.openFile("src/main.zig", false);
    try model.openFile("src/util.zig", false);

    var h = try Harness.init(testing.allocator, &model, 120, 26);
    defer h.deinit();
    h.render();

    const Step = struct { zui.Key.Code, FocusZone };
    const chord: zui.Key.Mods = .{ .ctrl = true, .alt = true };

    // Ctrl+Alt+arrows, from anywhere. At the outer edge the focus stays.
    for ([_]Step{
        .{ .up, .tabs },
        .{ .up, .tabs },
        .{ .down, .editor },
        .{ .left, .sidebar },
        .{ .left, .activity_bar },
        .{ .left, .activity_bar },
        .{ .right, .sidebar },
        .{ .right, .editor },
        .{ .right, .editor },
    }) |step| {
        _ = h.pressWith(step[0], chord);
        try testing.expectEqual(step[1], model.focus);
    }

    // The same chord as a terminal sends it.
    try h.send("\x1b[1;7D");
    try testing.expectEqual(FocusZone.sidebar, model.focus);
    try h.send("\x1b[1;7C");
    try testing.expectEqual(FocusZone.editor, model.focus);

    // An open find bar lies between the tabs and the editor.
    _ = h.pressWith(.{ .char = 'f' }, .{ .ctrl = true });
    h.render();
    for ([_]Step{ .{ .down, .editor }, .{ .up, .find_bar }, .{ .up, .tabs }, .{ .down, .find_bar } }) |step| {
        _ = h.pressWith(step[0], chord);
        try testing.expectEqual(step[1], model.focus);
    }
    _ = h.press(.escape);

    // A closed side bar is skipped.
    _ = h.pressWith(.{ .char = 'b' }, .{ .ctrl = true });
    h.render();
    _ = h.pressWith(.left, chord);
    try testing.expectEqual(FocusZone.activity_bar, model.focus);
    try h.expectVisible("BAR");
    _ = h.pressWith(.right, chord);
    try testing.expectEqual(FocusZone.editor, model.focus);
    _ = h.pressWith(.{ .char = 'b' }, .{ .ctrl = true });
    h.render();

    // Plain arrows select tabs, and leave the row at its edges.
    _ = h.pressWith(.up, chord);
    try h.expectVisible("TABS");
    const last = model.active_buffer;
    try testing.expect(last > 0);
    for (0..last) |_| _ = h.press(.left);
    try testing.expectEqual(@as(usize, 0), model.active_buffer);
    try testing.expectEqual(FocusZone.tabs, model.focus);
    _ = h.press(.left);
    try testing.expectEqual(FocusZone.sidebar, model.focus);

    // Left folds the folder first, then goes on to the activity bar.
    model.explorer.selected = 0;
    _ = h.press(.left);
    try testing.expectEqual(FocusZone.sidebar, model.focus);
    _ = h.press(.left);
    try testing.expectEqual(FocusZone.activity_bar, model.focus);

    // Walking the bar shows each view but keeps the focus; the last item,
    // Commands, does not open on the way. Enter goes into the view.
    for ([_]SidebarView{ .search, .buffers, .outline, .outline }) |want| {
        _ = h.press(.down);
        try testing.expectEqual(want, model.sidebar_view);
        try testing.expectEqual(FocusZone.activity_bar, model.focus);
    }
    try testing.expect(!model.palette.is_open);
    _ = h.press(.enter);
    try testing.expectEqual(FocusZone.sidebar, model.focus);
    _ = h.press(.right);
    try testing.expectEqual(FocusZone.editor, model.focus);

    // Plain arrows never leave the editor, and closing the last tab from the
    // tab row gives the focus back to it.
    _ = h.press(.up);
    _ = h.press(.left);
    try testing.expectEqual(FocusZone.editor, model.focus);
    _ = h.pressWith(.up, chord);
    while (model.buffers.items.len > 0) _ = h.press(.delete);
    try testing.expectEqual(FocusZone.editor, model.focus);
}

test "mouse navigation handles tree clicks, wheel scroll, tabs, and editor drag" {
    const io = testing.io;
    var ws = try setupTempWorkspace(io);
    defer ws.tmp.cleanup();

    // Add a multi-line file so both explorer and editor can scroll.
    var long_buf: std.ArrayList(u8) = .empty;
    defer long_buf.deinit(testing.allocator);
    for (0..40) |line_i| {
        var row_tmp: [48]u8 = undefined;
        const line = try std.fmt.bufPrint(&row_tmp, "pub const item_{d}: usize = {d};\n", .{ line_i, line_i });
        try long_buf.appendSlice(testing.allocator, line);
    }
    try ws.tmp.dir.writeFile(io, .{ .sub_path = "src/long.zig", .data = long_buf.items });

    var model = try Model.init(testing.allocator, io, ws.path_buf[0..ws.path_len]);
    defer model.deinit();

    var h = try Harness.init(testing.allocator, &model, 96, 20);
    defer h.deinit();
    h.render();

    const tree_x = model.sidebar_body_area.x + 2;
    const tree_y = model.sidebar_body_area.y;
    // Rows in temp workspace: 0=src, 1=long.zig, 2=main.zig, 3=util.zig, 4=README.md.
    try testing.expectEqual(@as(usize, 5), model.explorer.visibleCount());

    // Single-click opens util.zig in preview mode while keeping tree focus.
    _ = h.click(tree_x, tree_y + 3);
    try testing.expectEqualStrings("src/util.zig", model.activeBuffer().?.path);
    try testing.expect(model.activeBuffer().?.preview);
    try testing.expectEqual(FocusZone.sidebar, model.focus);

    // Double-click opens long.zig permanently and focuses the editor.
    _ = h.doubleClick(tree_x, tree_y + 1);
    try testing.expectEqualStrings("src/long.zig", model.activeBuffer().?.path);
    try testing.expect(!model.activeBuffer().?.preview);
    try testing.expectEqual(FocusZone.editor, model.focus);

    // Clicking the src directory row toggles it collapsed and expanded.
    _ = h.click(tree_x, tree_y);
    try testing.expectEqual(@as(usize, 2), model.explorer.visibleCount());
    try testing.expectEqual(FocusZone.sidebar, model.focus);
    _ = h.click(tree_x, tree_y);
    try testing.expectEqual(@as(usize, 5), model.explorer.visibleCount());

    // Wheel scrolling the editor does not steal focus from the sidebar.
    const ed_x = model.editor_area.x + 6;
    const ed_y = model.editor_area.y + 2;
    _ = h.sendMouse(.{ .col = ed_x, .row = ed_y, .button = .none, .action = .scroll_down });
    try testing.expectEqual(FocusZone.sidebar, model.focus);
    try testing.expect(model.activeBuffer().?.area.scroll > 0);

    // Clicking the first tab switches back to src/main.zig and focuses the editor.
    _ = h.click(model.tabs_area.x + 2, model.tabs_area.y);
    try testing.expectEqualStrings("src/main.zig", model.activeBuffer().?.path);
    try testing.expectEqual(FocusZone.editor, model.focus);

    // Press + drag outside editor_area + release selects text cleanly.
    _ = h.sendMouse(.{ .col = ed_x + 4, .row = model.editor_area.y, .button = .left, .action = .press });
    try testing.expect(model.activeBuffer().?.area.dragging);
    _ = h.sendMouse(.{ .col = tree_x, .row = model.editor_area.y + 2, .button = .left, .action = .drag });
    try testing.expect(model.activeBuffer().?.area.anchor != null);
    _ = h.sendMouse(.{ .col = tree_x, .row = model.editor_area.y + 2, .button = .left, .action = .release });
    try testing.expect(!model.activeBuffer().?.area.dragging);
}

test "hovering the sidebar divider shows a drag handle" {
    const io = testing.io;
    var ws = try setupTempWorkspace(io);
    defer ws.tmp.cleanup();

    var model = try Model.init(testing.allocator, io, ws.path_buf[0..ws.path_len]);
    defer model.deinit();

    var h = try Harness.init(testing.allocator, &model, 96, 20);
    defer h.deinit();
    try h.expectNotVisible("⇔");

    const x = model.sidebar_area.right();
    _ = h.sendMouse(.{ .col = x, .row = 5, .button = .none, .action = .move });
    try h.expectVisible("⇔");
    try testing.expectEqual(zui.PointerShape.ew_resize, h.pointer);
    try testing.expectEqual(FocusZone.editor, model.focus);

    // It stays for the whole drag, even where the divider cannot follow.
    _ = h.sendMouse(.{ .col = x, .row = 5, .button = .left, .action = .press });
    _ = h.sendMouse(.{ .col = 2, .row = 8, .button = .left, .action = .drag });
    try h.expectVisible("⇔");
    try testing.expectEqual(zui.PointerShape.ew_resize, h.pointer);
    try testing.expect(model.sidebar_area.right() < x);

    _ = h.sendMouse(.{ .col = 2, .row = 8, .button = .left, .action = .release });
    try h.expectNotVisible("⇔");
    try testing.expectEqual(zui.PointerShape.default, h.pointer);
}

test "hovering the minimap shows a hand" {
    const io = testing.io;
    var ws = try setupTempWorkspace(io);
    defer ws.tmp.cleanup();

    var model = try Model.init(testing.allocator, io, ws.path_buf[0..ws.path_len]);
    defer model.deinit();
    try model.openFile("src/main.zig", false);

    var h = try Harness.init(testing.allocator, &model, 96, 20);
    defer h.deinit();
    h.render();
    const map = model.minimap_area;
    try testing.expect(!map.isEmpty());
    try testing.expectEqual(zui.PointerShape.default, h.pointer);

    _ = h.sendMouse(.{ .col = map.x + 2, .row = map.y + 1, .button = .none, .action = .move });
    h.render();
    try testing.expectEqual(zui.PointerShape.pointer, h.pointer);

    // Not below an overlay, nor once the minimap is hidden.
    _ = h.press(.{ .f = 1 });
    h.render();
    try testing.expectEqual(zui.PointerShape.default, h.pointer);
    _ = h.press(.escape);
    h.render();
    try testing.expectEqual(zui.PointerShape.pointer, h.pointer);
    _ = h.pressWith(.{ .char = 'm' }, .{ .alt = true });
    h.render();
    try testing.expectEqual(zui.PointerShape.default, h.pointer);
    _ = h.pressWith(.{ .char = 'm' }, .{ .alt = true });

    // Selecting text across it keeps the normal pointer.
    const ed = model.editor_area;
    _ = h.sendMouse(.{ .col = ed.x + 8, .row = ed.y, .button = .left, .action = .press });
    _ = h.sendMouse(.{ .col = map.x + 2, .row = map.y + 1, .button = .left, .action = .drag });
    h.render();
    try testing.expectEqual(zui.PointerShape.default, h.pointer);
    _ = h.sendMouse(.{ .col = map.x + 2, .row = map.y + 1, .button = .left, .action = .release });
    h.render();
    try testing.expectEqual(zui.PointerShape.pointer, h.pointer);

    _ = h.sendMouse(.{ .col = ed.x + 8, .row = ed.y, .button = .none, .action = .move });
    h.render();
    try testing.expectEqual(zui.PointerShape.default, h.pointer);
}

test "the active tab stays in view when the tabs overflow" {
    const io = testing.io;
    var ws = try setupTempWorkspace(io);
    defer ws.tmp.cleanup();

    var model = try Model.init(testing.allocator, io, ws.path_buf[0..ws.path_len]);
    defer model.deinit();
    for ([_][]const u8{ "first.txt", "second.txt", "third.txt", "fourth.txt", "fifth.txt", "last.txt" }) |name| {
        try ws.tmp.dir.writeFile(io, .{ .sub_path = name, .data = "x\n" });
        try model.openFile(name, false);
    }

    // The side bar is closed, so names only show in the tabs.
    var h = try Harness.init(testing.allocator, &model, 60, 20);
    defer h.deinit();
    _ = h.pressWith(.{ .char = 'b' }, .{ .ctrl = true });
    try h.expectVisible("last.txt ×");

    _ = h.pressWith(.page_down, .{ .ctrl = true });
    try testing.expectEqual(@as(usize, 0), model.active_buffer);
    try h.expectNotVisible("last.txt ×");

    // By keyboard along the tab row.
    _ = h.pressWith(.up, .{ .ctrl = true, .alt = true });
    try testing.expectEqual(FocusZone.tabs, model.focus);
    for (1..model.buffers.items.len) |_| _ = h.press(.right);
    try testing.expectEqualStrings("last.txt", model.activeBuffer().?.path);
    try h.expectVisible("last.txt ×");
}

test "activity bar shows an image for every item" {
    var tmp = testing.tmpDir(.{});
    defer tmp.cleanup();
    var path_buf: [max_path]u8 = undefined;
    const path = path_buf[0..try tmp.dir.realPath(testing.io, &path_buf)];
    var model = try Model.init(testing.allocator, testing.io, path);
    defer model.deinit();
    try model.useImages();

    var buf = try Buffer.init(testing.allocator, .init(0, 0, 100, 40));
    defer buf.deinit();
    var frame: zui.Frame = .{ .buffer = &buf, .area = buf.area };
    model.view(&frame);
    try testing.expectEqual(activity_icons.len, frame.images.len);
    try testing.expectEqual(Rect.init(1, 0, 4, 2), frame.images.items[0].area);
}

test "running repeated workspace searches does not read freed results" {
    const io = testing.io;
    var ws = try setupTempWorkspace(io);
    defer ws.tmp.cleanup();

    var model = try Model.init(testing.allocator, io, ws.path_buf[0..ws.path_len]);
    defer model.deinit();

    var h = try Harness.init(testing.allocator, &model, 100, 28);
    defer h.deinit();

    // First workspace search
    _ = h.pressWith(.{ .char = 'f' }, .{ .ctrl = true, .shift = true });
    h.render();
    try h.send("pub fn");
    _ = h.press(.enter);
    h.render();
    try testing.expect(model.search_results.count() > 0);

    // Second workspace search via clicking input, editing, pressing enter
    _ = h.click(model.search_input_area.x + 1, model.search_input_area.y);
    _ = h.press(.end);
    for (0..6) |_| _ = h.press(.backspace);
    try h.send("count");
    _ = h.press(.enter);
    h.render();
    try testing.expect(model.search_results.count() > 0);

    // Clearing the query and searching resets cleanly
    _ = h.pressWith(.{ .char = 'f' }, .{ .ctrl = true, .shift = true });
    h.render();
    for (0..5) |_| _ = h.press(.backspace);
    _ = h.press(.enter);
    h.render();
    try testing.expectEqual(@as(usize, 0), model.search_results.count());
}

test "hovering explorer entries and tab close buttons shows a hand" {
    const io = testing.io;
    var ws = try setupTempWorkspace(io);
    defer ws.tmp.cleanup();

    var model = try Model.init(testing.allocator, io, ws.path_buf[0..ws.path_len]);
    defer model.deinit();
    try model.openFile("src/main.zig", false);

    var h = try Harness.init(testing.allocator, &model, 96, 20);
    defer h.deinit();
    h.render();

    // Explorer entry row shows a hand; header and empty rows below do not.
    const list_area = model.sidebar_body_area;
    try testing.expect(!list_area.isEmpty());
    _ = h.sendMouse(.{ .col = list_area.x + 2, .row = list_area.y, .button = .none, .action = .move });
    h.render();
    try testing.expectEqual(zui.PointerShape.pointer, h.pointer);

    _ = h.sendMouse(.{ .col = list_area.x + 2, .row = list_area.bottom() - 1, .button = .none, .action = .move });
    h.render();
    try testing.expectEqual(zui.PointerShape.default, h.pointer);

    // Hiding the sidebar while hovering an entry restores the default pointer.
    _ = h.sendMouse(.{ .col = list_area.x + 2, .row = list_area.y, .button = .none, .action = .move });
    h.render();
    try testing.expectEqual(zui.PointerShape.pointer, h.pointer);
    _ = h.pressWith(.{ .char = 'b' }, .{ .ctrl = true });
    h.render();
    try testing.expectEqual(zui.PointerShape.default, h.pointer);
    _ = h.pressWith(.{ .char = 'b' }, .{ .ctrl = true });
    h.render();
    try testing.expectEqual(zui.PointerShape.pointer, h.pointer);

    // Tab close button `×` shows a hand; tab title does not; closing the tab clears it.
    const tabs = model.tabs_area;
    var close_col: ?u16 = null;
    var c: u16 = tabs.x;
    while (c < tabs.right()) : (c += 1) {
        if (model.tabs_bar.closeTabAt(.{ .x = c, .y = tabs.y }, tabs) != null) {
            close_col = c;
            break;
        }
    }
    try testing.expect(close_col != null);

    _ = h.sendMouse(.{ .col = tabs.x + 2, .row = tabs.y, .button = .none, .action = .move });
    h.render();
    try testing.expectEqual(zui.PointerShape.default, h.pointer);

    _ = h.sendMouse(.{ .col = close_col.?, .row = tabs.y, .button = .none, .action = .move });
    h.render();
    try testing.expectEqual(zui.PointerShape.pointer, h.pointer);

    _ = h.click(close_col.?, tabs.y);
    h.render();
    try testing.expectEqual(zui.PointerShape.default, h.pointer);
}

test "clicking last tab on lower tab row and clicking upper minimap moves viewport up" {
    const io = testing.io;
    var ws = try setupTempWorkspace(io);
    defer ws.tmp.cleanup();

    var long_buf: [400 * 12]u8 = undefined;
    var fbs = std.Io.Writer.fixed(&long_buf);
    for (0..400) |ln| try fbs.print("line {d:0>4}\n", .{ln});
    try ws.tmp.dir.writeFile(io, .{ .sub_path = "long.txt", .data = fbs.buffered() });

    var model = try Model.init(testing.allocator, io, ws.path_buf[0..ws.path_len]);
    defer model.deinit();
    for ([_][]const u8{ "README.md", "src/util.zig", "long.txt" }) |name| {
        try model.openFile(name, false);
    }

    var h = try Harness.init(testing.allocator, &model, 110, 24);
    defer h.deinit();
    h.render();

    // Switch back to the first tab via row 1 (bottom half of the 2-row tab strip).
    _ = h.click(model.tabs_area.x + 2, model.tabs_area.y + 1);
    h.render();
    try testing.expectEqual(@as(usize, 0), model.active_buffer);

    // Even if editor dragging was left set without a release, clicking the last tab on row 1 selects it.
    model.activeBuffer().?.area.dragging = true;
    var last_x = model.tabs_area.right() - 1;
    while (last_x > model.tabs_area.x) : (last_x -= 1) {
        if (model.tabs_bar.closeTabAt(.{ .x = last_x, .y = model.tabs_area.y }, model.tabs_area) == model.buffers.items.len - 1) break;
    }
    _ = h.click(last_x - 3, model.tabs_area.y + 1);
    h.render();
    try testing.expectEqualStrings("long.txt", model.activeBuffer().?.path);

    // Scroll halfway down the 400-line file, then click the upper part of the minimap.
    model.activeBuffer().?.area.scroll = 200;
    h.render();
    const map = model.minimap_area;
    try testing.expect(!map.isEmpty());

    _ = h.click(map.x + 2, map.y + 1);
    h.render();
    try testing.expect(model.activeBuffer().?.area.scroll < 50);
}

test "welcome page renders when all tabs close and opens recent files and actions" {
    const io = testing.io;
    var ws = try setupTempWorkspace(io);
    defer ws.tmp.cleanup();

    var model = try Model.init(testing.allocator, io, ws.path_buf[0..ws.path_len]);
    defer model.deinit();

    var h = try Harness.init(testing.allocator, &model, 100, 26);
    defer h.deinit();

    // Close the initial tab -> WelcomePage renders.
    _ = h.pressWith(.{ .char = 'w' }, .{ .ctrl = true });
    try testing.expectEqual(@as(usize, 0), model.buffers.items.len);
    try h.expectVisible("ZigCode");
    try h.expectVisible("Start");
    try h.expectVisible("Recent");

    // Navigate down to Recent section and press Enter to open the first workspace file.
    for (0..welcome_actions.len) |_| _ = h.press(.down);
    _ = h.press(.enter);
    try testing.expectEqual(@as(usize, 1), model.buffers.items.len);
}

test "workspace search supports match options, file globs, and replace all across files" {
    const io = testing.io;
    var ws = try setupTempWorkspace(io);
    defer ws.tmp.cleanup();

    var model = try Model.init(testing.allocator, io, ws.path_buf[0..ws.path_len]);
    defer model.deinit();

    var h = try Harness.init(testing.allocator, &model, 100, 28);
    defer h.deinit();

    _ = h.pressWith(.{ .char = 'f' }, .{ .ctrl = true, .shift = true });
    h.render();

    // Case-sensitive search for "COUNT" matches nothing when match_case is enabled.
    try h.send("COUNT");
    _ = h.pressWith(.{ .char = 'c' }, .{ .alt = true });
    try testing.expect(model.workspace_search.match_case);
    try testing.expectEqual(@as(usize, 0), model.search_results.count());

    // Disable match_case and filter include glob to *.zig, then replace in open buffer and closed file on disk.
    _ = h.pressWith(.{ .char = 'c' }, .{ .alt = true });
    try testing.expectEqual(@as(usize, 2), model.search_results.count());

    model.workspace_search.show_files = true;
    @memcpy(model.workspace_search.include.bytes[0..5], "*.zig");
    model.workspace_search.include.len = 5;
    model.setWorkspaceQuery("count");
    model.setWorkspaceReplace("total_count");
    model.workspace_search.show_replace = true;
    model.workspace_search.active_field = .replace;
    h.render();

    _ = h.pressWith(.enter, .{ .ctrl = true });
    try testing.expect(std.mem.indexOf(u8, model.activeBuffer().?.area.text(), "total_count") != null);

    // Replace "i32" -> "i64" in closed file src/util.zig directly on disk.
    model.setWorkspaceQuery("i32");
    model.setWorkspaceReplace("i64");
    h.render();
    _ = h.pressWith(.enter, .{ .ctrl = true });

    var verify_buf: [512]u8 = undefined;
    const saved = try ws.tmp.dir.readFile(io, "src/util.zig", &verify_buf);
    try testing.expect(std.mem.indexOf(u8, saved, "i64") != null);
}

test "bottom panel shows problems, todos, output log, and resizes vertically" {
    const io = testing.io;
    var ws = try setupTempWorkspace(io);
    defer ws.tmp.cleanup();

    try ws.tmp.dir.writeFile(io, .{
        .sub_path = "src/issues.zig",
        .data = "pub fn broken() void {\n\t// FIXME: replace tab indent\n    // TODO(ada): wire parser\n}\n",
    });

    var model = try Model.init(testing.allocator, io, ws.path_buf[0..ws.path_len]);
    defer model.deinit();

    var h = try Harness.init(testing.allocator, &model, 110, 28);
    defer h.deinit();

    // Open Problems panel via Ctrl+Shift+M.
    _ = h.pressWith(.{ .char = 'm' }, .{ .ctrl = true, .shift = true });
    try testing.expect(model.panel_open);
    try testing.expectEqual(FocusZone.panel, model.focus);
    try h.expectVisible("PROBLEMS");
    try h.expectVisible("PANEL:PROBLEMS");
    try testing.expect(model.diagnostics_list.count(.warning) >= 2);

    // Switch to TODOs tab with '2' and press Enter to jump to the first TODO/FIXME item.
    _ = h.press(.{ .char = '2' });
    try h.expectVisible("PANEL:TODOS");
    try h.expectVisible("replace tab indent");
    _ = h.press(.enter);
    try testing.expectEqualStrings("src/issues.zig", model.activeBuffer().?.path);

    // Switch to Output tab via Ctrl+Shift+U.
    _ = h.pressWith(.{ .char = 'u' }, .{ .ctrl = true, .shift = true });
    try h.expectVisible("PANEL:OUTPUT");
    try h.expectVisible("[workspace] Loaded");

    // Hover and drag the horizontal panel divider.
    const div_y = model.panel_split.panes(model.main_split_area).divider.y;
    const div_x = model.main_split_area.x + 8;
    _ = h.sendMouse(.{ .col = div_x, .row = div_y, .button = .none, .action = .move });
    try h.expectVisible("⇕");
    try testing.expectEqual(zui.PointerShape.ns_resize, h.pointer);

    const old_panel_h = model.panel_area.height;
    _ = h.sendMouse(.{ .col = div_x, .row = div_y, .button = .left, .action = .press });
    _ = h.sendMouse(.{ .col = div_x, .row = div_y - 3, .button = .left, .action = .drag });
    _ = h.sendMouse(.{ .col = div_x, .row = div_y - 3, .button = .left, .action = .release });
    try testing.expect(model.panel_area.height > old_panel_h);
}

test "sticky scroll header tracks nested scopes and jumps on click" {
    const io = testing.io;
    var ws = try setupTempWorkspace(io);
    defer ws.tmp.cleanup();

    var body: std.ArrayList(u8) = .empty;
    defer body.deinit(testing.allocator);
    try body.appendSlice(testing.allocator, "pub fn outerScope() void {\n");
    for (0..30) |i| {
        var tmp_line: [48]u8 = undefined;
        const s = try std.fmt.bufPrint(&tmp_line, "    const v_{d}: usize = {d};\n", .{ i, i });
        try body.appendSlice(testing.allocator, s);
    }
    try body.appendSlice(testing.allocator, "}\n");
    try ws.tmp.dir.writeFile(io, .{ .sub_path = "src/scoped.zig", .data = body.items });

    var model = try Model.init(testing.allocator, io, ws.path_buf[0..ws.path_len]);
    defer model.deinit();
    try model.openFile("src/scoped.zig", false);

    var h = try Harness.init(testing.allocator, &model, 100, 22);
    defer h.deinit();

    model.gotoLine(22);
    h.render();
    try testing.expect(!model.sticky_area.isEmpty());
    try h.expectVisible("pub fn outerScope");

    // Hovering sticky header shows pointer; clicking it jumps back to line 1.
    _ = h.sendMouse(.{ .col = model.sticky_area.x + 6, .row = model.sticky_area.y, .button = .none, .action = .move });
    h.render();
    try testing.expectEqual(zui.PointerShape.pointer, h.pointer);

    _ = h.click(model.sticky_area.x + 6, model.sticky_area.y);
    h.render();
    try testing.expectEqual(@as(usize, 0), model.activeBuffer().?.area.cursorRowCol().row);
}

test "settings editor, keybindings editor, zen mode, line ops, and context menu work" {
    const io = testing.io;
    var ws = try setupTempWorkspace(io);
    defer ws.tmp.cleanup();

    var model = try Model.init(testing.allocator, io, ws.path_buf[0..ws.path_len]);
    defer model.deinit();
    try model.openFile("src/util.zig", false);

    var h = try Harness.init(testing.allocator, &model, 104, 26);
    defer h.deinit();

    // Settings editor (Ctrl+,): toggle first setting (Minimap) off, then Escape back to buffer.
    try testing.expect(model.show_minimap);
    _ = h.pressWith(.{ .char = ',' }, .{ .ctrl = true });
    try h.expectVisible("SETTINGS");
    try h.expectVisible("editor.minimap.enabled");
    _ = h.press(.enter);
    try testing.expect(!model.show_minimap);
    _ = h.press(.escape);
    try testing.expectEqual(EditorSurface.buffer, model.editor_surface);

    // Keybindings editor (Ctrl+K) renders shortcuts and returns on Escape.
    _ = h.pressWith(.{ .char = 'k' }, .{ .ctrl = true });
    try h.expectVisible("KEYBINDINGS");
    try h.expectVisible("workbench.action.quickOpen");
    _ = h.press(.escape);
    try testing.expectEqual(EditorSurface.buffer, model.editor_surface);

    // Line operations: Ctrl+/ comments line 1, Shift+Alt+Down duplicates it, Alt+Down moves it.
    model.gotoLine(1);
    _ = h.pressWith(.{ .char = '/' }, .{ .ctrl = true });
    try testing.expect(std.mem.startsWith(u8, model.activeBuffer().?.area.text(), "// pub fn add"));
    _ = h.pressWith(.down, .{ .alt = true, .shift = true });
    var lines_it = std.mem.splitScalar(u8, model.activeBuffer().?.area.text(), '\n');
    const l1 = lines_it.next().?;
    const l2 = lines_it.next().?;
    try testing.expectEqualStrings(l1, l2);

    // Zen Mode (Alt+Shift+Z) hides chrome and restores it on toggle.
    _ = h.pressWith(.{ .char = 'z' }, .{ .alt = true, .shift = true });
    h.render();
    try testing.expect(model.zen_mode);
    try testing.expect(!model.activity_bar.sidebar_open);
    try testing.expect(model.activity_area.isEmpty());
    _ = h.pressWith(.{ .char = 'z' }, .{ .alt = true, .shift = true });
    h.render();
    try testing.expect(!model.zen_mode);
    try testing.expect(!model.activity_area.isEmpty());

    // Right-click in editor opens ContextMenu; Down + Enter executes first action.
    _ = h.sendMouse(.{
        .col = model.editor_area.x + 5,
        .row = model.editor_area.y + 1,
        .button = .right,
        .action = .press,
    });
    h.render();
    try testing.expect(model.context_menu.is_open);
    try h.expectVisible("Toggle Line Comment");
    _ = h.press(.escape);
    try testing.expect(!model.context_menu.is_open);
}
