# LspStatusPanel

`LspStatusPanel`: language-server dashboard tracking workspace indexing
progress, negotiated capabilities, request latency, and server restart.

![LspStatusPanel](../screenshots/lsp_status_panel.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawLspStatusPanel(s: *Stage) !void {
    try s.widget(zui.code.LspStatusPanel{
        .title = "Language Servers",
        .selected = 0,
        .servers = &.{
            .{ .name = "zls", .state = .ready, .index_pct = 100, .latency_ms = 8, .capabilities = "def|hov|fmt" },
            .{ .name = "pyright", .state = .indexing, .index_pct = 64, .latency_ms = 42, .capabilities = "def|diag" },
            .{ .name = "marksman", .state = .degraded, .index_pct = 100, .latency_ms = 310, .capabilities = "link|toc" },
            .{ .name = "sqls", .state = .stopped, .index_pct = 0, .latency_ms = 0, .capabilities = "comp|fmt" },
        },
    });
}
```

## Reference

From [`src/widget/lsp_status_panel.zig`](../../src/widget/lsp_status_panel.zig).

```zig
pub const LspStatusPanel = struct {
    title: []const u8 = "Language Servers",
    servers: []const LspServerInfo = &.{},
    selected: usize = 0,
    restart_requested: ?usize = null,
    show_capabilities: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No language servers attached",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    ready_success_style: Style = Style.default.withFg(.green).withBold(),
    index_info_style: Style = Style.default.withFg(.cyan).withBold(),
    deg_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    stop_danger_style: Style = Style.default.withFg(.red).withBold(),
    cap_accent_style: Style = Style.default.withFg(.magenta),
    track_style: Style = Style.default.withDim(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn readyCount(self: LspStatusPanel) usize;

    pub fn takeRestart(self: *LspStatusPanel) ?usize;

    pub fn stateBadge(st: LspHealthState) []const u8;

    pub fn handleKey(self: *LspStatusPanel, key: Key) bool;

    pub fn handleMouse(self: *LspStatusPanel, event: MouseEvent, area: Rect) bool;

    pub fn render(self: LspStatusPanel, area: Rect, buf: *Buffer) void;
};

pub const LspHealthState = enum {
    ready,
    indexing,
    degraded,
    stopped,
};

pub const LspServerInfo = struct {
    name: []const u8,
    state: LspHealthState = .ready,
    index_pct: u8 = 100,
    latency_ms: u32 = 0,
    capabilities: []const u8 = "",
};
```
