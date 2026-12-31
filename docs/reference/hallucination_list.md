# HallucinationList

`HallucinationList`: claim-by-claim faithfulness audit flagging unsupported
or contradicted spans against retrieved evidence passages.

![HallucinationList](../screenshots/hallucination_list.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawHallucinationList(s: *Stage) !void {
    try s.widget(zui.ai.HallucinationList{
        .title = "Faithfulness Audit",
        .selected = 1,
        .claims = &.{
            .{ .span = "Egg yolks thicken custard at 80-82C", .verdict = .faithful, .evidence = "doc#2: Creme anglaise thickens between 79C and 83C" },
            .{ .span = "Boil custard briskly 4m to set proteins", .verdict = .contradicted, .evidence = "doc#2: Exceeding 85C curdles yolk proteins" },
            .{ .span = "Temper hot cream gradually into yolks", .verdict = .partial, .evidence = "doc#5: Mentions tempering 1/3 milk, omits whisk speed" },
            .{ .span = "Add 2g xanthan per liter in Escoffier", .verdict = .unsupported, .evidence = "No retrieved corpus passage cites hydrocolloids" },
        },
    });
}
```

## Reference

From [`src/widget/hallucination_list.zig`](../../src/widget/hallucination_list.zig).

```zig
pub const HallucinationList = struct {
    title: []const u8 = "Faithfulness Audit",
    claims: []const AuditedClaim = &.{},
    selected: usize = 0,
    show_evidence: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No audited claims",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    faithful_success_style: Style = Style.default.withFg(.green).withBold(),
    partial_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    flagged_danger_style: Style = Style.default.withFg(.red).withBold(),
    evidence_accent_style: Style = Style.default.withFg(.cyan),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn flaggedCount(self: HallucinationList) usize;

    pub fn faithfulnessPct(self: HallucinationList) u32;

    pub fn verdictBadge(v: ClaimVerdict) []const u8;

    pub fn handleKey(self: *HallucinationList, key: Key) bool;

    pub fn handleMouse(self: *HallucinationList, event: MouseEvent, area: Rect) bool;

    pub fn render(self: HallucinationList, area: Rect, buf: *Buffer) void;
};

pub const ClaimVerdict = enum {
    faithful,
    partial,
    contradicted,
    unsupported,
};

pub const AuditedClaim = struct {
    span: []const u8,
    verdict: ClaimVerdict = .faithful,
    evidence: []const u8 = "",
};
```
