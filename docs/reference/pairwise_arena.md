# PairwiseArena

`PairwiseArena`: blind A/B model response duel pane supporting `Left`,
`Tie`, and `Right` vote keys alongside hidden/revealed model Elo ratings.

![PairwiseArena](../screenshots/pairwise_arena.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawPairwiseArena(s: *Stage) !void {
    try s.widget(zui.ai.PairwiseArena{
        .title = "Pairwise Arena",
        .prompt = "Best fat and pan prep for searing dry-aged ribeye?",
        .left_model = "claude-opus-4",
        .right_model = "gpt-5",
        .left_elo = 1294,
        .right_elo = 1271,
        .vote = .left,
        .show_models = true,
        .left_response = "Preheat cast iron to 240C.\nSear in beef tallow 90s/side,\nbaste w/ butter + thyme.",
        .right_response = "Use avocado oil in carbon\nsteel, flip every 30s until\n52C internal core temp.",
    });
}
```

## Reference

From [`src/widget/pairwise_arena.zig`](../../src/widget/pairwise_arena.zig).

```zig
pub const PairwiseArena = struct {
    title: []const u8 = "Pairwise Arena",
    prompt: []const u8 = "",
    left_response: []const u8 = "",
    right_response: []const u8 = "",
    left_model: []const u8 = "claude-opus-4",
    right_model: []const u8 = "gpt-5",
    left_elo: u16 = 1280,
    right_elo: u16 = 1265,
    vote: ArenaVote = .none,
    show_models: bool = false,
    show_header: bool = true,
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    win_success_style: Style = Style.default.withFg(.green).withBold(),
    tie_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    model_info_style: Style = Style.default.withFg(.cyan).withBold(),
    prompt_accent_style: Style = Style.default.withFg(.magenta),
    border_style: Style = Style.default.withDim(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn voteLabel(v: ArenaVote) []const u8;

    pub fn handleKey(self: *PairwiseArena, key: Key) bool;

    pub fn handleMouse(self: *PairwiseArena, event: MouseEvent, area: Rect) bool;

    pub fn render(self: PairwiseArena, area: Rect, buf: *Buffer) void;
};

pub const ArenaVote = enum {
    none,
    left,
    tie,
    right,
};
```
