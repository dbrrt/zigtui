# AgentMemory

`AgentMemory`: facts an agent keeps across sessions, with their kind, pin
mark, and keys to edit or forget them.

![AgentMemory](../screenshots/agent_memory.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawAgentMemory(s: *Stage) !void {
    try s.widget(zui.ai.AgentMemory{
        .selected = 1,
        .memories = &.{
            .{ .fact = "all menu prices are stored in integer yen", .kind = .rule, .pinned = true },
            .{ .fact = "winter ramen uses white miso tare", .kind = .project, .source = "session #18", .age_ms = 7_200_000, .pinned = true },
            .{ .fact = "print kitchen tickets before bar drinks", .kind = .preference, .source = "chef", .age_ms = 86_400_000 * 3 },
            .{ .fact = "printer queue stalled on malformed UTF-8", .kind = .episode, .source = "session #11", .age_ms = 86_400_000 * 9 },
        },
    });
}
```

## Reference

From [`src/widget/agent_memory.zig`](../../src/widget/agent_memory.zig).

```zig
pub const AgentMemory = struct {
    memories: []const MemoryItem = &.{},
    selected: usize = 0,
    offset: usize = 0,
    request: ?Request = null,
    empty_text: []const u8 = "No saved memories",
    focused: bool = true,
    style: Style = .{},
    pin_style: Style = Style.default.withFg(.yellow).withBold(),
    kind_style: Style = Style.default.withFg(.cyan),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub const Request = union(enum) { edit: usize, add, toggle_pin: usize, forget: usize };

    /// What the user asked to change, once.
    pub fn takeRequest(self: *AgentMemory) ?Request;

    /// Enter edits a memory, `n` adds one, `p` pins or unpins, and `x` or
    /// Delete forgets it.
    pub fn handleKey(self: *AgentMemory, key: Key, area: Rect) bool;

    /// Clicking the pin column toggles it, a double click edits, and the wheel
    /// scrolls.
    pub fn handleMouse(self: *AgentMemory, event: MouseEvent, area: Rect) bool;

    pub fn render(self: AgentMemory, area: Rect, buf: *Buffer) void;
};

pub const MemoryItem = struct {
    fact: []const u8,
    kind: enum { rule, project, preference, episode } = .project,
    source: []const u8 = "",
    pinned: bool = false,
    age_ms: u64 = 0,
};
```
