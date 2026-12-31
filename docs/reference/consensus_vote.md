# ConsensusVote

`ConsensusVote`: ensemble / multi-agent debate tally card comparing
candidate answers, vote counts, judge scores, and quorum status.

![ConsensusVote](../screenshots/consensus_vote.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawConsensusVote(s: *Stage) !void {
    try s.widget(zui.ai.ConsensusVote{
        .title = "Sauce Debate Vote",
        .quorum_required = 3,
        .selected = 0,
        .candidates = &.{
            .{ .agent = "saucier", .answer = "Beurre blanc + tarragon", .votes = 3, .judge_score = 0.94 },
            .{ .agent = "grill", .answer = "Saffron shellfish jus", .votes = 1, .judge_score = 0.83 },
            .{ .agent = "garde", .answer = "Capers & brown butter", .votes = 1, .judge_score = 0.79 },
        },
    });
}
```

## Reference

From [`src/widget/consensus_vote.zig`](../../src/widget/consensus_vote.zig).

```zig
pub const ConsensusVote = struct {
    title: []const u8 = "Consensus Vote",
    quorum_required: u16 = 3,
    candidates: []const VoteCandidate = &.{},
    selected: usize = 0,
    show_header: bool = true,
    empty_text: []const u8 = "No ensemble candidates",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    quorum_success_style: Style = Style.default.withFg(.green).withBold(),
    split_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    vote_accent_style: Style = Style.default.withFg(.cyan),
    track_style: Style = Style.default.withDim(),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn totalVotes(self: ConsensusVote) u32;

    pub fn leaderIndex(self: ConsensusVote) usize;

    pub fn hasQuorum(self: ConsensusVote) bool;

    pub fn handleKey(self: *ConsensusVote, key: Key) bool;

    pub fn handleMouse(self: *ConsensusVote, event: MouseEvent, area: Rect) bool;

    pub fn render(self: ConsensusVote, area: Rect, buf: *Buffer) void;
};

pub const VoteCandidate = struct {
    agent: []const u8,
    answer: []const u8,
    votes: u16 = 0,
    judge_score: f64 = 0,
};
```
