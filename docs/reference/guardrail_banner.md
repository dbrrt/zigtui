# GuardrailBanner

`GuardrailBanner`: intercepts a prompt or tool call that tripped a safety
or secret-detection rule, offering Allow, Redact or Block.

![GuardrailBanner](../screenshots/guardrail_banner.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawGuardrailBanner(s: *Stage) !void {
    try s.widget(zui.ai.GuardrailBanner{
        .rule = "Secret in tool input",
        .summary = "Environment variable looks like a live POS key.",
        .flagged = "POS_API_KEY=sk_live_98f3c21a",
        .redacted_preview = "POS_API_KEY=[REDACTED]",
    });
}
```

## Reference

From [`src/widget/guardrail_banner.zig`](../../src/widget/guardrail_banner.zig).

```zig
pub const GuardrailBanner = struct {
    rule: []const u8 = "Secret detected",
    summary: []const u8 = "",
    /// Offending text span that triggered the policy.
    flagged: []const u8 = "",
    /// Safe replacement shown when `show_redacted` is true.
    redacted_preview: []const u8 = "",
    level: Level = .warning,
    selected: usize = 1,
    chosen: ?GuardrailAction = null,
    show_redacted: bool = true,
    focused: bool = true,
    borders: BorderSet = .rounded,
    style: Style = .{},
    title_style: Style = Style.default.withBold(),
    flagged_style: Style = Style.default.withFg(.red),
    redacted_style: Style = Style.default.withFg(.green),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    /// Returns the chosen `GuardrailAction`, once.
    pub fn takeAction(self: *GuardrailBanner) ?GuardrailAction;

    /// Left/Right/Tab move across actions; Enter or `y`/`r`/`n` confirms;
    /// Escape chooses `.block`.
    pub fn handleKey(self: *GuardrailBanner, key: Key) bool;

    /// Clicking an action button triggers it.
    pub fn handleMouse(self: *GuardrailBanner, event: MouseEvent, area: Rect) bool;

    pub fn render(self: GuardrailBanner, area: Rect, buf: *Buffer) void;
};

pub const GuardrailAction = enum {
    allow,
    redact,
    block,

    pub fn label(self: GuardrailAction) []const u8;

    pub fn key(self: GuardrailAction) u21;
};
```
