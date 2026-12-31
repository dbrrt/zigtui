# WatchdogCard

`WatchdogCard`: hardware watchdog (`IWDG`/`WWDG`) and brownout-reset card
tracking last reset cause, timeout window, kick age, and panic counter.

![WatchdogCard](../screenshots/watchdog_card.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawWatchdogCard(s: *Stage) !void {
    try s.widget(zui.sys.WatchdogCard{
        .mcu_title = "Safety Watchdogs (STM32H7)",
        .channels = &.{
            .{ .wdt_name = "iwdg_heater", .kick_age_ms = 340, .timeout_ms = 2000, .last_reset = .power_on_clean },
            .{ .wdt_name = "wwdg_pump", .kick_age_ms = 780, .timeout_ms = 1000, .last_reset = .brownout_bor, .panic_count = 1 },
            .{ .wdt_name = "task_super", .kick_age_ms = 1200, .timeout_ms = 5000, .last_reset = .power_on_clean },
        },
    });
}
```

## Reference

From [`src/widget/watchdog_card.zig`](../../src/widget/watchdog_card.zig).

```zig
pub const WatchdogCard = struct {
    mcu_title: []const u8 = "Hardware Watchdogs & Reset",
    channels: []const WatchdogChannelRow = &.{},
    selected: usize = 0,
    kick_now_requested: ?usize = null,
    show_reset_cause: bool = true,
    show_panics: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No hardware watchdog timers configured",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    healthy_success_style: Style = Style.default.withFg(.green).withBold(),
    late_kick_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    fault_danger_style: Style = Style.default.withFg(.red).withBold(),
    cause_info_style: Style = Style.default.withFg(.cyan),
    track_style: Style = Style.default.withDim(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn causeBadge(c: WatchdogResetCause) []const u8;

    pub fn faultedCount(self: WatchdogCard) usize;

    pub fn takeKickNow(self: *WatchdogCard) ?usize;

    pub fn handleKey(self: *WatchdogCard, key: Key) bool;

    pub fn handleMouse(self: *WatchdogCard, event: MouseEvent, area: Rect) bool;

    pub fn render(self: WatchdogCard, area: Rect, buf: *Buffer) void;
};

pub const WatchdogResetCause = enum {
    power_on_clean,
    wdt_timeout,
    brownout_bor,
    hardfault_panic,
};

pub const WatchdogChannelRow = struct {
    wdt_name: []const u8,
    kick_age_ms: u32 = 0,
    timeout_ms: u32 = 5000,
    last_reset: WatchdogResetCause = .power_on_clean,
    panic_count: u16 = 0,
    armed: bool = true,
};
```
