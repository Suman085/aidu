#!/usr/bin/env python3
"""Puts a real run of aidu on this Mac into the README: the picture, its description and the example.

Usage: swift build -c release && Scripts/picture.py
"""

import html
import pathlib
import re
import subprocess
import sys

ROOT = pathlib.Path(__file__).resolve().parent.parent
CELL, LINE, LEFT, TOP, SIZE, WIDTH = 8.6, 21, 26, 62, 14, 720
PLAIN, BAR = "0", "36"
COLORS = {PLAIN: "#d5d9e0", "1": "#ffffff", "2": "#8d95a3", BAR: "#4cc2d8"}
EIGHTHS = {"█": 8, "▉": 7, "▊": 6, "▋": 5, "▌": 4, "▍": 3, "▎": 2, "▏": 1}


def run(columns, *arguments):
    """What aidu prints in a terminal, once its notice is gone, with English numbers on any Mac."""
    aidu = ROOT / ".build/release/aidu"
    command = [sys.executable, ROOT / "Scripts/in-terminal.py", str(columns), aidu, *arguments]
    seen = subprocess.run(command, capture_output=True, text=True, check=True).stdout
    return re.sub(r"(\d),(\d)", r"\1.\2", seen.split("\x1b[K")[-1].replace("\r", ""))


def without_colors(text):
    return re.sub(r"\x1b\[\d+m", "", text)


def shape(column, row, style, words):
    """A piece of a line, as wide as in a terminal whatever font the reader has. A bar becomes a
    rectangle, because most fonts leave gaps between blocks."""
    column += len(words) - len(words.lstrip())
    words = words.strip()
    x, y = LEFT + column * CELL, TOP + row * LINE
    if words[0] in EIGHTHS:
        width = sum(EIGHTHS[block] for block in words) / 8 * CELL
        return f'<rect x="{x:.1f}" y="{y - 11}" width="{width:.1f}" height="13" rx="2" fill="{COLORS[BAR]}"/>'
    weight = ' font-weight="600"' if style == "1" else ""
    return (f'<text x="{x:.1f}" y="{y}" textLength="{len(words) * CELL:.1f}" fill="{COLORS[style]}"{weight}>'
            f"{html.escape(words)}</text>")


def picture(text):
    lines = ("\x1b[2m$\x1b[0m aidu\n" + text.rstrip("\n")).split("\n")
    shapes = []
    for row, line in enumerate(lines):
        column, style = 0, PLAIN
        for piece in re.split(r"(\x1b\[\d+m)", line):
            if piece.startswith("\x1b"):
                style = piece[2:-1]
            elif piece:
                if piece.strip():
                    shapes.append(shape(column, row, style, piece))
                column += len(piece)
    height = TOP + (len(lines) - 1) * LINE + 20
    buttons = "".join(f'<circle cx="{22 + 20 * place}" cy="21" r="6" fill="{color}"/>'
                      for place, color in enumerate(["#ff5f57", "#febc2e", "#28c840"]))
    return "\n".join([
        f'<svg xmlns="http://www.w3.org/2000/svg" width="{WIDTH}" height="{height}" viewBox="0 0 {WIDTH} {height}" role="img" '
        f'aria-label="{html.escape(without_colors(lines[1]))}" '
        f'font-family="ui-monospace, SFMono-Regular, Menlo, Consolas, monospace" font-size="{SIZE}">',
        f'<rect x=".5" y=".5" width="{WIDTH - 1}" height="{height - 1}" rx="10" fill="#15181e" stroke="#343a46"/>',
        buttons, *shapes, "</svg>", "",
    ])


def description(text):
    title = re.match(r"(.+ on this Mac), (.+ of its disk)\.", text)
    rows = [f"{name} {size}" for name, size in re.findall(r"^  (.+?) +([\d.]+ [TGM]B)  \S", text, re.M)]
    notes = "".join(f" {note}" for note in re.findall(r"^.+ of it is caches and temporary files\.$", text, re.M))
    return f"aidu in a terminal. {title[1]}, {title[2]}: {', '.join(rows[:-1])}, and {rows[-1]}.{notes}"


def total(text):
    return re.search(r"Claude +(?:takes )?([\d.]+ [TGM]B)", text)[1]


for _ in range(6):  # until both runs saw the same, because Claude may be at work meanwhile
    overview, claude = run(80), without_colors(run(68, "claude"))
    if total(without_colors(overview)) == total(claude):
        break
else:
    sys.exit("Claude's size changes too fast right now. Try again later.")

(ROOT / "docs/aidu.svg").write_text(picture(overview))
readme = (ROOT / "README.md").read_text()
readme, pictures = re.subn(r'(<img src="docs/aidu\.svg"[^>]* alt=")[^"]*', lambda found: found[1] + description(without_colors(overview)), readme)
example = "\n\n".join(claude.split("\n\n")[:4]).rstrip()  # the title and the three biggest parts
readme, examples = re.subn(r"```\nClaude takes .*?\n```", lambda _: f"```\n{example}\n```", readme, flags=re.S)
assert (pictures, examples) == (1, 1), "The README has changed. Change this script with it."
(ROOT / "README.md").write_text(readme)
print(description(without_colors(overview)))
