# CompilerTimings

`CompilerTimings`: per-phase compilation breakdown bars (`parse`, `sema`,
`codegen`, `backend`, `link`) sorted by unit wall time.

![CompilerTimings](../screenshots/compiler_timings.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawCompilerTimings(s: *Stage) !void {
    try s.widget(zui.dev.CompilerTimings{
        .title = "Compiler Timings: bistro",
        .units = &.{
            .{ .unit_name = "libsauce", .parse_ms = 22, .sema_ms = 145, .codegen_ms = 95, .backend_ms = 410, .link_ms = 40 },
            .{ .unit_name = "bistro-tui", .parse_ms = 18, .sema_ms = 210, .codegen_ms = 110, .backend_ms = 180, .link_ms = 115 },
            .{ .unit_name = "oven_driver", .parse_ms = 14, .sema_ms = 68, .codegen_ms = 54, .backend_ms = 220, .link_ms = 28 },
            .{ .unit_name = "menu_parser", .parse_ms = 35, .sema_ms = 92, .codegen_ms = 44, .backend_ms = 80, .link_ms = 15 },
        },
    });
}
```

## Reference

From [`src/widget/compiler_timings.zig`](../../src/widget/compiler_timings.zig).

```zig
pub const CompilerTimings = struct {
    title: []const u8 = "Compiler Phase Timings",
    units: []const CompileUnitTiming = &.{},
    selected: usize = 0,
    trace_requested: ?usize = null,
    show_legend: bool = true,
    show_dominant: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No compiler timings recorded",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    parse_info_style: Style = Style.default.withFg(.cyan),
    sema_accent_style: Style = Style.default.withFg(.magenta),
    codegen_success_style: Style = Style.default.withFg(.green),
    backend_warning_style: Style = Style.default.withFg(.yellow),
    link_danger_style: Style = Style.default.withFg(.red).withBold(),
    track_style: Style = Style.default.withDim(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn unitTotalMs(u: CompileUnitTiming) u64;

    pub fn dominantPhase(u: CompileUnitTiming) []const u8;

    pub fn totalBuildMs(self: CompilerTimings) u64;

    pub fn takeTrace(self: *CompilerTimings) ?usize;

    pub fn handleKey(self: *CompilerTimings, key: Key) bool;

    pub fn handleMouse(self: *CompilerTimings, event: MouseEvent, area: Rect) bool;

    pub fn render(self: CompilerTimings, area: Rect, buf: *Buffer) void;
};

pub const CompileUnitTiming = struct {
    unit_name: []const u8,
    parse_ms: u32 = 0,
    sema_ms: u32 = 0,
    codegen_ms: u32 = 0,
    backend_ms: u32 = 0,
    link_ms: u32 = 0,
};
```
