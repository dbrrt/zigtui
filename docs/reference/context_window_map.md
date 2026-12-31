# ContextWindowMap

`ContextWindowMap`: proportional block map of an LLM context window
(`system`, `memory`, `RAG`, `tools`, `history`, and remaining `headroom`).

![ContextWindowMap](../screenshots/context_window_map.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawContextWindowMap(s: *Stage) !void {
    try s.widget(zui.ai.ContextWindowMap{
        .title = "Context Window",
        .capacity_tokens = 128_000,
        .selected = 2,
        .segments = &.{
            .{ .kind = .system, .label = "System Prompt", .tokens = 8_400 },
            .{ .kind = .memory, .label = "Diner Memory", .tokens = 12_600 },
            .{ .kind = .rag, .label = "Cookbook RAG", .tokens = 38_000 },
            .{ .kind = .tools, .label = "Pantry Tools", .tokens = 9_200 },
            .{ .kind = .history, .label = "Turn History", .tokens = 24_800 },
        },
    });
}
```

## Reference

From [`src/widget/context_window_map.zig`](../../src/widget/context_window_map.zig).

```zig
pub const ContextWindowMap = struct {
    title: []const u8 = "Context Window",
    capacity_tokens: u32 = 128_000,
    segments: []const ContextSegment = &.{},
    selected: usize = 0,
    show_header: bool = true,
    empty_text: []const u8 = "No context segments",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    system_info_style: Style = Style.default.withFg(.cyan).withBold(),
    memory_accent_style: Style = Style.default.withFg(.magenta),
    rag_success_style: Style = Style.default.withFg(.green),
    tools_danger_style: Style = Style.default.withFg(.red),
    history_warning_style: Style = Style.default.withFg(.yellow),
    track_style: Style = Style.default.withDim(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn usedTokens(self: ContextWindowMap) u64;

    pub fn headroomTokens(self: ContextWindowMap) u64;

    pub fn handleKey(self: *ContextWindowMap, key: Key) bool;

    pub fn handleMouse(self: *ContextWindowMap, event: MouseEvent, area: Rect) bool;

    pub fn render(self: ContextWindowMap, area: Rect, buf: *Buffer) void;
};

pub const ContextSegmentKind = enum {
    system,
    memory,
    rag,
    tools,
    history,
};

pub const ContextSegment = struct {
    kind: ContextSegmentKind = .system,
    label: []const u8,
    tokens: u32,
};
```
