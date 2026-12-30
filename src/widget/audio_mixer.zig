//! `AudioMixer`: multi-channel audio level meters with mute and solo flags,
//! peak-hold markers, and fader volume percentages.

const bars = @import("../bars.zig");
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

pub const MixerAction = enum { mute, solo, volume_up, volume_down };

pub const MixerChannel = struct {
    name: []const u8,
    level: f64 = 0,
    peak: f64 = 0,
    volume_pct: u8 = 100,
    muted: bool = false,
    solo: bool = false,
};

pub const AudioMixer = struct {
    channels: []const MixerChannel = &.{},
    show_peaks: bool = true,
    show_volume: bool = true,
    selected: usize = 0,
    offset: usize = 0,
    request: ?Request = null,
    empty_text: []const u8 = "No audio channels",
    focused: bool = true,
    style: Style = .{},
    ok_success_style: Style = Style.default.withFg(.green),
    hot_warning_style: Style = Style.default.withFg(.yellow),
    clip_danger_style: Style = Style.default.withFg(.red).withBold(),
    peak_accent_style: Style = Style.default.withFg(.cyan).withBold(),
    unfilled_style: Style = Style.default.withDim(),
    meta_style: Style = Style.default.withDim(),
    selected_style: Style = Style.default.withReverse(),

    pub const Request = struct { action: MixerAction, index: usize };

    /// Pending channel action (`mute`, `solo`, `volume_up`, `volume_down`), once.
    pub fn takeRequest(self: *AudioMixer) ?Request {
        return rows.take(&self.request);
    }

    fn cleanUnit(v: f64) f64 {
        return if (std.math.isFinite(v)) std.math.clamp(v, 0, 1) else 0;
    }

    /// `m` mutes, `s` solos, and Left/Right adjusts the selected channel's fader.
    pub fn handleKey(self: *AudioMixer, key: Key, area: Rect) bool {
        if (!self.focused or self.channels.len == 0) return false;
        const cur = @min(self.selected, self.channels.len - 1);
        const act: ?MixerAction = if (key.matches('m', .{}))
            .mute
        else if (key.matches('s', .{}))
            .solo
        else if (key.is(.right) or key.matches('l', .{}) or key.matches('+', .{}))
            .volume_up
        else if (key.is(.left) or key.matches('h', .{}) or key.matches('-', .{}))
            .volume_down
        else
            null;
        if (act) |a| {
            self.request = .{ .action = a, .index = cur };
            return true;
        }
        return rows.handleKey(self, key, self.channels.len, area.height);
    }

    pub fn handleMouse(self: *AudioMixer, event: MouseEvent, area: Rect) bool {
        return rows.handleMouse(self, event, area, self.channels.len) != .none;
    }

    pub fn render(self: AudioMixer, area: Rect, buf: *Buffer) void {
        if (area.isEmpty()) return;
        buf.fill(area, " ", self.style);
        if (self.channels.len == 0) {
            rows.cut(rows.rowRect(area, 0), self.empty_text, self.meta_style.over(self.style), buf);
            return;
        }

        const name_w = @max(@as(u16, 6), rows.widest(self.channels, "name", @min(@as(u16, 14), area.width / 3)));
        var it = rows.visible(self, self.channels.len, area);
        while (it.next()) |row| {
            const ch = self.channels[row.index];
            const current = row.index == @min(self.selected, self.channels.len - 1);
            const base = rows.start(self, row.rect, current, buf);
            const meta = self.meta_style.over(base);
            const track = self.unfilled_style.over(base);

            var rest = rows.column(row.rect, ch.name, name_w, base, buf);

            const m_tag: []const u8 = if (ch.muted) "[M]" else " · ";
            const m_st = if (ch.muted) self.clip_danger_style.over(base) else meta;
            rest = rows.left(rest, m_tag, m_st, buf);

            const s_tag: []const u8 = if (ch.solo) "[S]" else " · ";
            const s_st = if (ch.solo) self.hot_warning_style.over(base) else meta;
            rest = rows.left(rest, s_tag, s_st, buf);
            rest = rows.skip(rest, 1);

            if (self.show_volume and rest.width >= 10) {
                var v_buf: [16]u8 = undefined;
                const v_str = std.fmt.bufPrint(&v_buf, "{d: >3}%", .{@min(ch.volume_pct, 100)}) catch "  0%";
                _ = buf.setString(rest.right() - 4, rest.y, v_str, 4, meta);
                rest = rows.first(rest, rest.width - 5);
            }
            if (rest.isEmpty()) continue;

            buf.fill(rest, "·", track);
            const lvl = if (ch.muted) 0 else cleanUnit(ch.level);
            const pk = cleanUnit(ch.peak);
            const meter_st = if (lvl >= 0.9)
                self.clip_danger_style.over(base)
            else if (lvl >= 0.7)
                self.hot_warning_style.over(base)
            else
                self.ok_success_style.over(base);

            const eighths: u32 = @as(u32, rest.width) * 8;
            const fill: u32 = @intFromFloat(@round(lvl * @as(f64, @floatFromInt(eighths))));
            if (fill > 0) bars.draw(buf, rest, .right, 0, fill, meter_st);

            if (self.show_peaks and pk > 0 and rest.width > 1) {
                const pk_col: u16 = @intFromFloat(@round(pk * @as(f64, @floatFromInt(rest.width - 1))));
                const filled_cols: u16 = @intCast((fill + 7) / 8);
                if (pk_col >= filled_cols) {
                    _ = buf.setString(rest.x + pk_col, rest.y, "│", 1, self.peak_accent_style.over(base));
                }
            }
        }
    }
};

const testing = std.testing;
const expectRender = @import("../testing.zig").expectRender;

test "audio mixer renders meters, peak hold, mute/solo flags and volume" {
    var mixer: AudioMixer = .{
        .channels = &.{
            .{ .name = "dining", .level = 0.5, .peak = 0.9, .volume_pct = 80, .solo = true },
            .{ .name = "patio", .level = 0.6, .peak = 0.7, .volume_pct = 50, .muted = true },
        },
    };
    try expectRender(
        testing.allocator,
        35,
        2,
        mixer,
        \\dining  · [S] ████████······│·  80%
        \\patio  [M] ·  ···········│····  50%
        ,
    );
    const area: Rect = .init(0, 0, 35, 2);
    try testing.expect(mixer.handleKey(.{ .code = .{ .char = 'm' } }, area));
    const req = mixer.takeRequest().?;
    try testing.expectEqual(MixerAction.mute, req.action);
    try expectRender(testing.allocator, 0, 0, mixer, "");
    try expectRender(testing.allocator, 1, 1, AudioMixer{}, "N");
}
