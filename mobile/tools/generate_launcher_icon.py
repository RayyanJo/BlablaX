#!/usr/bin/env python3
"""Generate the BlablaX Android launcher icon + in-app blue logo.

Rebrand 2026-12-03 21:58 (Ibrahim, confirmed 22:00): BLUE, the blue of
the MUSE logo — vivid royal blue, primary #2B7FFF. This SUPERSEDES the
lavender theme and the white-gradient logo.

* Logo: the SAME approved abstract dolphin swoosh, now a BLUE gradient
  (``branding/blablax-logo-dolphin-blue.webp`` — blue swoosh on WHITE,
  corners verified white). Same shape, recolour only.
* Launcher icon: blue-gradient dolphin on a WHITE background (blue on
  white = clear, high contrast — Ibrahim: "خلفية اللوغو ابيض وايقونة
  التطبيق كمان"). All densities + adaptive icon (WHITE background
  layer, blue foreground).
* Splash (``launch_image.png``): the blue logo on transparency; the
  native launch background is already white (@color/splash_background),
  so white shows through — same as the old violet launch image.
* In-app logo: ``assets/images/blablax-logo-dolphin-blue.png`` — the
  blue webp keyed from white to transparency (soft key with
  un-premultiply, so the swoosh composites correctly on light AND dark
  surfaces). The old violet PNG and the white-gradient PNG are gone;
  this file is the single in-app logo, used on every surface.

White-key: for each pixel, alpha is driven by the red channel (the
swoosh is blue, so its red channel is low; white background has red
255). ``alpha = clamp((255 - r) * 255 / 160)`` — pixels with r <= 95
fully opaque, pure white fully transparent, anti-aliased edges in
between. The stored colour is un-premultiplied
(``F = (C - (1 - a) * 255) / a``) so compositing the PNG over white
reproduces the source webp exactly, and over dark navy it stays a
vivid blue swoosh (no white halo, no dark square).

Framing (kept from the violet icons — the blue asset's saturated-blue
art bbox is (192,348)-(1424,1268), essentially the violet asset's
(192,348)-(1408,1268), so the same fractions land the swoosh in the
same place):
* legacy ``ic_launcher.png``: art occupies 172/192 of the canvas,
  centred, on a solid WHITE background.
* adaptive foreground (xxxhdpi, 432x432): art occupies 350/432,
  centred, transparent background; the background layer is solid
  WHITE 432x432. ``mipmap-anydpi-v26/ic_launcher.xml`` already
  references ``@mipmap/ic_launcher_background`` +
  ``@mipmap/ic_launcher_foreground`` and needs no change.
* ``launch_image.png`` (xxxhdpi, 512x512): the transparent logo
  resized to the full canvas (same as the old violet launch image).

Usage:  python3 mobile/tools/generate_launcher_icon.py
        (run from the repo root or anywhere; paths are resolved
        relative to this script's location)
"""

import os
import sys

from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
MOBILE = os.path.dirname(HERE)  # mobile/
REPO = os.path.dirname(MOBILE)  # blablax/
RES = os.path.join(MOBILE, "android", "app", "src", "main", "res")

BLUE_SRC = os.path.join(REPO, "branding", "blablax-logo-dolphin-blue.webp")
BLUE_PNG = os.path.join(MOBILE, "assets", "images",
                        "blablax-logo-dolphin-blue.png")

# Launcher icon background: WHITE (rebrand 2026-12-03 21:58 + 22:00).
BACKGROUND = (255, 255, 255, 255)
LEGACY_SIZES = (("mdpi", 48), ("hdpi", 72), ("xhdpi", 96),
                ("xxhdpi", 144), ("xxxhdpi", 192))
LEGACY_ART_FRACTION = 172 / 192
ADAPTIVE_SIZE = 432
ADAPTIVE_ART_FRACTION = 350 / 432
LAUNCH_IMAGE_SIZE = 512

# Red-channel threshold: r <= 95 -> fully opaque (the deep royal-blue
# strokes have r <= ~90); r == 255 -> fully transparent.
_KEY_DENOM = 160


def white_to_transparent(src_path: str) -> Image.Image:
    """Key the white background of the blue logo webp to transparency."""
    try:
        import numpy as np
    except ImportError:
        np = None
    src = Image.open(src_path).convert("RGB")
    if np is not None:
        arr = np.asarray(src).astype(np.float32)  # H x W x 3
        alpha = np.clip((255.0 - arr[:, :, 0]) * 255.0 / _KEY_DENOM,
                        0.0, 255.0)
        # Noise floor: the lossy webp's near-white background dithers
        # at alpha 1..31 over ~10% of the canvas — invisible on white
        # but a faint dotted veil on dark navy. Real art edges jump
        # through 32+ within a pixel (only 28 sub-100 pixels outside
        # the art bbox), so zeroing alpha < 32 removes the veil and
        # nothing real.
        alpha = np.where(alpha < 32.0, 0.0, alpha)
        # Un-premultiply so the colour is the true swoosh colour, not
        # the white-blended edge colour.
        a = np.maximum(alpha, 1.0)[:, :, None] / 255.0
        colour = np.clip((arr - (1.0 - a) * 255.0) / a, 0.0, 255.0)
        out = np.dstack((colour, alpha)).astype(np.uint8)
        return Image.fromarray(out, mode="RGBA")
    # Pure-PIL fallback (slower, same math).
    px = src.load()
    out = Image.new("RGBA", src.size)
    opx = out.load()
    for y in range(src.height):
        for x in range(src.width):
            r, g, b = px[x, y]
            a = int(min(255, max(0, (255 - r) * 255 / _KEY_DENOM)))
            if a < 32:
                # Noise floor (see the numpy path above).
                opx[x, y] = (0, 0, 0, 0)
            else:
                af = a / 255.0
                fr = int(min(255, max(0, (r - (1 - af) * 255) / af)))
                fg = int(min(255, max(0, (g - (1 - af) * 255) / af)))
                fb = int(min(255, max(0, (b - (1 - af) * 255) / af)))
                opx[x, y] = (fr, fg, fb, a)
    return out


def main() -> int:
    if not os.path.exists(BLUE_SRC):
        print("ERROR: blue logo source missing: " + BLUE_SRC, file=sys.stderr)
        return 1

    logo = white_to_transparent(BLUE_SRC)
    logo.save(BLUE_PNG, optimize=True)
    print("wrote", BLUE_PNG)

    for name, size in LEGACY_SIZES:
        art_size = round(size * LEGACY_ART_FRACTION)
        icon = Image.new("RGBA", (size, size), BACKGROUND)
        art = logo.resize((art_size, art_size), Image.LANCZOS)
        icon.alpha_composite(art, ((size - art_size) // 2,
                                   (size - art_size) // 2))
        out = os.path.join(RES, "mipmap-" + name, "ic_launcher.png")
        icon.convert("RGB").save(out, optimize=True)
        print("wrote", out)

    # Adaptive background: solid WHITE.
    bg = Image.new("RGB", (ADAPTIVE_SIZE, ADAPTIVE_SIZE),
                   BACKGROUND[:3])
    bg_path = os.path.join(RES, "mipmap-xxxhdpi",
                           "ic_launcher_background.png")
    bg.save(bg_path, optimize=True)
    print("wrote", bg_path)

    # Adaptive foreground: blue art on transparency.
    fg_size = round(ADAPTIVE_SIZE * ADAPTIVE_ART_FRACTION)
    fg = Image.new("RGBA", (ADAPTIVE_SIZE, ADAPTIVE_SIZE), (0, 0, 0, 0))
    art = logo.resize((fg_size, fg_size), Image.LANCZOS)
    fg.alpha_composite(art, ((ADAPTIVE_SIZE - fg_size) // 2,
                             (ADAPTIVE_SIZE - fg_size) // 2))
    fg_path = os.path.join(RES, "mipmap-xxxhdpi",
                           "ic_launcher_foreground.png")
    fg.save(fg_path, optimize=True)
    print("wrote", fg_path)

    # Splash launch image: the transparent logo at full canvas.
    launch = logo.resize((LAUNCH_IMAGE_SIZE, LAUNCH_IMAGE_SIZE),
                         Image.LANCZOS)
    launch_path = os.path.join(RES, "mipmap-xxxhdpi", "launch_image.png")
    launch.save(launch_path, optimize=True)
    print("wrote", launch_path)

    print("Blue-on-white icons written (primary #2B7FFF).")
    return 0


if __name__ == "__main__":
    sys.exit(main())
