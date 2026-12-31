# MockRoutesList

`MockRoutesList`: local HTTP stub & fault-injection rules table mapping path
patterns to status codes, artificial latency `ms`, hit count, and fixture file.

![MockRoutesList](../screenshots/mock_routes_list.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawMockRoutesList(s: *Stage) !void {
    try s.widget(zui.net.MockRoutesList{
        .server_title = "Stub HTTP: 127.0.0.1:4010",
        .rules = &.{
            .{ .method_and_pattern = "GET /v2/menus/*", .status_code = 200, .fixed_delay_ms = 15, .fixture_name = "menu.json", .hit_count = 42 },
            .{ .method_and_pattern = "POST /v2/cards/auth", .status_code = 503, .fixed_delay_ms = 1200, .fixture_name = "timeout.json", .hit_count = 8 },
            .{ .method_and_pattern = "GET /v2/cellar/stock", .status_code = 429, .fixed_delay_ms = 120, .fixture_name = "quota.json", .hit_count = 19 },
        },
    });
}
```

## Reference

From [`src/widget/mock_routes_list.zig`](../../src/widget/mock_routes_list.zig).

```zig
pub const MockRoutesList = struct {
    server_title: []const u8 = "Stub Server: 127.0.0.1:4010",
    rules: []const MockStubRuleRow = &.{},
    selected: usize = 0,
    toggle_requested: ?usize = null,
    show_delays: bool = true,
    show_fixtures: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No HTTP stub routes configured",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    ok_success_style: Style = Style.default.withFg(.green).withBold(),
    client_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    fault_danger_style: Style = Style.default.withFg(.red).withBold(),
    fixture_info_style: Style = Style.default.withFg(.cyan),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn faultRuleCount(self: MockRoutesList) usize;

    pub fn takeToggle(self: *MockRoutesList) ?usize;

    pub fn handleKey(self: *MockRoutesList, key: Key) bool;

    pub fn handleMouse(self: *MockRoutesList, event: MouseEvent, area: Rect) bool;

    pub fn render(self: MockRoutesList, area: Rect, buf: *Buffer) void;
};

pub const MockStubRuleRow = struct {
    method_and_pattern: []const u8,
    status_code: u16 = 200,
    fixed_delay_ms: u32 = 0,
    fixture_name: []const u8 = "ok.json",
    hit_count: u32 = 0,
    enabled: bool = true,
};
```
