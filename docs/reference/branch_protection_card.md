# BranchProtectionCard

`BranchProtectionCard`: target-branch policy checklist (`2 approvals`,
`signed commits`, `linear history`, `passing checks`).

![BranchProtectionCard](../screenshots/branch_protection_card.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawBranchProtectionCard(s: *Stage) !void {
    try s.widget(zui.git.BranchProtectionCard{
        .branch_name = "main",
        .rules = &.{
            .{ .label = "Require 2 review approvals", .satisfied = true, .detail = "2/2 ok" },
            .{ .label = "Require signed commits", .satisfied = false, .required = true, .detail = "1 unsigned" },
            .{ .label = "Linear commit history", .satisfied = true, .detail = "rebase" },
            .{ .label = "Passing status checks", .satisfied = true, .detail = "8/8 green" },
        },
    });
}
```

## Reference

From [`src/widget/branch_protection_card.zig`](../../src/widget/branch_protection_card.zig).

```zig
pub const BranchProtectionCard = struct {
    branch_name: []const u8 = "main",
    rules: []const ProtectionRule = &.{},
    selected: usize = 0,
    bypass_requested: ?usize = null,
    show_details: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No branch protection rules",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    pass_success_style: Style = Style.default.withFg(.green).withBold(),
    block_danger_style: Style = Style.default.withFg(.red).withBold(),
    opt_warning_style: Style = Style.default.withFg(.yellow),
    detail_info_style: Style = Style.default.withFg(.cyan),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn blockingCount(self: BranchProtectionCard) usize;

    pub fn canMerge(self: BranchProtectionCard) bool;

    pub fn takeBypass(self: *BranchProtectionCard) ?usize;

    pub fn handleKey(self: *BranchProtectionCard, key: Key) bool;

    pub fn handleMouse(self: *BranchProtectionCard, event: MouseEvent, area: Rect) bool;

    pub fn render(self: BranchProtectionCard, area: Rect, buf: *Buffer) void;
};

pub const ProtectionRule = struct {
    label: []const u8,
    satisfied: bool = true,
    required: bool = true,
    detail: []const u8 = "",
};
```
