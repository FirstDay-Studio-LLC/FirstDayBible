"""Builds the FirstDay Bible app icon (iOS AppIcon set, Android launcher icons, in-app logo) from the
FirstDay app icon family masters (Dec 9, 2026): an open Bible with a gold ribbon on a burgundy tile, with a
faint repeating "FirstDay Studio" pattern.

The masters are made in FirstDay-Studio-LLC/FirstDaysStudios-HomeSite, tools/app-icons/ (build_icons.py,
then render.cjs and render_post.py, which render them in Chromium). Then:

    pip install pillow
    python3 tool/icon/make_icons.py <FirstDaysStudios-HomeSite>/tools/app-icons/out/bible

Copies the SVG masters to tool/icon/ and writes the PNGs under ios/, android/ and assets/brand/.
"""
import os
import shutil
import sys

from PIL import Image

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
HERE = os.path.join(ROOT, "tool", "icon")


def save(im, path, opaque=False):
    path = os.path.join(ROOT, path)
    os.makedirs(os.path.dirname(path), exist_ok=True)
    (im.convert("RGB") if opaque else im.convert("RGBA")).save(path, "PNG", optimize=True)


def main(src):
    # SVG masters: full-bleed square, rounded tile, and the three Android adaptive layers (108 dp canvas)
    for name, master in [("icon", "bible-square.svg"), ("icon-rounded", "bible.svg"),
                         ("foreground", "bible-android-foreground.svg"),
                         ("background", "bible-android-background.svg"),
                         ("monochrome", "bible-android-monochrome.svg")]:
        shutil.copyfile(os.path.join(src, master), os.path.join(HERE, f"{name}.svg"))

    square = Image.open(os.path.join(src, "png", "bible-ios-1024.png")).convert("RGB")
    rounded = Image.open(os.path.join(src, "png", "bible-1024.png")).convert("RGBA")
    small = {z: Image.open(os.path.join(src, "png", f"bible-{z}.png")).convert("RGBA") for z in (48, 64, 128, 192, 256)}

    def rounded_px(px):
        return small[px] if px in small else rounded.resize((px, px), Image.LANCZOS)

    # iOS: every file the AppIcon set lists, opaque (App Store Connect rejects an alpha channel).
    ios = "ios/Runner/Assets.xcassets/AppIcon.appiconset"
    for pt, scales in [(20, (1, 2, 3)), (29, (1, 2, 3)), (40, (1, 2, 3)), (60, (2, 3)), (76, (1, 2)),
                       (83.5, (2,)), (1024, (1,))]:
        for s in scales:
            px = round(pt * s)
            save(square if px == 1024 else square.resize((px, px), Image.LANCZOS),
                 f"{ios}/Icon-App-{pt:g}x{pt:g}@{s}x.png", opaque=True)

    # Android: the adaptive layers are already rendered at every density; the legacy icon is the rounded tile.
    res = "android/app/src/main/res"
    for dens, k in [("mdpi", 1), ("hdpi", 1.5), ("xhdpi", 2), ("xxhdpi", 3), ("xxxhdpi", 4)]:
        for layer in ("background", "foreground", "monochrome"):
            shutil.copyfile(os.path.join(src, "android", f"mipmap-{dens}", f"ic_launcher_{layer}.png"),
                            os.path.join(ROOT, res, f"mipmap-{dens}", f"ic_launcher_{layer}.png"))
        px = round(48 * k)
        tile = rounded.resize((round(px * 470 / 512),) * 2, Image.LANCZOS)
        canvas = Image.new("RGBA", (px, px), (0, 0, 0, 0))
        canvas.alpha_composite(tile, ((px - tile.width) // 2, (px - tile.height) // 2))
        save(canvas, f"{res}/mipmap-{dens}/ic_launcher.png")

    # In-app logo (side menu) and the Play Store listing icon (512 x 512, full square; Play rounds it).
    save(rounded_px(192), "assets/brand/app-icon.png")
    save(square.resize((512, 512), Image.LANCZOS), "tool/icon/play-store-512.png", opaque=True)


if __name__ == "__main__":
    if len(sys.argv) != 2:
        raise SystemExit(__doc__)
    main(os.path.abspath(sys.argv[1]))
