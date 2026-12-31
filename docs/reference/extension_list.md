# ExtensionList

`ExtensionList`: VS Code-style Extensions sidebar and marketplace browser
with installed/update/disabled badges, status filter tabs, inline search,
and install, update, enable, disable, and uninstall actions.

![ExtensionList](../screenshots/extension_list.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawExtensionList(s: *Stage) !void {
    try s.widget(zui.code.ExtensionList{
        .title = "EXTENSIONS",
        .selected = 0,
        .extensions = &.{
            .{ .id = "ziglang.vscode-zig", .name = "Zig Language", .publisher = "ziglang", .version = "0.6.0", .downloads = "420K", .rating = 49, .state = .installed },
            .{ .id = "eamodio.gitlens", .name = "GitLens", .publisher = "gitkraken", .version = "15.2", .downloads = "32M", .rating = 46, .state = .update_available },
            .{ .id = "rust-lang.rust-analyzer", .name = "rust-analyzer", .publisher = "rust-lang", .version = "0.4.1", .downloads = "5.8M", .rating = 48, .state = .available },
            .{ .id = "ms.spell", .name = "Code Spell", .publisher = "streetsidesoftware", .version = "3.0", .state = .disabled },
        },
    });
}
```

## Reference

From [`src/widget/extension_list.zig`](../../src/widget/extension_list.zig).

```zig
pub const ExtensionList = struct {
    title: []const u8 = "EXTENSIONS",
    extensions: []const ExtensionItem = &.{},
    selected: usize = 0,
    offset: usize = 0,
    status_filter: ExtensionFilter = .all,
    query: Filter = .{},
    filtering: bool = false,
    show_header: bool = true,
    show_description: bool = true,
    request: ?ExtensionRequest = null,
    empty_text: []const u8 = "No matching extensions",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    name_style: Style = Style.default.withBold(),
    installed_style: Style = Style.default.withFg(.green).withBold(),
    available_style: Style = Style.default.withFg(.cyan),
    disabled_style: Style = Style.default.withDim(),
    update_style: Style = Style.default.withFg(.yellow).withBold(),
    filter_style: Style = Style.default.withFg(.cyan),
    selected_style: Style = Style.default.withReverse(),
    meta_style: Style = Style.default.withDim(),

    /// Returns the pending install/update/enable/disable/uninstall request, once.
    pub fn takeRequest(self: *ExtensionList) ?ExtensionRequest;

    /// Number of extensions currently installed (including disabled and updateable).
    pub fn installedCount(self: ExtensionList) usize;

    /// Number of extensions visible under the active status and search filters.
    pub fn visibleCount(self: *const ExtensionList) usize;

    /// Index into `extensions` at visible row `row`, or null if out of range.
    pub fn itemIndexAt(self: *const ExtensionList, row: usize) ?usize;

    pub fn stateBadge(state: ExtensionState) []const u8;

    pub fn handleKey(self: *ExtensionList, key: Key, area: Rect) bool;

    pub fn handleMouse(self: *ExtensionList, event: MouseEvent, area: Rect) bool;

    pub fn render(self: ExtensionList, area: Rect, buf: *Buffer) void;
};

pub const ExtensionState = enum {
    installed,
    available,
    disabled,
    update_available,
};

pub const ExtensionFilter = enum {
    all,
    installed,
    available,
    updates,

    pub fn next(self: ExtensionFilter) ExtensionFilter;

    pub fn label(self: ExtensionFilter) []const u8;
};

pub const ExtensionAction = enum {
    install,
    update,
    enable,
    disable,
    uninstall,
};

pub const ExtensionRequest = struct {
    action: ExtensionAction,
    /// Index into `ExtensionList.extensions`.
    index: usize,
};

pub const ExtensionItem = struct {
    id: []const u8,
    name: []const u8,
    publisher: []const u8 = "",
    version: []const u8 = "",
    description: []const u8 = "",
    downloads: []const u8 = "",
    /// Rating in tenths of a star (e.g. 48 renders as "4.8★"). Zero omits rating.
    rating: u8 = 0,
    state: ExtensionState = .installed,
};
```
