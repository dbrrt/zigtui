# CommitLintCard

`CommitLintCard`: conventional-commit validator checking subject length,
type/scope enum, breaking `!`, and required trailers.

![CommitLintCard](../screenshots/commit_lint_card.png)

## Example

`s` is the [stage](../../samples/stage.zig) that the gallery draws on.

```zig
fn drawCommitLintCard(s: *Stage) !void {
    try s.widget(zui.git.CommitLintCard{
        .subject = "feat(sauce)!: clamp hollandaise temperature",
        .checks = &.{
            .{ .rule = "type-enum", .status = .pass, .message = "feat allowed" },
            .{ .rule = "scope-kebab", .status = .pass, .message = "sauce valid" },
            .{ .rule = "header-max-len", .status = .pass, .message = "43 <= 72 chars" },
            .{ .rule = "breaking-footer", .status = .fail, .message = "need BREAKING CHANGE:" },
        },
    });
}
```

## Reference

From [`src/widget/commit_lint_card.zig`](../../src/widget/commit_lint_card.zig).

```zig
pub const CommitLintCard = struct {
    subject: []const u8 = "feat: commit",
    checks: []const CommitLintCheck = &.{},
    selected: usize = 0,
    reword_requested: bool = false,
    show_messages: bool = true,
    show_header: bool = true,
    empty_text: []const u8 = "No commit lint rules",
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    pass_success_style: Style = Style.default.withFg(.green).withBold(),
    warn_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    fail_danger_style: Style = Style.default.withFg(.red).withBold(),
    subj_info_style: Style = Style.default.withFg(.cyan),
    label_style: Style = .{},
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub fn failCount(self: CommitLintCard) usize;

    pub fn isValid(self: CommitLintCard) bool;

    pub fn takeReword(self: *CommitLintCard) bool;

    pub fn handleKey(self: *CommitLintCard, key: Key) bool;

    pub fn handleMouse(self: *CommitLintCard, event: MouseEvent, area: Rect) bool;

    pub fn render(self: CommitLintCard, area: Rect, buf: *Buffer) void;
};

pub const CommitLintStatus = enum {
    pass,
    warn,
    fail,
};

pub const CommitLintCheck = struct {
    rule: []const u8,
    status: CommitLintStatus = .pass,
    message: []const u8 = "",
};
```
