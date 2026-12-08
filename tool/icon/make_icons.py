"""Builds the FirstDay Bible app icon (iOS AppIcon set and Android launcher icons) from the
FirstDay "FD" monogram: gold FD on a burgundy tile, the same system as the other FirstDay apps.

    pip install cairosvg pillow
    python3 tool/icon/make_icons.py

Writes tool/icon/*.svg (masters) and the PNGs under ios/ and android/.
"""
import io
import os

import cairosvg
from PIL import Image

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
HERE = os.path.join(ROOT, "tool", "icon")

# FirstDay FD monogram (same geometry as the brand build script), box x 118..410, y 136..376.
MONO = ("M118 136H246V186H168V232H232V280H168V376H118Z "
        "M270 136H320A90 120 0 0 1 320 376H270Z "
        "M320 186A40 70 0 0 1 320 326Z")
TILE_TOP, TILE_BOTTOM = "#7C2433", "#561623"   # burgundy (Bible leather)
GOLD_TOP, GOLD_BOTTOM = "#F4B84C", "#DB8A24"   # the FirstDay gold used by Display Pro, Slides, Pitch Pipe, Remote


def defs():
    return (f'<defs><linearGradient id="t" x1="0" y1="0" x2="0" y2="1">'
            f'<stop offset="0" stop-color="{TILE_TOP}"/><stop offset="1" stop-color="{TILE_BOTTOM}"/></linearGradient>'
            f'<linearGradient id="m" x1="0" y1="0" x2="0" y2="1">'
            f'<stop offset="0" stop-color="{GOLD_TOP}"/><stop offset="1" stop-color="{GOLD_BOTTOM}"/></linearGradient></defs>')


def mono(scale, fill="url(#m)"):
    return (f'<path transform="translate(256 256) scale({scale}) translate(-264 -256)" d="{MONO}" '
            f'fill="{fill}" fill-rule="evenodd"/>')


def svg(body):
    return f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 512 512" width="512" height="512">{defs()}{body}</svg>'


# Full-bleed square (iOS and the App Store round the corners themselves), same FD size as the other FirstDay iOS apps.
FULL = svg('<rect width="512" height="512" fill="url(#t)"/>' + mono(1.18))
# Legacy Android launcher icon (before Android 8): rounded tile with transparent corners.
ROUNDED = svg('<rect x="21" y="21" width="470" height="470" rx="104" fill="url(#t)"/>' + mono(1.08))
# Android adaptive icon layers (108dp canvas; the FD stays inside the 66dp safe circle).
FOREGROUND = svg(mono(0.81))
BACKGROUND = svg('<rect width="512" height="512" fill="url(#t)"/>')
MONOCHROME = svg(mono(0.81, "#FFFFFF"))


def png(src, px, opaque=False):
    data = cairosvg.svg2png(bytestring=src.encode(), output_width=px, output_height=px)
    im = Image.open(io.BytesIO(data))
    im = im.convert("RGB") if opaque else im.convert("RGBA")
    out = io.BytesIO()
    im.save(out, "PNG", optimize=True)
    return out.getvalue()


def write(path, data):
    path = os.path.join(ROOT, path)
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "wb") as f:
        f.write(data)


def main():
    for name, src in [("icon", FULL), ("icon-rounded", ROUNDED), ("foreground", FOREGROUND),
                      ("background", BACKGROUND), ("monochrome", MONOCHROME)]:
        write(f"tool/icon/{name}.svg", src.encode())

    # iOS: every file the AppIcon set lists, opaque (App Store Connect rejects an alpha channel).
    ios = "ios/Runner/Assets.xcassets/AppIcon.appiconset"
    for pt, scales in [(20, (1, 2, 3)), (29, (1, 2, 3)), (40, (1, 2, 3)), (60, (2, 3)), (76, (1, 2)),
                       (83.5, (2,)), (1024, (1,))]:
        for s in scales:
            label = f"{pt:g}x{pt:g}"
            write(f"{ios}/Icon-App-{label}@{s}x.png", png(FULL, round(pt * s), opaque=True))

    # Android
    res = "android/app/src/main/res"
    for dens, k in [("mdpi", 1), ("hdpi", 1.5), ("xhdpi", 2), ("xxhdpi", 3), ("xxxhdpi", 4)]:
        write(f"{res}/mipmap-{dens}/ic_launcher.png", png(ROUNDED, round(48 * k)))
        write(f"{res}/mipmap-{dens}/ic_launcher_foreground.png", png(FOREGROUND, round(108 * k)))
        write(f"{res}/mipmap-{dens}/ic_launcher_background.png", png(BACKGROUND, round(108 * k), opaque=True))
        write(f"{res}/mipmap-{dens}/ic_launcher_monochrome.png", png(MONOCHROME, round(108 * k)))
    write(f"{res}/mipmap-anydpi-v26/ic_launcher.xml", (
        '<?xml version="1.0" encoding="utf-8"?>\n'
        '<adaptive-icon xmlns:android="http://schemas.android.com/apk/res/android">\n'
        '    <background android:drawable="@mipmap/ic_launcher_background"/>\n'
        '    <foreground android:drawable="@mipmap/ic_launcher_foreground"/>\n'
        '    <monochrome android:drawable="@mipmap/ic_launcher_monochrome"/>\n'
        '</adaptive-icon>\n').encode())
    # Play Store listing icon (512 x 512, full square; Play rounds it).
    write("tool/icon/play-store-512.png", png(FULL, 512, opaque=True))


if __name__ == "__main__":
    main()
