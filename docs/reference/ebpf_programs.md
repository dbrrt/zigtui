# EbpfPrograms

`EbpfPrograms`: attached eBPF programs and BPF maps table (`bpftool prog`)
displaying hook point (`XDP`/`tc`/`kprobe`/`tracepoint`), JIT bytes, and map fill.

![EbpfPrograms](../screenshots/ebpf_programs.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawEbpfPrograms(s: *Stage) !void {
    try s.widget(zui.sys.EbpfPrograms{
        .title = "eBPF Programs (bpftool JIT)",
        .programs = &.{
            .{ .prog_id = 41, .prog_name = "xdp_syn_guard", .hook = .xdp_drv, .attach_target = "eth0", .jit_bytes = 2480, .map_fill_pct = 34 },
            .{ .prog_id = 58, .prog_name = "pg_query_lat", .hook = .kprobe, .attach_target = "tcp_send", .jit_bytes = 1640, .map_fill_pct = 76 },
            .{ .prog_id = 63, .prog_name = "nvme_blk_rq", .hook = .tracepoint, .attach_target = "block_rq", .jit_bytes = 920, .map_fill_pct = 18 },
        },
    });
}
```

## Reference

From [`src/widget/ebpf_programs.zig`](../../src/widget/ebpf_programs.zig).

```zig
pub const EbpfPrograms = struct {
    title: []const u8 = "eBPF Programs (bpftool JIT)",
    programs: []const EbpfProgramRow = &.{},
    selected: usize = 0,
    dump_requested: ?usize = null,
    show_jit_bytes: bool = true,
    show_map_bars: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No eBPF programs attached",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    healthy_success_style: Style = Style.default.withFg(.green),
    high_map_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    full_map_danger_style: Style = Style.default.withFg(.red).withBold(),
    hook_accent_style: Style = Style.default.withFg(.magenta).withBold(),
    jit_info_style: Style = Style.default.withFg(.cyan),
    track_style: Style = Style.default.withDim(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn hookBadge(hk: EbpfHookKind) []const u8;

    pub fn totalJitBytes(self: EbpfPrograms) u64;

    pub fn takeDump(self: *EbpfPrograms) ?usize;

    pub fn handleKey(self: *EbpfPrograms, key: Key) bool;

    pub fn handleMouse(self: *EbpfPrograms, event: MouseEvent, area: Rect) bool;

    pub fn render(self: EbpfPrograms, area: Rect, buf: *Buffer) void;
};

pub const EbpfHookKind = enum {
    xdp_drv,
    tc_clsact,
    kprobe,
    tracepoint,
};

pub const EbpfProgramRow = struct {
    prog_id: u32 = 1,
    prog_name: []const u8,
    hook: EbpfHookKind = .xdp_drv,
    attach_target: []const u8 = "eth0",
    jit_bytes: u32 = 1024,
    map_fill_pct: u8 = 25,
};
```
