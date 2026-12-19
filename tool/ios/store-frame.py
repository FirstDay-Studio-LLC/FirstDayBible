#!/usr/bin/env python3
"""Promotional App Store screenshots (FirstDayDisplayPro issue #457): each real screenshot from the app, framed on the app's own colours
with a short headline above it, at the same pixel size Apple asked for (so the size checks still hold).
  python3 store-frame.py <captions.json> <app> <in.png>... --out <folder>
<captions.json> (tool/ios/store_captions.json) gives each app its colours ("colors": [top, bottom], "light": dark text on
a light tile) and, per screenshot name (the part after "<app>-<device>-<n>-" or "<size>-<n>-"), a headline and a
smaller line under it. A screenshot without a caption is framed with no text. Each file is done on its own; failures
are listed at the end and make it exit 1. Needs Pillow."""
import json, os, re, sys
from PIL import Image, ImageDraw, ImageFilter, ImageFont

BOLD = ['/System/Library/Fonts/Supplemental/Arial Rounded Bold.ttf', '/System/Library/Fonts/Supplemental/Arial Bold.ttf',
        '/usr/share/fonts/opentype/inter/Inter-Bold.otf', '/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf']
REG = ['/System/Library/Fonts/Supplemental/Arial.ttf', '/usr/share/fonts/opentype/inter/Inter-Regular.otf',
       '/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf']


def font(paths, size):
    for p in paths:
        if os.path.exists(p):
            return ImageFont.truetype(p, size)
    return ImageFont.load_default(size)


def hexrgb(h):
    h = h.lstrip('#')
    return tuple(int(h[i:i + 2], 16) for i in (0, 2, 4))


def wrap(draw, text, f, width):
    lines, cur = [], ''
    for word in text.split():
        t = (cur + ' ' + word).strip()
        if draw.textlength(t, font=f) <= width or not cur:
            cur = t
        else:
            lines.append(cur); cur = word
    return lines + ([cur] if cur else [])


def frame(src, dst, colors, light, head, sub):
    shot = Image.open(src).convert('RGB')
    W, H = shot.size
    top, bot = hexrgb(colors[0]), hexrgb(colors[1])
    # background: a vertical gradient, drawn as a 1-pixel column and stretched
    col = Image.new('RGB', (1, 256))
    for y in range(256):
        t = y / 255
        col.putpixel((0, y), tuple(round(top[i] + (bot[i] - top[i]) * t) for i in range(3)))
    img = col.resize((W, H), Image.BILINEAR)
    d = ImageDraw.Draw(img)
    ink = (34, 30, 26) if light else (255, 250, 240)
    soft = (80, 70, 60) if light else (240, 228, 205)
    portrait = H >= W
    margin = round(W * 0.07)
    hf = font(BOLD, round(W * (0.075 if portrait else 0.045)))
    sf = font(REG, round(W * (0.040 if portrait else 0.025)))
    y = round(H * 0.045)
    for line in wrap(d, head or '', hf, W - 2 * margin):
        d.text((W / 2, y), line, font=hf, fill=ink, anchor='ma'); y += round(hf.size * 1.15)
    if sub:
        y += round(sf.size * 0.35)
        for line in wrap(d, sub, sf, W - 2 * margin):
            d.text((W / 2, y), line, font=sf, fill=soft, anchor='ma'); y += round(sf.size * 1.25)
    y += round(H * 0.03)
    # the screenshot in a dark device bezel with rounded corners and a soft shadow; it may run off the bottom
    sw = round(W * (0.80 if portrait else 0.72))
    sh = round(H * sw / W)
    small = shot.resize((sw, sh), Image.LANCZOS)
    bez = max(8, round(sw * 0.025))
    r = round(sw * 0.075)
    x0 = (W - sw) // 2
    shadow = Image.new('L', (W // 4, H // 4), 0)
    ImageDraw.Draw(shadow).rounded_rectangle(((x0 - bez) // 4, (y - bez + 18) // 4, (x0 + sw + bez) // 4, (y + sh + bez + 18) // 4),
                                             radius=(r + bez) // 4, fill=110)
    shadow = shadow.filter(ImageFilter.GaussianBlur(10)).resize((W, H), Image.BILINEAR)
    img.paste(Image.new('RGB', (W, H), (0, 0, 0)), (0, 0), shadow)
    d = ImageDraw.Draw(img)
    d.rounded_rectangle((x0 - bez, y - bez, x0 + sw + bez, y + sh + bez), radius=r + bez, fill=(18, 18, 20))
    mask = Image.new('L', (sw, sh), 0)
    ImageDraw.Draw(mask).rounded_rectangle((0, 0, sw - 1, sh - 1), radius=r, fill=255)
    img.paste(small, (x0, y), mask)
    img.save(dst)


def main(argv):
    if '--out' not in argv or len(argv) < 5:
        print(__doc__); return 2
    out = argv[argv.index('--out') + 1]
    args = [a for i, a in enumerate(argv) if a != '--out' and (i == 0 or argv[i - 1] != '--out')]
    caps, app, files = json.load(open(args[0])), args[1], args[2:]
    cfg = caps[app]
    os.makedirs(out, exist_ok=True)
    failed = []
    for f in files:
        try:
            base = os.path.basename(f)
            name = re.sub(r'^(?:[a-z]+-[a-z]+-|[a-z0-9]+-)?[0-9]+-', '', base[:-4])
            head, sub = (cfg.get('shots', {}).get(name) or ['', ''])
            frame(f, os.path.join(out, base), cfg['colors'], cfg.get('light', False), head, sub)
            print(f'framed {base}: {head}')
        except Exception as e:  # each file on its own
            print(f'::error::{f}: {e}'); failed.append(f)
    if failed:
        print(f'{len(failed)} not framed: ' + ' '.join(failed)); return 1
    return 0


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))
