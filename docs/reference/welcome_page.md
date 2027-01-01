# WelcomePage

`WelcomePage`: VS Code-style Start / Get Started workbench page shown when
no editor tab is open, featuring Start actions, Recent Workspaces, and
Walkthrough progress items.

![WelcomePage](../screenshots/welcome_page.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawWelcomePage(s: *Stage) !void {
    try s.widget(zui.code.WelcomePage{
        .title = "ZigCode",
        .subtitle = "Editing evolved, in the terminal",
        .actions = &.{
            .{ .id = "new_file", .label = "New File...", .shortcut = "Ctrl+N" },
            .{ .id = "open_folder", .label = "Open Folder...", .shortcut = "Ctrl+K Ctrl+O" },
            .{ .id = "clone_repo", .label = "Clone Git Repository...", .shortcut = "" },
        },
        .recent = &.{
            .{ .name = "zigtui", .path = "~/dev/zigtui" },
            .{ .name = "zig-lsp", .path = "~/dev/zig-lsp" },
        },
        .walkthroughs = &.{
            .{ .id = "zig_setup", .title = "Get Started with Zig", .done = 3, .total = 5 },
        },
        .selected = 0,
    });
}
```

## Reference

From [`src/widget/welcome_page.zig`](../../src/widget/welcome_page.zig).

```zig
/// VS Code-style Get Started / Welcome workbench tab.
pub const WelcomePage = struct {
    title: []const u8 = "ZigCode",
    subtitle: []const u8 = "Editing evolved, in the terminal",
    actions: []const StartAction = &.{},
    recent: []const RecentWorkspace = &.{},
    walkthroughs: []const WalkthroughItem = &.{},
    selected: usize = 0,
    offset: usize = 0,
    focused: bool = true,
    activated: ?WelcomeSelection = null,
    style: Style = .{},
    title_style: Style = Style.default.withFg(.cyan).withBold(),
    heading_style: Style = Style.default.withBold(),
    selected_style: Style = Style.default.withReverse(),
    link_style: Style = Style.default.withFg(.cyan),
    filled_style: Style = Style.default.withFg(.green),
    meta_style: Style = Style.default.withDim(),

    /// Returns the last activated start action, recent workspace, or walkthrough, once.
    pub fn takeActivated(self: *WelcomePage) ?WelcomeSelection;

    /// Total number of selectable entries across Start, Recent, and Walkthroughs.
    pub fn totalItems(self: WelcomePage) usize;

    pub fn handleKey(self: *WelcomePage, key: Key, area: Rect) bool;

    pub fn handleMouse(self: *WelcomePage, event: MouseEvent, area: Rect) bool;

    pub fn render(self: WelcomePage, area: Rect, buf: *Buffer) void;
};

/// Section inside `WelcomePage`.
pub const WelcomeSection = enum {
    start,
    recent,
    walkthrough,
};

/// A quick-start command entry (e.g. New File, Open Folder, Clone Repo).
pub const StartAction = struct {
    id: []const u8,
    icon: []const u8 = "▸",
    label: []const u8,
    shortcut: []const u8 = "",
};

/// A recently opened folder or workspace.
pub const RecentWorkspace = struct {
    name: []const u8,
    path: []const u8 = "",
};

/// A guided onboarding walkthrough with completion progress.
pub const WalkthroughItem = struct {
    id: []const u8,
    title: []const u8,
    done: u16 = 0,
    total: u16 = 1,
};

/// Selection emitted when the user activates an item on `WelcomePage`.
pub const WelcomeSelection = struct {
    section: WelcomeSection,
    index: usize,
};
```
