# BrowserStepCard

`BrowserStepCard`: headless web-agent action card displaying step number,
action badge, navigated URL, DOM selector, HTTP status, and extracted text.

![BrowserStepCard](../screenshots/browser_step_card.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawBrowserStepCard(s: *Stage) !void {
    try s.widget(zui.ai.BrowserStepCard{
        .title = "Market Scraper",
        .step_number = 4,
        .action = .extract,
        .url = "https://rungis-market.example/produce/morels",
        .selector = "table.spot-quotes tr:first-child",
        .excerpt = "Fresh Morels (Jura) - EUR 68.00/kg - In Stock",
        .http_status = 200,
        .duration_ms = 412,
    });
}
```

## Reference

From [`src/widget/browser_step_card.zig`](../../src/widget/browser_step_card.zig).

```zig
pub const BrowserStepCard = struct {
    title: []const u8 = "Browser Agent",
    step_number: u16 = 1,
    action: BrowserActionKind = .navigate,
    url: []const u8 = "https://example.com",
    selector: []const u8 = "",
    input_value: []const u8 = "",
    excerpt: []const u8 = "",
    http_status: u16 = 200,
    duration_ms: u32 = 0,
    show_header: bool = true,
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    action_accent_style: Style = Style.default.withFg(.cyan).withBold(),
    url_info_style: Style = Style.default.withFg(.blue),
    ok_success_style: Style = Style.default.withFg(.green).withBold(),
    warn_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    selector_danger_style: Style = Style.default.withFg(.magenta),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn actionBadge(a: BrowserActionKind) []const u8;

    pub fn handleKey(self: *BrowserStepCard, key: Key) bool;

    pub fn handleMouse(self: *BrowserStepCard, event: MouseEvent, area: Rect) bool;

    pub fn render(self: BrowserStepCard, area: Rect, buf: *Buffer) void;
};

pub const BrowserActionKind = enum {
    navigate,
    click,
    type_text,
    extract,
    screenshot,
};
```
