# FileBrowser

`FileBrowser`: goes through folders to pick a file, with room for a
preview.

```zig
var names: [64 * 1024]u8 = undefined;
var entries: [2048]zui.FileEntry = undefined;
browser: zui.FileBrowser = .{ .names = &names, .entries = &entries },
...
try browser.open(io, ".");
if (browser.handleKey(key, io, area)) if (browser.takePicked()) |path| ...;
```

Folders are read right away, as in `PathInput`.

![FileBrowser](../screenshots/file_browser.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawFileBrowser(s: *Stage) !void {
    const names = try s.keep("docssrcbuild.zigREADME.md".*);
    const entries = try s.keep([_]zui.FileEntry{
        .{ .start = 0, .len = 4, .folder = true },
        .{ .start = 4, .len = 3, .folder = true },
        .{ .start = 7, .len = 9, .folder = false },
        .{ .start = 16, .len = 9, .folder = false },
    });
    const browser = try s.keep(@as(zui.FileBrowser, .{ .names = names, .entries = entries, .len = 4, .selected = 3, .preview = 55 }));
    const path = "/home/kim/zigtui";
    @memcpy(browser.path_bytes[0..path.len], path);
    if (s.first) browser.path_len = path.len;
    try s.show(browser, s.area);
    _ = try s.on(browser.areas(s.area).preview, zui.Markdown{ .content = "# zigtui\n\nTerminal apps in **Zig**." });
}
```

## Reference

From [`src/widget/file_browser.zig`](../../src/widget/file_browser.zig).

```zig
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

    pub fn path(self: *const FileBrowser) []const u8;

    /// Goes to a folder. A relative path counts from the current directory of
    /// the program. When it cannot be read, the browser stays where it was.
    pub fn open(self: *FileBrowser, io: std.Io, folder: []const u8) !void;

    pub fn count(self: *const FileBrowser) usize;

    pub fn selectedIsFolder(self: *const FileBrowser) bool;

    /// The full path of the entry under the cursor. `out` needs `max_path`
    /// bytes.
    pub fn selectedPath(self: *const FileBrowser, out: []u8) ?[]const u8;

    /// The file that was picked since the last call. `out` needs `max_path`
    /// bytes.
    pub fn takePicked(self: *FileBrowser, out: []u8) ?[]const u8;

    /// Up, Down and paging move, Enter or Right opens a folder, and Enter
    /// picks a file. Left, or Backspace without a filter, goes up a folder.
    /// Letters filter, and Escape clears that. Returns whether the key was
    /// consumed. `area` is the one passed to `render`.
    pub fn handleKey(self: *FileBrowser, key: Key, io: std.Io, area: Rect) bool;

    /// A left press selects, a second one opens, and the wheel scrolls.
    /// Returns whether the event was consumed.
    pub fn handleMouse(self: *FileBrowser, event: MouseEvent, io: std.Io, area: Rect) bool;

    pub const Areas = struct { list: Rect = .{}, divider: Rect = .{}, preview: Rect = .{} };

    pub fn areas(self: *const FileBrowser, area: Rect) Areas;

    pub fn render(self: FileBrowser, area: Rect, buf: *Buffer) void;
};

pub const FileEntry = struct { start: u32, len: u16, folder: bool };
```
