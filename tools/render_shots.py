#!/usr/bin/env python3
"""Turn widget_shots NDJSON into PNG screenshots."""

from __future__ import annotations

import json
import sys
from pathlib import Path

try:
    from PIL import Image, ImageDraw, ImageFont
except ImportError as exc:
    raise SystemExit("render_shots.py needs Pillow: pip install pillow") from exc

FONT_CANDIDATES = [
    Path("/Users/david/Library/Fonts/DejaVuSansMono.ttf"),
    Path("/usr/share/fonts/truetype/dejavu/DejaVuSansMono.ttf"),
    Path("/System/Library/Fonts/Menlo.ttc"),
]
BOLD_CANDIDATES = [
    Path("/Users/david/Library/Fonts/DejaVuSansMono-Bold.ttf"),
    Path("/usr/share/fonts/truetype/dejavu/DejaVuSansMono-Bold.ttf"),
    Path("/System/Library/Fonts/Menlo.ttc"),
]

PALETTE = {
    "default": None,
    "black": (0, 0, 0),
    "red": (205, 49, 49),
    "green": (13, 188, 121),
    "yellow": (229, 229, 16),
    "blue": (36, 114, 200),
    "magenta": (188, 63, 188),
    "cyan": (17, 168, 205),
    "white": (229, 229, 229),
    "bright_black": (102, 102, 102),
    "bright_red": (241, 76, 76),
    "bright_green": (35, 209, 139),
    "bright_yellow": (245, 245, 67),
    "bright_blue": (59, 142, 234),
    "bright_magenta": (214, 112, 214),
    "bright_cyan": (41, 184, 219),
    "bright_white": (255, 255, 255),
}

DEFAULT_FG = (208, 208, 208)
DEFAULT_BG = (28, 28, 28)
PAD = 10
FONT_SIZE = 18

# Modifier bits matching zui.Modifier.
BOLD = 1 << 0
DIM = 1 << 1
ITALIC = 1 << 2
UNDERLINE = 1 << 3
REVERSE = 1 << 5
HIDDEN = 1 << 6
CROSSED = 1 << 7


def first_font(paths: list[Path]) -> Path:
    for path in paths:
        if path.exists():
            return path
    raise SystemExit("no monospace font found")


def parse_color(value: str, default: tuple[int, int, int]) -> tuple[int, int, int]:
    if value == "default":
        return default
    if value in PALETTE and PALETTE[value] is not None:
        return PALETTE[value]
    if value.startswith("#") and len(value) == 7:
        return tuple(int(value[i : i + 2], 16) for i in (1, 3, 5))
    if value.startswith("i"):
        return indexed_color(int(value[1:]))
    return default


def indexed_color(index: int) -> tuple[int, int, int]:
    if index < 16:
        names = [
            "black",
            "red",
            "green",
            "yellow",
            "blue",
            "magenta",
            "cyan",
            "white",
            "bright_black",
            "bright_red",
            "bright_green",
            "bright_yellow",
            "bright_blue",
            "bright_magenta",
            "bright_cyan",
            "bright_white",
        ]
        return PALETTE[names[index]]
    if index < 232:
        n = index - 16
        levels = [0, 95, 135, 175, 215, 255]
        return (levels[n // 36], levels[(n // 6) % 6], levels[n % 6])
    gray = 8 + (index - 232) * 10
    return (gray, gray, gray)


def dim(color: tuple[int, int, int], bg: tuple[int, int, int]) -> tuple[int, int, int]:
    return tuple((c + b) // 2 for c, b in zip(color, bg))


def paint_block(draw: ImageDraw.ImageDraw, x: int, y: int, cw: int, ch: int, glyph: str, fg) -> bool:
    """Draw a block-element glyph as a filled rectangle. Return True if handled."""
    if not glyph:
        return False
    cp = ord(glyph[0])
    if cp == 0x2588:  # █
        draw.rectangle((x, y, x + cw - 1, y + ch - 1), fill=fg)
        return True
    if cp == 0x2580:  # ▀
        draw.rectangle((x, y, x + cw - 1, y + ch // 2 - 1), fill=fg)
        return True
    if 0x2581 <= cp <= 0x2587:  # ▁-▇
        fill_h = max(1, round(ch * (cp - 0x2580) / 8))
        draw.rectangle((x, y + ch - fill_h, x + cw - 1, y + ch - 1), fill=fg)
        return True
    if cp == 0x2584:  # ▄
        draw.rectangle((x, y + ch // 2, x + cw - 1, y + ch - 1), fill=fg)
        return True
    if cp == 0x258C:  # ▌
        draw.rectangle((x, y, x + cw // 2 - 1, y + ch - 1), fill=fg)
        return True
    if 0x2589 <= cp <= 0x258F:  # ▉-▏ left blocks
        fill_w = max(1, round(cw * (0x2590 - cp) / 8))
        draw.rectangle((x, y, x + fill_w - 1, y + ch - 1), fill=fg)
        return True
    if cp == 0x2590:  # ▐
        draw.rectangle((x + cw // 2, y, x + cw - 1, y + ch - 1), fill=fg)
        return True
    if cp == 0x2594:  # ▔
        fill_h = max(1, round(ch / 8))
        draw.rectangle((x, y, x + cw - 1, y + fill_h - 1), fill=fg)
        return True
    if cp == 0x2595:  # ▕
        fill_w = max(1, round(cw / 8))
        draw.rectangle((x + cw - fill_w, y, x + cw - 1, y + ch - 1), fill=fg)
        return True
    if cp in (0x2591, 0x2592, 0x2593):  # ░▒▓
        density = {0x2591: 0.25, 0x2592: 0.5, 0x2593: 0.75}[cp]
        shade = tuple(int(b + (f - b) * density) for f, b in zip(fg, (0, 0, 0)))
        draw.rectangle((x, y, x + cw - 1, y + ch - 1), fill=shade)
        return True
    return False


# up, down, left, right, weight (1 light, 2 heavy, 3 double), rounded
BOX = {
    "─": (0, 0, 1, 1, 1, 0),
    "━": (0, 0, 1, 1, 2, 0),
    "│": (1, 1, 0, 0, 1, 0),
    "┃": (1, 1, 0, 0, 2, 0),
    "┌": (0, 1, 0, 1, 1, 0),
    "┐": (0, 1, 1, 0, 1, 0),
    "└": (1, 0, 0, 1, 1, 0),
    "┘": (1, 0, 1, 0, 1, 0),
    "╭": (0, 1, 0, 1, 1, 1),
    "╮": (0, 1, 1, 0, 1, 1),
    "╰": (1, 0, 0, 1, 1, 1),
    "╯": (1, 0, 1, 0, 1, 1),
    "┏": (0, 1, 0, 1, 2, 0),
    "┓": (0, 1, 1, 0, 2, 0),
    "┗": (1, 0, 0, 1, 2, 0),
    "┛": (1, 0, 1, 0, 2, 0),
    "═": (0, 0, 1, 1, 3, 0),
    "║": (1, 1, 0, 0, 3, 0),
    "╔": (0, 1, 0, 1, 3, 0),
    "╗": (0, 1, 1, 0, 3, 0),
    "╚": (1, 0, 0, 1, 3, 0),
    "╝": (1, 0, 1, 0, 3, 0),
    "├": (1, 1, 0, 1, 1, 0),
    "┤": (1, 1, 1, 0, 1, 0),
    "┬": (0, 1, 1, 1, 1, 0),
    "┴": (1, 0, 1, 1, 1, 0),
    "┼": (1, 1, 1, 1, 1, 0),
}


def paint_box(draw: ImageDraw.ImageDraw, x: int, y: int, cw: int, ch: int, glyph: str, fg) -> bool:
    spec = BOX.get(glyph)
    if spec is None:
        return False
    up, down, left, right, weight, rounded = spec
    cx = x + cw // 2
    cy = y + ch // 2
    stroke = 2 if weight == 2 else 1

    def hline(x0: int, x1: int, yy: int) -> None:
        draw.line((x0, yy, x1, yy), fill=fg, width=stroke)

    def vline(xx: int, y0: int, y1: int) -> None:
        draw.line((xx, y0, xx, y1), fill=fg, width=stroke)

    if weight == 3:
        gap = 2
        if left:
            hline(x, cx + (0 if right else 0), cy - gap)
            hline(x, cx, cy + gap)
        if right:
            hline(cx, x + cw - 1, cy - gap)
            hline(cx, x + cw - 1, cy + gap)
        if up:
            vline(cx - gap, y, cy)
            vline(cx + gap, y, cy)
        if down:
            vline(cx - gap, cy, y + ch - 1)
            vline(cx + gap, cy, y + ch - 1)
        if left and up:
            hline(x, cx - gap, cy - gap)
            vline(cx - gap, y, cy - gap)
            hline(x, cx + gap, cy + gap)
            vline(cx + gap, y, cy + gap)
        if right and up:
            hline(cx + gap, x + cw - 1, cy - gap)
            vline(cx + gap, y, cy - gap)
            hline(cx - gap, x + cw - 1, cy + gap)
            vline(cx - gap, y, cy + gap)
        if left and down:
            hline(x, cx - gap, cy + gap)
            vline(cx - gap, cy + gap, y + ch - 1)
            hline(x, cx + gap, cy - gap)
            vline(cx + gap, cy - gap, y + ch - 1)
        if right and down:
            hline(cx + gap, x + cw - 1, cy + gap)
            vline(cx + gap, cy + gap, y + ch - 1)
            hline(cx - gap, x + cw - 1, cy - gap)
            vline(cx - gap, cy - gap, y + ch - 1)
        return True

    if rounded:
        r = min(cw, ch) // 2
        if glyph == "╭":
            draw.arc((cx, cy, cx + 2 * r, cy + 2 * r), 180, 270, fill=fg, width=stroke)
            vline(cx, cy + r, y + ch - 1)
            hline(cx + r, x + cw - 1, cy)
        elif glyph == "╮":
            draw.arc((cx - 2 * r, cy, cx, cy + 2 * r), 270, 360, fill=fg, width=stroke)
            vline(cx, cy + r, y + ch - 1)
            hline(x, cx - r, cy)
        elif glyph == "╰":
            draw.arc((cx, cy - 2 * r, cx + 2 * r, cy), 90, 180, fill=fg, width=stroke)
            vline(cx, y, cy - r)
            hline(cx + r, x + cw - 1, cy)
        elif glyph == "╯":
            draw.arc((cx - 2 * r, cy - 2 * r, cx, cy), 0, 90, fill=fg, width=stroke)
            vline(cx, y, cy - r)
            hline(x, cx - r, cy)
        return True

    if left:
        hline(x, cx, cy)
    if right:
        hline(cx, x + cw - 1, cy)
    if up:
        vline(cx, y, cy)
    if down:
        vline(cx, cy, y + ch - 1)
    return True


def paint_braille(draw: ImageDraw.ImageDraw, x: int, y: int, cw: int, ch: int, glyph: str, fg) -> bool:
    if not glyph:
        return False
    cp = ord(glyph[0])
    if not (0x2800 <= cp <= 0x28FF):
        return False
    bits = cp - 0x2800
    dots = (
        (0, 0, 0),
        (0, 1, 1),
        (0, 2, 2),
        (1, 0, 3),
        (1, 1, 4),
        (1, 2, 5),
        (0, 3, 6),
        (1, 3, 7),
    )
    r = max(1, min(cw, ch) // 8)
    for dx, dy, bit in dots:
        if bits & (1 << bit):
            px = x + (cw * (dx * 2 + 1)) // 4
            py = y + (ch * (dy * 2 + 1)) // 8
            draw.ellipse((px - r, py - r, px + r, py + r), fill=fg)
    return True


def paint_symbol(draw: ImageDraw.ImageDraw, x: int, y: int, cw: int, ch: int, glyph: str, fg) -> bool:
    if glyph == "●":
        m = max(2, min(cw, ch) // 4)
        draw.ellipse((x + m, y + m, x + cw - m - 1, y + ch - m - 1), fill=fg)
        return True
    if glyph == "○":
        m = max(2, min(cw, ch) // 4)
        draw.ellipse((x + m, y + m, x + cw - m - 1, y + ch - m - 1), outline=fg)
        return True
    if glyph == "•":
        m = max(3, min(cw, ch) // 3)
        draw.ellipse((x + m, y + m, x + cw - m - 1, y + ch - m - 1), fill=fg)
        return True
    return False


def render_frame(frame: dict, font: ImageFont.FreeTypeFont, bold: ImageFont.FreeTypeFont) -> Image.Image:
    cw = int(round(font.getlength("M")))
    ascent, descent = font.getmetrics()
    ch = ascent + descent + 2
    width = frame["w"]
    height = frame["h"]
    img = Image.new("RGB", (width * cw + PAD * 2, height * ch + PAD * 2), DEFAULT_BG)
    draw = ImageDraw.Draw(img)
    cells = frame["cells"]

    for row in range(height):
        for col in range(width):
            cell = cells[row * width + col]
            if cell["w"] == 0:
                continue
            fg = parse_color(cell["fg"], DEFAULT_FG)
            bg = parse_color(cell["bg"], DEFAULT_BG)
            mods = cell["m"]
            if mods & REVERSE:
                fg, bg = bg, fg
            if mods & DIM:
                fg = dim(fg, bg)
            span = 2 if cell["w"] == 2 else 1
            x = PAD + col * cw
            y = PAD + row * ch
            draw.rectangle((x, y, x + cw * span - 1, y + ch - 1), fill=bg)
            glyph = cell["t"]
            if mods & HIDDEN or glyph in ("", " "):
                continue
            face = bold if mods & BOLD else font
            painted = (
                paint_block(draw, x, y, cw * span, ch, glyph, fg)
                or paint_box(draw, x, y, cw * span, ch, glyph, fg)
                or paint_braille(draw, x, y, cw * span, ch, glyph, fg)
                or paint_symbol(draw, x, y, cw * span, ch, glyph, fg)
            )
            if not painted:
                draw.text((x, y + 1), glyph, font=face, fill=fg)
            if mods & UNDERLINE:
                draw.line((x, y + ch - 2, x + cw * span - 1, y + ch - 2), fill=fg)
            if mods & CROSSED:
                mid = y + ch // 2
                draw.line((x, mid, x + cw * span - 1, mid), fill=fg)
    return img


def main() -> None:
    if len(sys.argv) != 3:
        raise SystemExit("usage: render_shots.py FRAMES.ndjson OUT_DIR")
    src = Path(sys.argv[1])
    out = Path(sys.argv[2])
    out.mkdir(parents=True, exist_ok=True)

    font = ImageFont.truetype(str(first_font(FONT_CANDIDATES)), FONT_SIZE)
    bold = ImageFont.truetype(str(first_font(BOLD_CANDIDATES)), FONT_SIZE)

    for line in src.read_text().splitlines():
        if not line.strip():
            continue
        frame = json.loads(line)
        image = render_frame(frame, font, bold)
        dest = out / f"{frame['name']}.png"
        image.save(dest)
        print(dest)


if __name__ == "__main__":
    main()
