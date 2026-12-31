# ProbeHealthList

`ProbeHealthList`: liveness, readiness, and startup probe table showing
HTTP/exec endpoint, check interval, failure threshold, and last status code.

![ProbeHealthList](../screenshots/probe_health_list.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawProbeHealthList(s: *Stage) !void {
    try s.widget(zui.ops.ProbeHealthList{
        .title = "Probes: kitchen-prod",
        .probes = &.{
            .{ .workload = "order-api", .kind = .readiness, .endpoint = "/readyz", .interval_secs = 5, .consecutive_failures = 0, .failure_threshold = 3, .last_code = 200 },
            .{ .workload = "oven-bridge", .kind = .liveness, .endpoint = "/livez", .interval_secs = 10, .consecutive_failures = 3, .failure_threshold = 3, .last_code = 503 },
            .{ .workload = "menu-cache", .kind = .startup, .endpoint = "/bootz", .interval_secs = 2, .consecutive_failures = 1, .failure_threshold = 5, .last_code = 429 },
            .{ .workload = "pos-receipt", .kind = .readiness, .endpoint = "/readyz", .interval_secs = 5, .consecutive_failures = 0, .failure_threshold = 3, .last_code = 200 },
        },
    });
}
```

## Reference

From [`src/widget/probe_health_list.zig`](../../src/widget/probe_health_list.zig).

```zig
pub const ProbeHealthList = struct {
    title: []const u8 = "Workload Health Probes",
    probes: []const ProbeSpecRow = &.{},
    selected: usize = 0,
    recheck_requested: ?usize = null,
    show_intervals: bool = true,
    show_endpoints: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No health probes configured",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    pass_success_style: Style = Style.default.withFg(.green).withBold(),
    warn_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    fail_danger_style: Style = Style.default.withFg(.red).withBold(),
    kind_info_style: Style = Style.default.withFg(.cyan),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn kindBadge(k: ProbeKind) []const u8;

    pub fn failingCount(self: ProbeHealthList) usize;

    pub fn takeRecheck(self: *ProbeHealthList) ?usize;

    pub fn handleKey(self: *ProbeHealthList, key: Key) bool;

    pub fn handleMouse(self: *ProbeHealthList, event: MouseEvent, area: Rect) bool;

    pub fn render(self: ProbeHealthList, area: Rect, buf: *Buffer) void;
};

pub const ProbeKind = enum {
    liveness,
    readiness,
    startup,
};

pub const ProbeSpecRow = struct {
    workload: []const u8,
    kind: ProbeKind = .readiness,
    endpoint: []const u8 = "/healthz",
    interval_secs: u16 = 10,
    consecutive_failures: u8 = 0,
    failure_threshold: u8 = 3,
    last_code: u16 = 200,
};
```
