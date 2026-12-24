"""Draw the easynote logo and export every icon the app needs.

The logo: an exercise book covered in striped blue paper, with a white label
and a stroke of yellow highlighter, on a violet tile. SVG masters are written
to assets/icon/, PNGs are rendered with CairoSVG.

    uv run --no-project --with cairosvg tool/make_icons.py
"""
from pathlib import Path

import cairosvg

ROOT = Path(__file__).resolve().parent.parent
ICON = ROOT / "assets/icon"
RES = ROOT / "android/app/src/main/res"

TILE, BLUE, STRIPE, LABEL, MARKER, INK = "#25285A", "#2F5BD0", "#6F90E8", "#FFFFFF", "#FFE45C", "#1B1C3A"
TURN = 'transform="rotate(-7 512 512)"'


def stripes(color: str) -> str:
    lines = "".join(f'<path d="M{x} 840 L{x + 660} 180"/>' for x in range(-400, 900, 104))
    return (f'<clipPath id="book"><rect x="262" y="186" width="500" height="652" rx="46"/></clipPath>'
            f'<g clip-path="url(#book)" stroke="{color}" stroke-width="40">{lines}</g>')


def book() -> str:
    """The book, drawn in a 1024 box centred on (512, 512)."""
    return f"""
  <g {TURN}>
    <rect x="262" y="186" width="500" height="652" rx="46" fill="{BLUE}"/>
    {stripes(STRIPE)}
    <rect x="326" y="292" width="372" height="250" rx="20" fill="{LABEL}"/>
    <rect x="364" y="338" width="250" height="72" rx="10" fill="{MARKER}"/>
    <path d="M378 374 H590" stroke="{INK}" stroke-width="26" stroke-linecap="round"/>
    <path d="M378 474 H646" stroke="{INK}" stroke-width="18" stroke-linecap="round"/>
  </g>"""


def mono_book() -> str:
    """Single-colour version for Android themed icons: a light cover, a full
    label with its lines cut out."""
    return f"""
  <g {TURN}>
    <rect x="262" y="186" width="500" height="652" rx="46" fill="#000" fill-opacity="0.45"/>
    <path fill="#000" fill-rule="evenodd" d="M346 292 H678 a20 20 0 0 1 20 20 V522 a20 20 0 0 1 -20 20
      H346 a20 20 0 0 1 -20 -20 V312 a20 20 0 0 1 20 -20 Z M378 361 V387 H604 V361 Z M378 465 V483 H646 V465 Z"/>
  </g>"""


def svg(body: str, background: bool) -> str:
    tile = f'<rect width="1024" height="1024" rx="230" fill="{TILE}"/>' if background else ""
    return (f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 1024 1024" '
            f'width="1024" height="1024">{tile}{body}\n</svg>\n')


def scaled(body: str, scale: float) -> str:
    """Shrink the drawing about the centre (adaptive icons crop to a safe zone)."""
    return f'<g transform="translate(512 512) scale({scale}) translate(-512 -512)">{body}</g>'


def export(src: Path, out: Path, px: int) -> None:
    out.parent.mkdir(parents=True, exist_ok=True)
    cairosvg.svg2png(url=str(src), write_to=str(out), output_width=px, output_height=px)


def main() -> None:
    ICON.mkdir(parents=True, exist_ok=True)
    full = ICON / "easynote.svg"
    full.write_text(svg(book(), background=True))
    # Adaptive-icon layers: the launcher keeps the central 72 of 108 dp and
    # may mask it to a circle, so the book shrinks to stay inside.
    fg = ICON / "easynote-foreground.svg"
    fg.write_text(svg(scaled(book(), 0.74), background=False))
    mono = ICON / "easynote-monochrome.svg"
    mono.write_text(svg(scaled(mono_book(), 0.74), background=False))

    export(full, ICON / "easynote.png", 512)
    for name, px in {"mdpi": 48, "hdpi": 72, "xhdpi": 96, "xxhdpi": 144, "xxxhdpi": 192}.items():
        export(full, RES / f"mipmap-{name}/ic_launcher.png", px)
        layer = round(px * 108 / 48)
        export(fg, RES / f"mipmap-{name}/ic_launcher_foreground.png", layer)
        export(mono, RES / f"mipmap-{name}/ic_launcher_monochrome.png", layer)

    (RES / "mipmap-anydpi-v26").mkdir(exist_ok=True)
    (RES / "mipmap-anydpi-v26/ic_launcher.xml").write_text("""<?xml version="1.0" encoding="utf-8"?>
<adaptive-icon xmlns:android="http://schemas.android.com/apk/res/android">
    <background android:drawable="@color/ic_launcher_background" />
    <foreground android:drawable="@mipmap/ic_launcher_foreground" />
    <monochrome android:drawable="@mipmap/ic_launcher_monochrome" />
</adaptive-icon>
""")
    (RES / "values/colors.xml").write_text(f"""<?xml version="1.0" encoding="utf-8"?>
<resources>
    <color name="ic_launcher_background">{TILE}</color>
</resources>
""")


if __name__ == "__main__":
    main()
