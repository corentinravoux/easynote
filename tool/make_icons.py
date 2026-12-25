"""Draw the easynote logo and export every icon the app needs.

The logo: a white sheet with a title, a ticked box and two lines, on a slate
tile. SVG masters are written
to assets/icon/, PNGs are rendered with CairoSVG.

    uv run --no-project --with cairosvg tool/make_icons.py
"""
from pathlib import Path

import cairosvg

ROOT = Path(__file__).resolve().parent.parent
ICON = ROOT / "assets/icon"
RES = ROOT / "android/app/src/main/res"

TILE, SHEET, INK, LINE = "#2E3A4D", "#FFFFFF", "#1F242C", "#B4BCC8"


def sheet() -> str:
    """The sheet, drawn in a 1024 box centred on (512, 512)."""
    return f"""
  <rect x="272" y="212" width="480" height="600" rx="40" fill="{SHEET}"/>
  <path d="M346 330 H590" stroke="{INK}" stroke-width="42" stroke-linecap="round"/>
  <path d="M346 484 l34 34 l62 -74" fill="none" stroke="{INK}" stroke-width="34"
        stroke-linecap="round" stroke-linejoin="round"/>
  <path d="M508 490 H676 M346 610 H676 M346 710 H560" stroke="{LINE}" stroke-width="30" stroke-linecap="round"/>"""


def mono_sheet() -> str:
    """Single-colour version for Android themed icons."""
    return """
  <rect x="272" y="212" width="480" height="600" rx="40" fill="#000" fill-opacity="0.3"/>
  <path d="M346 330 H590" stroke="#000" stroke-width="42" stroke-linecap="round"/>
  <path d="M346 484 l34 34 l62 -74" fill="none" stroke="#000" stroke-width="34"
        stroke-linecap="round" stroke-linejoin="round"/>
  <path d="M508 490 H676 M346 610 H676 M346 710 H560" stroke="#000" stroke-width="30" stroke-linecap="round"/>"""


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
    full.write_text(svg(sheet(), background=True))
    # Adaptive-icon layers: the launcher keeps the central 72 of 108 dp and
    # may mask it to a circle, so the sheet shrinks to stay inside.
    fg = ICON / "easynote-foreground.svg"
    fg.write_text(svg(scaled(sheet(), 0.74), background=False))
    mono = ICON / "easynote-monochrome.svg"
    mono.write_text(svg(scaled(mono_sheet(), 0.74), background=False))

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
