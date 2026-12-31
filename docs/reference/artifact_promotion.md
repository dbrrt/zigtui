# ArtifactPromotion

`ArtifactPromotion`: immutable digest pipeline (`build -> staging -> prod`)
showing SLSA provenance verification and manual approval gates.

![ArtifactPromotion](../screenshots/artifact_promotion.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawArtifactPromotion(s: *Stage) !void {
    try s.widget(zui.ops.ArtifactPromotion{
        .artifact_name = "oci://bistro/order-api",
        .digest_short = "sha256:9f41c8",
        .stages = &.{
            .{ .stage_name = "ci-build", .gate_status = .promoted, .provenance_verified = true, .approver = "sigstore" },
            .{ .stage_name = "staging", .gate_status = .promoted, .provenance_verified = true, .approver = "auto" },
            .{ .stage_name = "eu-prod", .gate_status = .awaiting_approval, .provenance_verified = true, .approver = "kenji" },
            .{ .stage_name = "us-prod", .gate_status = .queued, .provenance_verified = true, .approver = "sara" },
        },
    });
}
```

## Reference

From [`src/widget/artifact_promotion.zig`](../../src/widget/artifact_promotion.zig).

```zig
pub const ArtifactPromotion = struct {
    artifact_name: []const u8 = "oci://bistro/order-api",
    digest_short: []const u8 = "sha256:9f41c8",
    stages: []const PromotionStageRow = &.{},
    selected: usize = 0,
    approve_requested: ?usize = null,
    show_provenance: bool = true,
    show_approvers: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No promotion stages configured",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    promoted_success_style: Style = Style.default.withFg(.green),
    await_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    blocked_danger_style: Style = Style.default.withFg(.red).withBold(),
    digest_info_style: Style = Style.default.withFg(.cyan),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn pendingGateCount(self: ArtifactPromotion) usize;

    pub fn takeApprove(self: *ArtifactPromotion) ?usize;

    pub fn handleKey(self: *ArtifactPromotion, key: Key) bool;

    pub fn handleMouse(self: *ArtifactPromotion, event: MouseEvent, area: Rect) bool;

    pub fn render(self: ArtifactPromotion, area: Rect, buf: *Buffer) void;
};

pub const PromotionGateStatus = enum {
    promoted,
    awaiting_approval,
    blocked,
    queued,
};

pub const PromotionStageRow = struct {
    stage_name: []const u8,
    gate_status: PromotionGateStatus = .promoted,
    provenance_verified: bool = true,
    approver: []const u8 = "auto",
};
```
