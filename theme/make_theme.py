#!/usr/bin/env python3
"""Builds the NieR-style COSMIC theme and the COSMIC Terminal colour scheme from one palette."""
import re, sys
from pathlib import Path

out = Path(__file__).resolve().parent
before = Path(sys.argv[1]).read_text()          # theme exported before the change: gives the exact file format

# palette measured from the official UI frames (platinumgames.com/official-blog/article/9624)
PANEL, PAPER, BUTTON, INK, RED = "#DAD4BB", "#CDC8B0", "#B4AF9A", "#4E4B42", "#CD664D"

palette = dict(
    bright_red="#9E3F28", bright_green="#4F5C2E", bright_orange="#8A4F22",
    gray_1=PAPER, gray_2=PANEL,
    neutral_0="#F1ECD9", neutral_1=PANEL, neutral_2=PAPER, neutral_3=BUTTON, neutral_4="#9C9784",
    neutral_5="#838070", neutral_6="#6C695C", neutral_7="#57544A", neutral_8=INK, neutral_9="#3F3D36",
    neutral_10="#2A2823",
    accent_blue="#4A5D6B", accent_indigo="#57544A", accent_purple="#6B4F63", accent_pink="#8A4F55",
    accent_red="#A4432B", accent_orange="#8A5A22", accent_yellow="#7A6420", accent_green="#56632F",
    accent_warm_grey="#6C695C",
    ext_warm_grey="#9C9784", ext_orange=RED, ext_yellow="#C2A24C", ext_blue="#7C93A0", ext_purple="#94788B",
    ext_pink="#B97C7C", ext_indigo="#7B8796",
)
theme = before.replace("palette: Dark((", "palette: Light((").replace('name: "cosmic-dark"', 'name: "nier-paper"')
for k, v in palette.items():
    theme, n = re.subn(rf'(\b{k}: )"#[0-9A-Fa-f]+"', rf'\g<1>"{v}FF"', theme); assert n == 1, k
theme, n = re.subn(r"(radius_\w+: )\([^)]*\)", r"\g<1>(0.0, 0.0, 0.0, 0.0)", theme); assert n == 6
def put(key, val):
    global theme
    theme, n = re.subn(rf"(?m)^(    {key}: ).*,$", lambda m: m.group(1) + val + ",", theme); assert n == 1, key
some = lambda c: f'Some("{c}FF")'
put("bg_color", some(PAPER)); put("primary_container_bg", some(PANEL)); put("secondary_container_bg", some("#C4BFA8"))
put("text_tint", some(INK)); put("neutral_tint", some(INK))
put("accent", some("#57544A")); put("success", some("#56632F")); put("warning", some("#8A6420")); put("destructive", some("#A4432B"))
put("window_hint", some(INK))
for k in ("frosted_windows", "frosted_system_interface", "frosted_panel", "frosted_applets"): put(k, "false")
theme = theme.replace('family: "Open Sans"', 'family: "JetBrainsMono Nerd Font"').replace('family: "Noto Sans Mono"', 'family: "JetBrainsMono Nerd Font"')
(out / "nier-paper.ron").write_text(theme)

normal = dict(black="#3F3D36", red="#9C3F28", green="#505D2A", yellow="#705617", blue="#4A5D6B", magenta="#6B4F63", cyan="#3A635E", white="#6C695C")
bright = dict(black="#57544A", red="#8C3520", green="#45521F", yellow="#664E12", blue="#384C5B", magenta="#593E51", cyan="#28524D", white="#4E4B42")
dim    = dict(black="#6C695C", red="#B25F49", green="#707C4A", yellow="#8F773A", blue="#657783", magenta="#836A7C", cyan="#577A75", white="#838070")
def block(d): return "(\n" + "".join(f'        {k}: "{v}",\n' for k, v in d.items()) + "    )"
term = f'''(
    name: "NieR Paper",
    foreground: "{INK}",
    background: "{PANEL}",
    cursor: "{INK}",
    bright_foreground: "#2A2823",
    dim_foreground: "#6C695C",
    normal: {block(normal)},
    bright: {block(bright)},
    dim: {block(dim)},
)'''
(out / "nier-term.ron").write_text(term + "\n")

def lum(h):
    c = [int(h[i:i+2], 16) / 255 for i in (1, 3, 5)]
    c = [x / 12.92 if x <= .04045 else ((x + .055) / 1.055) ** 2.4 for x in c]
    return .2126 * c[0] + .7152 * c[1] + .0722 * c[2]
def cr(a, b):
    a, b = sorted((lum(a), lum(b)), reverse=True); return (a + .05) / (b + .05)
print(f"text on panel {cr(INK, PANEL):.1f}, text on paper {cr(INK, PAPER):.1f}, light text on accent {cr(PANEL, '#57544A'):.1f}")
print("terminal on panel:", ", ".join(f"{k} {cr(v, PANEL):.1f}" for k, v in normal.items()))
