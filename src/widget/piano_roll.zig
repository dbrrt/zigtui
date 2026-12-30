//! `PianoRoll`: pitch-by-step MIDI note grid with velocity shading, bar
//! dividers, note labels, and playhead cursor.

const std = @import("std");
const buffer_mod = @import("../buffer.zig");
const event_mod = @import("../event.zig");
const geometry = @import("../geometry.zig");
const rows = @import("../rows.zig");
const style_mod = @import("../style.zig");

const Buffer = buffer_mod.Buffer;
const Key = event_mod.Key;
const MouseEvent = event_mod.MouseEvent;
const Rect = geometry.Rect;
const Style = style_mod.Style;

pub const PianoNote = struct {
    /// MIDI note number (`60` is `C4`).
    pitch: u8,
    /// Starting step index.
    start: u16,
    /// Duration in steps.
    length: u16 = 1,
    /// Velocity (`0..127`) controlling block shading.
    velocity: u8 = 100,
};

pub const PianoRoll = struct {
    title: []const u8 = "Piano Roll",
    notes: []const PianoNote = &.{},
    steps: u16 = 16,
    steps_per_bar: u16 = 4,
    /// Lowest visible MIDI pitch (bottom row of the roll).
    base_pitch: u8 = 60,
    playhead: u16 = 0,
    show_header: bool = true,
    show_keys: bool = true,
    focused: bool = true,
    style: Style = .{},
    header_style: Style = Style.default.withBold(),
    loud_accent_style: Style = Style.default.withFg(.cyan).withBold(),
    soft_info_style: Style = Style.default.withFg(.cyan),
    playhead_warning_style: Style = Style.default.withFg(.yellow).withBold(),
    axis_style: Style = Style.default.withDim(),
    meta_style: Style = Style.default.withDim(),

    const pitch_names = [_][]const u8{ "C", "C#", "D", "D#", "E", "F", "F#", "G", "G#", "A", "A#", "B" };

    fn pitchLabel(midi: u8, out: *[4]u8) []const u8 {
        const semi = midi % 12;
        const oct: i16 = @as(i16, midi / 12) - 1;
        const name = pitch_names[semi];
        if (name.len == 2) {
            return std.fmt.bufPrint(out, "{s}{d}", .{ name, @max(oct, 0) }) catch name;
        }
        return std.fmt.bufPrint(out, "{s}{d} ", .{ name, @max(oct, 0) }) catch name;
    }

    fn gridArea(self: PianoRoll, area: Rect) Rect {
        const top: u16 = @intFromBool(self.show_header and area.height >= 3);
        const gutter: u16 = if (self.show_keys and area.width >= 8) 4 else 0;
        return .init(
            area.x + gutter,
            area.y + top,
            area.width -| gutter,
            area.height -| top,
        );
    }

    /// Left/Right steps the playhead; Up/Down shifts the visible pitch window.
    pub fn handleKey(self: *PianoRoll, key: Key) bool {
        if (!self.focused) return false;
        const total_steps = std.math.clamp(self.steps, 1, 512);
        const cur = @min(self.playhead, total_steps - 1);
        if (key.is(.left) or key.matches('h', .{})) {
            self.playhead = cur -| 1;
            return true;
        }
        if (key.is(.right) or key.matches('l', .{})) {
            self.playhead = @min(cur + 1, total_steps - 1);
            return true;
        }
        if (key.is(.up) or key.matches('k', .{})) {
            self.base_pitch = @min(self.base_pitch +| 1, 116);
            return true;
        }
        if (key.is(.down) or key.matches('j', .{})) {
            self.base_pitch -|= 1;
            return true;
        }
        return false;
    }

    pub fn handleMouse(self: *PianoRoll, event: MouseEvent, area: Rect) bool {
        if (area.isEmpty() or !area.contains(event.position())) return false;
        if (event.action == .scroll_up) {
            self.base_pitch = @min(self.base_pitch +| 1, 116);
            return true;
        }
        if (event.action == .scroll_down) {
            self.base_pitch -|= 1;
            return true;
        }
        if (!event.isLeft(.press)) return false;
        const grid = self.gridArea(area);
        if (grid.isEmpty() or event.col < grid.x) return false;
        const total_steps = std.math.clamp(self.steps, 1, 512);
        self.playhead = @min(event.col - grid.x, total_steps - 1);
        return true;
    }

    pub fn render(self: PianoRoll, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        const meta = self.meta_style.over(self.style);
        const axis = self.axis_style.over(self.style);

        const total_steps = std.math.clamp(self.steps, 1, 512);
        const bar_len = std.math.clamp(self.steps_per_bar, 1, 64);
        const cur_step = @min(self.playhead, total_steps - 1);
        const base = @min(self.base_pitch, 120);

        if (self.show_header and area.height >= 3) {
            var hdr = rows.rowRect(area, 0);
            hdr = rows.rightFmt(hdr, 6, "step {d}/{d} · {d} notes", .{ cur_step + 1, total_steps, self.notes.len }, meta, buf);
            rows.cut(hdr, self.title, self.header_style.over(self.style), buf);
        }

        const grid = self.gridArea(area);
        if (grid.isEmpty()) return;
        const shown_steps = @min(grid.width, total_steps);

        var ry: u16 = 0;
        while (ry < grid.height) : (ry += 1) {
            const py = grid.y + ry;
            const pitch_offset: u8 = @intCast(@min(grid.height - 1 - ry, 127 - base));
            const pitch: u8 = base + pitch_offset;

            if (grid.x > area.x) {
                var lbl_buf: [4]u8 = undefined;
                const lbl = pitchLabel(pitch, &lbl_buf);
                const is_sharp = lbl.len >= 2 and lbl[1] == '#';
                _ = buf.setString(area.x, py, lbl, 3, if (is_sharp) meta else self.style);
                _ = buf.setCell(grid.x - 1, py, "│", axis);
            }

            var sx: u16 = 0;
            while (sx < shown_steps) : (sx += 1) {
                const px = grid.x + sx;
                const is_play = sx == cur_step;
                const is_bar = sx > 0 and (sx % bar_len == 0);
                const bg_glyph: []const u8 = if (is_play) "│" else if (is_bar) "┆" else "·";
                const bg_st = if (is_play) self.playhead_warning_style.over(self.style) else axis;
                _ = buf.setCell(px, py, bg_glyph, bg_st);
            }

            for (self.notes) |note| {
                if (note.pitch != pitch) continue;
                const n_len = std.math.clamp(note.length, 1, 512);
                const n_start = note.start;
                if (n_start >= shown_steps) continue;
                const n_end = @min(n_start +| n_len, shown_steps);
                const glyph: []const u8 = if (note.velocity >= 96) "█" else if (note.velocity >= 60) "▓" else "▒";
                const n_st = if (note.velocity >= 96)
                    self.loud_accent_style.over(self.style)
                else
                    self.soft_info_style.over(self.style);

                var nx = n_start;
                while (nx < n_end) : (nx += 1) {
                    const cell_st = if (nx == cur_step) self.playhead_warning_style.over(self.style) else n_st;
                    _ = buf.setCell(grid.x + nx, py, glyph, cell_st);
                }
            }
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "piano roll renders pitch gutter, bar dividers, velocity notes and playhead" {
    var roll: PianoRoll = .{
        .title = "Bell Chime",
        .steps = 12,
        .steps_per_bar = 4,
        .base_pitch = 60,
        .playhead = 4,
        .notes = &.{
            .{ .pitch = 64, .start = 4, .length = 4, .velocity = 110 },
            .{ .pitch = 62, .start = 2, .length = 2, .velocity = 75 },
            .{ .pitch = 60, .start = 0, .length = 4, .velocity = 110 },
        },
    };
    try expectRender(
        testing.allocator,
        26,
        6,
        roll,
        \\Bell … step 5/12 · 3 notes
        \\E4 │····████┆···
        \\D#4│····│···┆···
        \\D4 │··▓▓│···┆···
        \\C#4│····│···┆···
        \\C4 │████│···┆···
        ,
    );
    try testing.expect(roll.handleKey(.{ .code = .right }));
    try testing.expectEqual(@as(u16, 5), roll.playhead);
    try expectRender(testing.allocator, 0, 0, roll, "");
    try expectRender(testing.allocator, 1, 1, PianoRoll{}, "│");
}
