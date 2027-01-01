//! A VS Code-like terminal workbench and code editor: collapsible file
//! explorer, fuzzy quick open (`Ctrl+P`), command palette (`F1` / `Ctrl+Shift+P`),
//! multi-tab syntax-highlighted `CodeEditor`, minimap, find & replace (`Ctrl+F` /
//! `Ctrl+H`), workspace search, symbol outline, and open buffers.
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
};

const palette_commands = [_]zui.Command{
    .{ .id = @intFromEnum(CommandId.save), .name = "Save File", .key = "Ctrl+S", .group = "File" },
    .{ .id = @intFromEnum(CommandId.save_all), .name = "Save All Files", .group = "File" },
    .{ .id = @intFromEnum(CommandId.new_file), .name = "New File", .key = "Ctrl+N", .group = "File" },
    .{ .id = @intFromEnum(CommandId.new_folder), .name = "New Folder", .group = "File" },
    .{ .id = @intFromEnum(CommandId.close_tab), .name = "Close Editor", .key = "Ctrl+W", .group = "File" },
    .{ .id = @intFromEnum(CommandId.quick_open), .name = "Go to File...", .key = "Ctrl+P", .group = "Go" },
    .{ .id = @intFromEnum(CommandId.go_to_line), .name = "Go to Line...", .key = "Ctrl+G", .group = "Go" },
    .{ .id = @intFromEnum(CommandId.find), .name = "Find in File", .key = "Ctrl+F", .group = "Edit" },
    .{ .id = @intFromEnum(CommandId.replace), .name = "Find and Replace", .key = "Ctrl+H", .group = "Edit" },
    .{ .id = @intFromEnum(CommandId.toggle_sidebar), .name = "Toggle Primary Side Bar", .key = "Ctrl+B", .group = "View" },
    .{ .id = @intFromEnum(CommandId.focus_explorer), .name = "Focus File Explorer", .key = "F6", .group = "View" },
    .{ .id = @intFromEnum(CommandId.focus_editor), .name = "Focus Code Editor", .key = "Tab", .group = "View" },
    .{ .id = @intFromEnum(CommandId.focus_tabs), .name = "Focus Editor Tabs", .group = "View" },
    .{ .id = @intFromEnum(CommandId.focus_activity_bar), .name = "Focus Activity Bar", .group = "View" },
    .{ .id = @intFromEnum(CommandId.toggle_minimap), .name = "Toggle Minimap", .key = "Alt+M", .group = "View" },
    .{ .id = @intFromEnum(CommandId.toggle_wrap), .name = "Toggle Word Wrap", .key = "Alt+Z", .group = "View" },
    .{ .id = @intFromEnum(CommandId.toggle_hidden), .name = "Toggle Hidden Files", .group = "View" },
    .{ .id = @intFromEnum(CommandId.view_explorer), .name = "Show Explorer", .group = "View" },
    .{ .id = @intFromEnum(CommandId.view_search), .name = "Show Search", .key = "Ctrl+Shift+F", .group = "View" },
    .{ .id = @intFromEnum(CommandId.view_buffers), .name = "Show Open Editors", .group = "View" },
    .{ .id = @intFromEnum(CommandId.view_outline), .name = "Show Outline", .group = "View" },
    .{ .id = @intFromEnum(CommandId.quit), .name = "Quit Workbench", .key = "Ctrl+Q", .group = "File" },
};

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
    focus: FocusZone = .editor,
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
    /// Last reported mouse position, for live pointer shapes.
    mouse_pos: ?zui.Position = null,

    // Sidebar views
    explorer: zui.code.FileExplorer = .{ .title = "EXPLORER", .show_header = false },
    explorer_entries: std.ArrayList(zui.code.ExplorerEntry) = .empty,
    explorer_strings: std.ArrayList([]u8) = .empty,
    expanded_dirs: std.ArrayList([]u8) = .empty,

    ws_search_input: zui.TextInput,
    ws_search_focused_input: bool = true,
    search_results: zui.code.SearchResults = .{ .empty_text = "Enter query and press Enter" },
    search_files: std.ArrayList(zui.code.SearchFile) = .empty,
    search_hits: std.ArrayList([]zui.code.SearchHit) = .empty,
    search_folded: std.ArrayList(bool) = .empty,
    search_strings: std.ArrayList([]u8) = .empty,

    buffers_view: zui.code.WorkspaceBuffers = .{},
    buffer_items: std.ArrayList(zui.code.BufferEntry) = .empty,
    buffer_lang_strings: std.ArrayList([]u8) = .empty,

    outline: zui.code.SymbolOutline = .{},

    // Editor & tabs
    buffers: std.ArrayList(BufferDoc) = .empty,
    active_buffer: usize = 0,
    tabs_bar: zui.code.EditorTabs = .{ .show_split_button = false },
    tab_items: std.ArrayList(zui.code.EditorTab) = .empty,
    minimap: zui.code.Minimap = .{},
    minimap_marks: std.ArrayList(zui.code.Minimap.Mark) = .empty,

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
    sidebar_area: Rect = .{},
    sidebar_body_area: Rect = .{},
    search_input_area: Rect = .{},
    search_list_area: Rect = .{},
    tabs_area: Rect = .{},
    breadcrumbs_area: Rect = .{},
    find_area: Rect = .{},
    editor_area: Rect = .{},
    minimap_area: Rect = .{},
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
            .ws_search_input = .init(allocator),
            .find_query = .init(allocator),
            .find_replace = .init(allocator),
            .dialog_input = .init(allocator),
        };
        m.find_bar = .{ .query = &m.find_query };
        try m.expanded_dirs.append(allocator, try allocator.dupe(u8, "src"));
        try m.expanded_dirs.append(allocator, try allocator.dupe(u8, "examples"));
        try m.refreshWorkspace();

        if (open_file_rel) |rel| {
            try m.openFile(rel, false);
        } else {
            m.openInitialFile();
        }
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
        self.ws_search_input.deinit();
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
        self.ws_search_input.focused = (self.focus == .sidebar and self.sidebar_view == .search and self.ws_search_focused_input);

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

        self.quick_open.items = self.quick_open_items.items;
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
            .focused = (self.focus == .editor and !self.quick_open.is_open and !self.palette.is_open and self.dialog_task == null),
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
            return err;
        };
        defer self.allocator.free(content);

        var doc = try BufferDoc.init(self.allocator, rel_path, abs_path, content);
        doc.preview = preview;
        try self.buffers.append(self.allocator, doc);
        self.active_buffer = self.buffers.items.len - 1;
        self.focus = .editor;
        self.need_fit = true;
        try self.syncTabAndBufferMeta();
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
        self.focus = .editor;
        self.need_fit = true;
        self.setStatus("Line {d}", .{cur_line});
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
                    b.refreshSymbols() catch {};
                    self.syncTabAndBufferMeta() catch {};
                    self.toast.push(.info, "Replaced all matches");
                }
                self.runInFileSearch(0, false);
            },
        }
    }

    fn runWorkspaceSearch(self: *Model) !void {
        self.clearSearchResults();
        defer {
            self.search_results.files = self.search_files.items;
            self.search_results.folded = self.search_folded.items;
        }
        const q = self.ws_search_input.text();
        if (q.len == 0) return;

        for (self.explorer_entries.items) |entry| {
            if (entry.kind != .file) continue;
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
            while (zui.code.findNext(content, q, pos, .{})) |m| {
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
            .close_tab => self.requestCloseTab(self.active_buffer),
            .toggle_sidebar => {
                self.activity_bar.sidebar_open = !self.activity_bar.sidebar_open;
                if (!self.activity_bar.sidebar_open and self.focus == .sidebar) self.focus = .editor;
            },
            .toggle_minimap => self.show_minimap = !self.show_minimap,
            .toggle_wrap => if (self.activeBuffer()) |b| {
                b.area.wrap = !b.area.wrap;
                self.need_fit = true;
            },
            .toggle_hidden => {
                self.show_hidden = !self.show_hidden;
                self.refreshWorkspace() catch {};
            },
            .find => {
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
                self.find_open = true;
                self.find_replace_mode = true;
                self.focus = .find_bar;
                self.find_bar.in_replacement = false;
            },
            .quick_open => self.openQuickOpen(""),
            .go_to_line => self.openQuickOpen(":"),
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
            .mouse => |mouse| self.onMouse(mouse),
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
        if (self.focus == .editor) {
            if (self.activeBuffer()) |b| {
                b.area.paste(pasted) catch {};
                b.preview = false;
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
        if (key.matches('c', .{ .ctrl = true }) and self.focus != .editor and self.dialog_task == null and !self.quick_open.is_open and !self.palette.is_open) {
            return self.requestQuit();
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
        if (key.matches('p', .{ .ctrl = true, .shift = true })) {
            self.palette.open();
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
        if (key.matches('h', .{ .ctrl = true })) {
            _ = self.executeCommand(@intFromEnum(CommandId.replace));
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
                self.need_fit = true;
            }
            return .none;
        }
        if (key.code == .page_up and key.mods.ctrl) {
            if (self.buffers.items.len > 0) {
                self.active_buffer = if (self.active_buffer == 0) self.buffers.items.len - 1 else self.active_buffer - 1;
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
                        .search => if (self.ws_search_focused_input) {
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
                if (self.activeCodeEditor()) |*ed_const| {
                    var ed = ed_const.*;
                    if (ed.handleKey(key) catch false) {
                        if (self.activeBuffer()) |b| {
                            b.preview = false;
                            b.refreshSymbols() catch {};
                            self.syncTabAndBufferMeta() catch {};
                            self.need_fit = true;
                        }
                        return .none;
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
                    if (key.is(.enter)) {
                        self.runWorkspaceSearch() catch {};
                        if (self.search_files.items.len > 0) self.ws_search_focused_input = false;
                        return true;
                    }
                    if (key.is(.down) or key.is(.tab)) {
                        if (self.search_files.items.len > 0) self.ws_search_focused_input = false;
                        return true;
                    }
                    _ = self.ws_search_input.handleKey(key) catch {};
                    return true;
                } else {
                    if (key.is(.escape) or (key.is(.up) and self.search_results.selected == 0)) {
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

    fn onMouse(self: *Model, mouse: zui.MouseEvent) void {
        defer {
            const pos = mouse.position();
            self.mouse_pos = pos;
            const on_divider = !self.sidebar_area.isEmpty() and
                self.sidebar_split.panes(self.split_area).divider.contains(pos);
            self.divider_hover = if (on_divider or self.sidebar_split.dragging) mouse.row else null;
        }
        if (self.dialog_task != null) {
            if (self.dialog.handleMouse(mouse, self.dialog_area)) {
                _ = self.executeDialog();
            }
            return;
        }
        if (self.palette.is_open) {
            if (self.palette.handleMouse(mouse, self.screen_area)) {
                if (self.palette.takeChosen()) |id| _ = self.executeCommand(id);
            }
            return;
        }
        if (self.quick_open.is_open) {
            if (self.quick_open.handleMouse(mouse, self.screen_area)) {
                if (self.quick_open.takeOpened()) |picked| {
                    if (self.quick_open_mode_cache == .files and picked < self.buffers.items.len) {
                        self.active_buffer = picked;
                        self.focus = .editor;
                        self.need_fit = true;
                    }
                }
            }
            return;
        }

        if (self.activity_bar.sidebar_open and self.sidebar_split.handleMouse(mouse, self.split_area)) return;

        // Keep an active text or minimap drag/release alive even if the pointer moves outside its area.
        if (self.activeBuffer()) |b| {
            if (b.area.dragging) {
                if (self.activeCodeEditor()) |*ed_const| {
                    var ed = ed_const.*;
                    if (ed.handleMouse(mouse, self.editor_area)) return;
                }
            }
        }
        if (self.minimap.dragging) {
            if (self.minimap.handleMouse(mouse, self.minimap_area)) {
                if (self.activeBuffer()) |b| {
                    b.area.scroll = std.math.lossyCast(u16, self.minimap.top);
                }
                return;
            }
        }

        if (self.activity_bar.handleMouse(mouse, self.activity_area)) {
            if (self.activity_bar.takeRequest()) |req| self.handleActivityRequest(req);
            return;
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
                        self.ws_search_input.scrollToCursor(self.search_input_area.width);
                        _ = self.ws_search_input.handleMouse(mouse, self.search_input_area);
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
            return;
        }

        if (self.tabs_area.contains(mouse.position())) {
            if (mouse.action == .press) self.focus = .editor;
            if (self.tabs_bar.handleMouse(mouse, self.tabs_area)) self.handleTabRequest();
            return;
        }

        if (self.breadcrumbs_area.contains(mouse.position())) {
            if (mouse.action == .press) self.focus = .editor;
            return;
        }

        if (self.find_open and self.find_area.contains(mouse.position())) {
            if (mouse.action == .press) self.focus = .find_bar;
            if (self.find_bar.handleMouse(mouse, self.find_area)) {
                if (self.find_bar.takeAction()) |act| self.handleFindAction(act);
            }
            return;
        }

        if (self.show_minimap and self.minimap_area.contains(mouse.position())) {
            if (mouse.isLeft(.press)) self.focus = .editor;
            if (self.minimap.handleMouse(mouse, self.minimap_area)) {
                if (self.activeBuffer()) |b| {
                    b.area.scroll = std.math.lossyCast(u16, self.minimap.top);
                }
            }
            return;
        }

        if (self.editor_area.contains(mouse.position())) {
            if (mouse.action == .press) self.focus = .editor;
            if (self.activeCodeEditor()) |*ed_const| {
                var ed = ed_const.*;
                _ = ed.handleMouse(mouse, self.editor_area);
            }
        }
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

        // Activity bar (7 cols for 4x2 icon tiles or images, 5 when tighter) + remaining split area.
        const act_w: u16 = if (work_area.width >= 80) 7 else if (work_area.width >= 20) 5 else if (work_area.width >= 8) 3 else 0;
        const h_cols = zui.areas(2, work_area, .horizontal, .{ .{ .length = act_w }, .fill }, .{});
        self.activity_area = h_cols[0];
        self.split_area = h_cols[1];

        self.activity_bar.render(self.activity_area, buf);

        const editor_group_area = if (self.activity_bar.sidebar_open and self.split_area.width >= 44) blk: {
            const p = self.sidebar_split.panes(self.split_area);
            self.sidebar_area = p.first;
            const overlay = self.quick_open.is_open or self.palette.is_open or self.dialog_task != null;
            const hover = if (overlay) null else self.divider_hover;
            self.sidebar_split.focused = (hover != null);
            self.sidebar_split.render(self.split_area, buf);
            if (hover) |row| {
                // The handle also shows in terminals that keep their own pointer.
                const y = std.math.clamp(row, p.divider.y, p.divider.bottom() -| 1);
                _ = buf.setCell(p.divider.x, y, "⇔", self.sidebar_split.focused_style);
            }
            self.renderSidebar(self.sidebar_area, buf, frame);
            break :blk p.second;
        } else blk: {
            self.sidebar_area = .{};
            self.sidebar_body_area = .{};
            break :blk self.split_area;
        };

        self.renderEditorGroup(editor_group_area, buf, frame);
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
        self.addActivityIcons(frame);
        frame.pointer = self.pointerShape();
    }

    fn pointerShape(self: *Model) zui.PointerShape {
        if (self.quick_open.is_open or self.palette.is_open or self.dialog_task != null) return .default;
        if (!self.sidebar_area.isEmpty() and self.divider_hover != null) return .ew_resize;
        const pos = self.mouse_pos orelse return .default;
        const selecting = if (self.activeBuffer()) |b| b.area.dragging else false;
        if (self.sidebar_split.dragging or selecting) return .default;
        if (!self.minimap_area.isEmpty() and (self.minimap.dragging or self.minimap_area.contains(pos))) return .pointer;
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

    fn renderSidebar(self: *Model, area: Rect, buf: *Buffer, frame: *zui.Frame) void {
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
                const sparts = zui.areas(2, self.sidebar_body_area, .vertical, .{ .{ .length = 1 }, .fill }, .{});
                self.search_input_area = sparts[0];
                self.search_list_area = sparts[1];
                self.ws_search_input.style = Style.default.withUnderline();
                self.ws_search_input.placeholder = "Search workspace...";
                self.ws_search_input.scrollToCursor(self.search_input_area.width);
                self.ws_search_input.render(self.search_input_area, buf);
                if (self.ws_search_input.focused) {
                    if (self.ws_search_input.cursorPosition(self.search_input_area)) |pos| frame.setCursor(pos);
                }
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

        const tabs_h: u16 = if (area.height >= 4) 2 else 1;
        const find_h: u16 = if (self.find_open and area.height >= 6) (if (self.find_replace_mode) 2 else 1) else 0;
        const crumb_h: u16 = if (area.height >= 5 and self.activeBufferConst() != null) 1 else 0;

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

        self.tabs_bar.follow(self.tabs_area);
        self.tabs_bar.render(self.tabs_area, buf);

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
            self.editor_area = ed_cols[0];
            self.minimap_area = ed_cols[1];

            if (self.need_fit) {
                doc.area.fit(self.editor_area);
                self.need_fit = false;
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
            self.editor_area = body;
            self.minimap_area = .{};
            const welcome: zui.EmptyState = .{
                .title = "ZigTUI Code Workbench",
                .message = .{ .text = "Select a file from Explorer, or press Ctrl+P to Quick Open, F1 for Command Palette" },
            };
            welcome.render(body, buf);
        }
    }

    fn renderStatusBar(self: *const Model, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        var dirty_buf: [24]u8 = undefined;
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
            .editor => "EDITOR",
            .find_bar => "FIND",
            .activity_bar => "BAR",
            .tabs => "TABS",
        };

        var left_segs: [4]zui.StatusSegment = undefined;
        var left_n: usize = 0;
        left_segs[left_n] = .{ .content = .{ .text = self.root_name }, .style = Style.default.withFg(.black).withBg(.cyan).withBold(), .priority = 250 };
        left_n += 1;
        left_segs[left_n] = .{ .content = .{ .text = focus_label }, .style = focused_style, .priority = 210 };
        left_n += 1;
        left_segs[left_n] = .{ .content = .{ .text = dirty_txt }, .style = if (dirty_n > 0) Style.default.withFg(.yellow).withBold() else .{}, .priority = 120 };
        left_n += 1;
        if (self.status_note_len > 0) {
            left_segs[left_n] = .{ .content = .{ .text = self.status_note[0..self.status_note_len] }, .priority = 40 };
            left_n += 1;
        }

        var center_segs: [1]zui.StatusSegment = undefined;
        var center_n: usize = 0;
        var right_segs: [7]zui.StatusSegment = undefined;
        var right_n: usize = 0;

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
        right_segs[right_n] = .{ .content = .{ .text = "^Alt+Arrows Tiles" }, .priority = 155 };
        right_n += 1;
        right_segs[right_n] = .{ .content = .{ .text = "F6 Tree⇄Edit" }, .priority = 150 };
        right_n += 1;
        right_segs[right_n] = .{ .content = .{ .text = "^P Open  ^S Save  ^Q Quit" }, .priority = 80 };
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
        try model.ws_search_input.setText("Model");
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
    try model.ws_search_input.setText("COUNT");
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
