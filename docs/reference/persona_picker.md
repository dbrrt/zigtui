# PersonaPicker

`PersonaPicker`: agent profile selector displaying avatar badge, model
preset, enabled tool count, active checkmark, and tone description.

![PersonaPicker](../screenshots/persona_picker.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawPersonaPicker(s: *Stage) !void {
    try s.widget(zui.ai.PersonaPicker{
        .title = "Agent Personas",
        .selected = 1,
        .active = 1,
        .personas = &.{
            .{ .avatar = "S", .name = "Sommelier", .model = "sonnet-4", .tool_count = 6, .tone = "Warm, terroir-driven cellar guidance" },
            .{ .avatar = "P", .name = "Pastry Scientist", .model = "opus-4", .tool_count = 9, .tone = "Exact ratios, hydration, and bake curves" },
            .{ .avatar = "E", .name = "Expediter", .model = "haiku-4", .tool_count = 4, .tone = "Brisk ticket pacing and station calls" },
        },
    });
}
```

## Reference

From [`src/widget/persona_picker.zig`](../../src/widget/persona_picker.zig).

```zig
pub const PersonaPicker = struct {
    title: []const u8 = "Agent Persona",
    personas: []const AgentPersona = &.{},
    selected: usize = 0,
    active: usize = 0,
    show_header: bool = true,
    empty_text: []const u8 = "No agent personas",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    active_success_style: Style = Style.default.withFg(.green).withBold(),
    model_info_style: Style = Style.default.withFg(.cyan),
    tools_accent_style: Style = Style.default.withFg(.magenta),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn handleKey(self: *PersonaPicker, key: Key) bool;

    pub fn handleMouse(self: *PersonaPicker, event: MouseEvent, area: Rect) bool;

    pub fn render(self: PersonaPicker, area: Rect, buf: *Buffer) void;
};

pub const AgentPersona = struct {
    avatar: []const u8 = "●",
    name: []const u8,
    model: []const u8,
    tool_count: u16 = 0,
    tone: []const u8 = "",
};
```
