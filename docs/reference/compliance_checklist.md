# ComplianceChecklist

`ComplianceChecklist`: benchmark controls table (`SOC2`, `CIS`, `ISO-27001`)
rolling up passing, failing, and waived evidence checks.

![ComplianceChecklist](../screenshots/compliance_checklist.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawComplianceChecklist(s: *Stage) !void {
    try s.widget(zui.ops.ComplianceChecklist{
        .framework_title = "SOC2 & CIS Controls",
        .controls = &.{
            .{ .control_id = "CC6.1", .title = "Hardware MFA on bastion", .passing_checks = 18, .total_checks = 18, .state = .passing },
            .{ .control_id = "CIS-2.4", .title = "S3 public-access block", .passing_checks = 11, .total_checks = 12, .state = .failing },
            .{ .control_id = "CC7.2", .title = "Immutable audit WAL ship", .passing_checks = 9, .total_checks = 9, .state = .passing },
            .{ .control_id = "PCI-8.3", .title = "Legacy POS PIN rotation", .passing_checks = 5, .total_checks = 6, .state = .waived },
        },
    });
}
```

## Reference

From [`src/widget/compliance_checklist.zig`](../../src/widget/compliance_checklist.zig).

```zig
pub const ComplianceChecklist = struct {
    framework_title: []const u8 = "Compliance: SOC2 Type II",
    controls: []const ComplianceControlRow = &.{},
    selected: usize = 0,
    evidence_requested: ?usize = null,
    show_check_counts: bool = true,
    show_control_ids: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No compliance controls loaded",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    pass_success_style: Style = Style.default.withFg(.green),
    waived_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    fail_danger_style: Style = Style.default.withFg(.red).withBold(),
    id_info_style: Style = Style.default.withFg(.cyan),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn failingControlCount(self: ComplianceChecklist) usize;

    pub fn takeEvidence(self: *ComplianceChecklist) ?usize;

    pub fn handleKey(self: *ComplianceChecklist, key: Key) bool;

    pub fn handleMouse(self: *ComplianceChecklist, event: MouseEvent, area: Rect) bool;

    pub fn render(self: ComplianceChecklist, area: Rect, buf: *Buffer) void;
};

pub const ControlComplianceState = enum {
    passing,
    failing,
    waived,
};

pub const ComplianceControlRow = struct {
    control_id: []const u8,
    title: []const u8,
    passing_checks: u16 = 12,
    total_checks: u16 = 12,
    state: ControlComplianceState = .passing,
};
```
