# PiiRedactionView

`PiiRedactionView`: sensitive-entity text inspector highlighting detected
emails, API keys, SSNs, phone numbers, and names with mask/unmask toggling.

![PiiRedactionView](../screenshots/pii_redaction_view.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawPiiRedactionView(s: *Stage) !void {
    try s.widget(zui.ai.PiiRedactionView{
        .title = "PII Redaction Inspector",
        .selected = 0,
        .spans = &.{
            .{ .kind = .email, .raw = "antoine@bistro-lumiere.fr", .context = "guest VIP note" },
            .{ .kind = .api_key, .raw = "sk-live-88f19c42e0ab", .context = "POS webhook auth" },
            .{ .kind = .phone, .raw = "+1-415-555-0194", .context = "sommelier SMS" },
            .{ .kind = .person, .raw = "Chef Claire Moreau", .context = "payroll export" },
        },
    });
}
```

## Reference

From [`src/widget/pii_redaction_view.zig`](../../src/widget/pii_redaction_view.zig).

```zig
pub const PiiRedactionView = struct {
    title: []const u8 = "PII Redaction Inspector",
    spans: []const PiiSpan = &.{},
    selected: usize = 0,
    show_unmasked: bool = false,
    show_header: bool = true,
    empty_text: []const u8 = "No PII entities detected",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    masked_success_style: Style = Style.default.withFg(.green).withBold(),
    unmasked_danger_style: Style = Style.default.withFg(.red).withBold(),
    kind_accent_style: Style = Style.default.withFg(.magenta),
    context_info_style: Style = Style.default.withFg(.cyan),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn kindTag(k: PiiKind) []const u8;

    pub fn placeholder(k: PiiKind) []const u8;

    pub fn handleKey(self: *PiiRedactionView, key: Key) bool;

    pub fn handleMouse(self: *PiiRedactionView, event: MouseEvent, area: Rect) bool;

    pub fn render(self: PiiRedactionView, area: Rect, buf: *Buffer) void;
};

pub const PiiKind = enum {
    email,
    api_key,
    ssn,
    phone,
    person,
};

pub const PiiSpan = struct {
    kind: PiiKind,
    raw: []const u8,
    context: []const u8 = "",
};
```
