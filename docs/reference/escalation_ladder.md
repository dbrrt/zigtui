# EscalationLadder

`EscalationLadder`: tiered paging policy view showing primary, secondary,
and manager steps with notification channels and ack timeout countdowns.

![EscalationLadder](../screenshots/escalation_ladder.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawEscalationLadder(s: *Stage) !void {
    try s.widget(zui.ops.EscalationLadder{
        .policy_name = "Escalation: kitchen-pos",
        .tiers = &.{
            .{ .tier_label = "Primary", .target_responder = "kenji", .channel = "push", .remaining_secs = 0, .timeout_secs = 180, .state = .timed_out },
            .{ .tier_label = "Secondary", .target_responder = "camille", .channel = "voice", .remaining_secs = 95, .timeout_secs = 300, .state = .ringing },
            .{ .tier_label = "Manager", .target_responder = "helene", .channel = "voice+sms", .remaining_secs = 600, .timeout_secs = 600, .state = .standby },
            .{ .tier_label = "VP Ops", .target_responder = "antoine", .channel = "voice", .remaining_secs = 900, .timeout_secs = 900, .state = .standby },
        },
    });
}
```

## Reference

From [`src/widget/escalation_ladder.zig`](../../src/widget/escalation_ladder.zig).

```zig
pub const EscalationLadder = struct {
    policy_name: []const u8 = "Escalation: Core API",
    tiers: []const EscalationTierRow = &.{},
    selected: usize = 0,
    escalate_now_requested: ?usize = null,
    show_channels: bool = true,
    show_countdowns: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No escalation tiers configured",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    acked_success_style: Style = Style.default.withFg(.green).withBold(),
    ring_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    timeout_danger_style: Style = Style.default.withFg(.red).withBold(),
    tier_info_style: Style = Style.default.withFg(.cyan),
    standby_muted_style: Style = Style.default.withDim(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn stepBadge(s: EscalationStepState) []const u8;

    pub fn activeTierIndex(self: EscalationLadder) ?usize;

    pub fn takeEscalateNow(self: *EscalationLadder) ?usize;

    pub fn handleKey(self: *EscalationLadder, key: Key) bool;

    pub fn handleMouse(self: *EscalationLadder, event: MouseEvent, area: Rect) bool;

    pub fn render(self: EscalationLadder, area: Rect, buf: *Buffer) void;
};

pub const EscalationStepState = enum {
    standby,
    ringing,
    acknowledged,
    timed_out,
};

pub const EscalationTierRow = struct {
    tier_label: []const u8,
    target_responder: []const u8,
    channel: []const u8 = "sms+push",
    remaining_secs: u16 = 300,
    timeout_secs: u16 = 300,
    state: EscalationStepState = .standby,
};
```
