# ExceptionCard

`ExceptionCard`: unhandled panic/exception banner displaying type, message,
unwind depth, and catchpoint toggle.

![ExceptionCard](../screenshots/exception_card.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawExceptionCard(s: *Stage) !void {
    try s.widget(zui.dev.ExceptionCard{
        .exc_type = "IntegerOverflow",
        .severity = .panic,
        .message = "salinity ppm overflowed u16",
        .location = "src/brine.zig:88:14 (mixBrine)",
        .unwind_depth = 7,
        .catch_on_throw = true,
    });
}
```

## Reference

From [`src/widget/exception_card.zig`](../../src/widget/exception_card.zig).

```zig
pub const ExceptionCard = struct {
    exc_type: []const u8 = "IntegerOverflow",
    severity: ExceptionSeverity = .panic,
    message: []const u8 = "attempt to add with overflow",
    location: []const u8 = "src/main.zig:42:17",
    unwind_depth: u16 = 6,
    catch_on_throw: bool = true,
    jump_requested: bool = false,
    show_location: bool = true,
    show_header: bool = true,
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    panic_danger_style: Style = Style.default.withFg(.red).withBold(),
    trap_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    catch_success_style: Style = Style.default.withFg(.green).withBold(),
    loc_info_style: Style = Style.default.withFg(.cyan),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn severityBadge(s: ExceptionSeverity) []const u8;

    pub fn takeJump(self: *ExceptionCard) bool;

    pub fn handleKey(self: *ExceptionCard, key: Key) bool;

    pub fn handleMouse(self: *ExceptionCard, event: MouseEvent, area: Rect) bool;

    pub fn render(self: ExceptionCard, area: Rect, buf: *Buffer) void;
};

pub const ExceptionSeverity = enum {
    panic,
    signal_trap,
    thrown,
};
```
