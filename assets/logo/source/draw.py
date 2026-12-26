"""Draws the icon, the start picture and the name as SVG: everything about how they look
is in here. tools/logo.sh runs it and has Godot make pictures of what comes out."""
import pathlib
import random
import sys

OUT = pathlib.Path(sys.argv[1])

# The letters, as strokes in a box 60 wide and 100 high.
LETTERS = {
    "J": ("M52,0 V66 Q52,92 28,92 Q6,92 6,66 V60", 60),
    "O": ("M8,34 Q8,8 32,8 Q56,8 56,34 V66 Q56,92 32,92 Q8,92 8,66 Z", 64),
    "Y": ("M6,0 V26 Q6,52 30,52 Q54,52 54,26 V0 M30,52 V100", 60),
    "R": ("M8,100 V8 H32 Q54,8 54,31 Q54,54 32,54 H8 M30,54 L54,100", 62),
    "I": ("M8,0 V100", 16),
    "D": ("M8,8 H26 Q56,8 56,38 V62 Q56,92 26,92 H8 Z", 64),
    "E": ("M54,8 H8 V92 H54 M8,50 H46", 58),
}


def word(text, x, y, scale, colour, shadow=None):
    out, at = [], 0
    for ch in text:
        path, wide = LETTERS[ch]
        out.append('<path transform="translate(%g,0)" d="%s"/>' % (at, path))
        at += wide + 15
    body = "".join(out)
    group = '<g transform="translate(%g,%g) scale(%g) skewX(-12)" fill="none" stroke="%s" stroke-width="16" stroke-linejoin="round">%s</g>'
    drawn = group % (x, y, scale, colour, body)
    if shadow:
        drawn = group % (x + 5 * scale, y + 7 * scale, scale, shadow, body) + drawn
    return drawn, (at - 15) * scale


SKY = """<linearGradient id="sky" x1="0" y1="0" x2="0" y2="1">
<stop offset="0" stop-color="#0c2a36"/><stop offset="0.45" stop-color="#2f6672"/>
<stop offset="0.8" stop-color="#e58a4a"/><stop offset="1" stop-color="#f7c877"/></linearGradient>
<linearGradient id="road" x1="0" y1="0" x2="0" y2="1">
<stop offset="0" stop-color="#3b4348"/><stop offset="1" stop-color="#161d21"/></linearGradient>"""


def car(cx, base, w):
    """From behind, w wide, standing on base."""
    u = w / 100.0
    p = lambda pts: " ".join("%g,%g" % (cx + x * u, base + y * u) for x, y in pts)
    rect = lambda x, y, a, b, r, col: '<rect x="%g" y="%g" width="%g" height="%g" rx="%g" fill="%s"/>' % (cx + x * u, base + y * u, a * u, b * u, r * u, col)
    return "".join([
        '<ellipse cx="%g" cy="%g" rx="%g" ry="%g" fill="#0b1013" opacity="0.6"/>' % (cx, base, 58 * u, 7 * u),
        rect(-45, -16, 17, 17, 4, "#0d1215"), rect(28, -16, 17, 17, 4, "#0d1215"),
        '<polygon points="%s" fill="#a92f2a"/>' % p([(-36, -36), (-27, -61), (27, -61), (36, -36)]),
        '<polygon points="%s" fill="#12232a"/>' % p([(-30, -38), (-23, -57), (23, -57), (30, -38)]),
        '<polygon points="%s" fill="#35606b"/>' % p([(-30, -38), (-23, -57), (-6, -57), (-18, -38)]),
        '<polygon points="%s" fill="#d8453a"/>' % p([(-46, -37), (46, -37), (50, -29), (50, -10), (-50, -10), (-50, -29)]),
        '<polygon points="%s" fill="#ee6a54"/>' % p([(-46, -37), (46, -37), (48, -33), (-48, -33)]),
        rect(-50, -12, 100, 7, 3, "#5d201f"),
        rect(-46, -29, 23, 10, 2, "#ffd98a"), rect(23, -29, 23, 10, 2, "#ffd98a"),
        rect(-46, -29, 15, 10, 2, "#ff5a3c"), rect(31, -29, 15, 10, 2, "#ff5a3c"),
        rect(-13, -27, 26, 9, 1.5, "#f2ead8"),
    ])


def skyline(seed, x0, x1, base, low, high, wide, colour, lights):
    r = random.Random(seed)
    out, x = [], x0
    while x < x1:
        w = r.uniform(wide * 0.6, wide * 1.3)
        h = r.uniform(low, high)
        out.append('<rect x="%.0f" y="%.0f" width="%.0f" height="%.0f" fill="%s"/>' % (x, base - h, w + 1, h, colour))
        if lights:
            step = wide / 6.0
            for k in range(int(h / step) - 1):
                for m in range(int(w / step) - 1):
                    if r.random() < 0.28:
                        out.append('<rect x="%.0f" y="%.0f" width="%.0f" height="%.0f" fill="%s"/>' % (x + (m + 0.7) * step, base - h + (k + 0.7) * step, step * 0.45, step * 0.5, r.choice(lights)))
        x += w + r.choice([0, 0, wide * 0.15])
    return "".join(out)


def scene(w, h, horizon, middle, size, road_top, road_bottom, dashes):
    sun = size * 0.95
    out = ['<rect width="%g" height="%g" fill="url(#sky)"/>' % (w, horizon)]
    out.append('<circle cx="%g" cy="%g" r="%g" fill="#ffd98a"/>' % (middle, horizon - sun * 0.42, sun))
    out.append(skyline(5, 0, w, horizon, h * 0.05, h * 0.22, w * 0.045, "#1f4a55", None))
    # In front, apart from where the road and the sun are.
    gap = size * 1.15
    out.append(skyline(11, 0, middle - gap, horizon, h * 0.10, h * 0.34, w * 0.07, "#10272f", ["#ffd98a", "#f0a848", "#7fc4c0"]))
    out.append(skyline(23, middle + gap, w, horizon, h * 0.10, h * 0.34, w * 0.07, "#10272f", ["#ffd98a", "#f0a848", "#7fc4c0"]))
    out.append('<rect y="%g" width="%g" height="%g" fill="#17343a"/>' % (horizon, w, h - horizon))
    out.append('<polygon points="%g,%g %g,%g %g,%g %g,%g" fill="url(#road)"/>' % (middle - road_top, horizon, middle + road_top, horizon, middle + road_bottom, h, middle - road_bottom, h))
    for s in (-1, 1):
        out.append('<polygon points="%g,%g %g,%g %g,%g %g,%g" fill="#d9d2be"/>' % (
            middle + s * road_top * 0.93, horizon, middle + s * road_top * 0.86, horizon, middle + s * road_bottom * 0.86, h, middle + s * road_bottom * 0.93, h))
    n = dashes
    for k in range(n):
        a, b = ((k + 0.15) / n) ** 2.0, ((k + 0.65) / n) ** 2.0
        ya, yb = horizon + (h - horizon) * a, horizon + (h - horizon) * b
        wa, wb = (road_top + (road_bottom - road_top) * a) * 0.035, (road_top + (road_bottom - road_top) * b) * 0.035
        out.append('<polygon points="%g,%g %g,%g %g,%g %g,%g" fill="#f0a848"/>' % (middle - wa, ya, middle + wa, ya, middle + wb, yb, middle - wb, yb))
    return "".join(out)


def svg(w, h, body, defs=SKY):
    return '<svg xmlns="http://www.w3.org/2000/svg" width="%d" height="%d" viewBox="0 0 %d %d"><defs>%s</defs>%s</svg>' % (w, h, w, h, defs, body)


# The icon: rounded, with the room around it that a Mac expects.
clip = SKY + '<clipPath id="round"><rect width="824" height="824" rx="184"/></clipPath>'
inside = scene(824, 824, 470, 412, 300, 70, 470, 6) + car(412, 716, 520)
(OUT / "icon.svg").write_text(svg(1024, 1024, '<g transform="translate(100,100)"><g clip-path="url(#round)">%s</g></g>' % inside, clip))

# The start picture: room below for the line that says what it is doing.
W, H = 1920, 1080
name, wide = word("JOYRIDE", 0, 0, 2.6, "#fff4dc")
x = (W - wide) / 2 + 25
name, _ = word("JOYRIDE", x, 120, 2.6, "#fff4dc", "#0c2a36")
floor = '<linearGradient id="floor" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#0d1719" stop-opacity="0"/><stop offset="0.55" stop-color="#0d1719" stop-opacity="0.92"/><stop offset="1" stop-color="#0d1719"/></linearGradient>'
body = scene(W, H, 620, W / 2, 250, 60, 900, 7) + car(W / 2, 850, 330) + '<rect y="800" width="%d" height="280" fill="url(#floor)"/>' % W + name
(OUT / "start.svg").write_text(svg(W, H, body, SKY + floor))

# The name alone, for the menu.
name, wide = word("JOYRIDE", 24, 6, 1.2, "#f0a848")
(OUT / "title.svg").write_text(svg(int(wide) + 34, 134, name, ""))
