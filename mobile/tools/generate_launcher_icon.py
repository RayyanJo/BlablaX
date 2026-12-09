#!/usr/bin/env python3
"""Generate the BlablaX Android launcher icon + launch image (NEW brand).

Rebrand 2026-12-09 12:18 (Ibrahim approved the v4 mockup): the new
identity is the blue letter B with a white dolphin forming it.

* Logo: the CLEAN white variant
  (``mobile/assets/images/blablax-logo-b-dolphin-white.png`` — white B,
  transparent dolphin hole + counters, built by
  ``branding/prepare_b_logo_assets.py`` from Ibrahim's upload; the
  v1 keyed PNGs had speckle noise and MUST NOT be used).
* Launcher icon background: the SAME deep-blue gradient as the
  login/splash background (approved mockup v4, sampled bands):
  top #082061, mid #0D2C74, bottom #0A2566 — vertical, stops
  0.0 / 0.5 / 1.0. The icon, splash and login share these exact
  stops (see BlablaXColors.brandDeepGradient in design_tokens.dart),
  so the icon never shows a different shade.
* Legacy ``ic_launcher.png``: gradient background + white art.
* Adaptive icon: gradient background layer + white foreground art
  (``mipmap-anydpi-v26/ic_launcher.xml`` already references both and
  needs no change).
* Splash (``launch_image.png``): the white logo on transparency; the
  native launch background is the same deep gradient
  (@drawable/splash_background_gradient), so white shows through.
  The canvas is 720 px so the logo renders at 180 dp — EXACTLY the
  Flutter splash logo size (splash_screen.dart) — so the native frame
  and the Flutter splash's first frame are identical (fix round
  2026-12-09, item 2: one splash, static logo).

Framing: the logo asset is tight-cropped (568x641, not square), so
art is fitted INSIDE the target box preserving aspect ratio (never
stretched to square).

Icon sizing (fix round 2026-12-09, item 1 — Ibrahim: the logo was
slightly clipped by the icon shape): the art is ~60% of the canvas
on both the legacy icon and the adaptive foreground (measured: the
visible B + dolphin occupies ~52% of the canvas width), leaving
generous padding inside every launcher mask. The previous 70%
still measured 61% wide and touched the mask; the old 89% legacy /
81% adaptive fractions pushed the logo's edges into the mask.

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

WHITE_LOGO = os.path.join(
    MOBILE, "assets", "images", "blablax-logo-b-dolphin-white.png")

# Deep-blue identity gradient (approved mockup v4, sampled bands).
# Same stops as BlablaXColors.brandDeepGradient (design_tokens.dart)
# and @drawable/splash_background_gradient — one definition, three
# surfaces, zero shade drift.
GRADIENT_STOPS = ((0.0, (0x08, 0x20, 0x61)),
                  (0.5, (0x0D, 0x2C, 0x74)),
                  (1.0, (0x0A, 0x25, 0x66)))

LEGACY_SIZES = (("mdpi", 48), ("hdpi", 72), ("xhdpi", 96),
                ("xxhdpi", 144), ("xxxhdpi", 192))
# Fix round 2026-12-09 item 1: ~70% art (was 172/192 legacy,
# 350/432 adaptive) — the logo's edges were clipped by the icon
# shape at the old fractions.
# Fix round 2 (2026-12-09): 0.70 was STILL not enough — the visible
# art measured 61% of the canvas width on the xxxhdpi foreground
# (bbox 85..347 of 432 px), so the B + dolphin still touched the
# launcher mask. At 0.60 the visible art is ~52% of the canvas width
# (DeepSeek-icon style: generous empty space on all sides), safely
# inside every launcher mask (adaptive safe zone ~61%). The logo art
# itself is unchanged — only its scale/placement in the icon.
LEGACY_ART_FRACTION = 0.60
ADAPTIVE_SIZE = 432
ADAPTIVE_ART_FRACTION = 0.60
# 720 px canvas: the launch image lives in mipmap-xxxhdpi (4x), so
# the logo renders at 180 dp — the Flutter splash logo size.
LAUNCH_IMAGE_SIZE = 720


def vertical_gradient(size: int) -> Image.Image:
    """Vertical gradient image (RGB) from GRADIENT_STOPS."""
    img = Image.new("RGB", (size, size))
    px = img.load()
    stops = GRADIENT_STOPS
    for y in range(size):
        t = y / max(size - 1, 1)
        for i in range(len(stops) - 1):
            t0, c0 = stops[i]
            t1, c1 = stops[i + 1]
            if t0 <= t <= t1:
                f = 0.0 if t1 == t0 else (t - t0) / (t1 - t0)
                colour = tuple(round(c0[k] + (c1[k] - c0[k]) * f)
                               for k in range(3))
                break
        else:
            colour = stops[-1][1]
        for x in range(size):
            px[x, y] = colour
    return img


def fit_inside(art: Image.Image, box: int) -> Image.Image:
    """Resize art to fit inside a box x box square, aspect kept."""
    w, h = art.size
    scale = min(box / w, box / h)
    return art.resize((max(1, round(w * scale)), max(1, round(h * scale))),
                      Image.LANCZOS)


def main() -> int:
    if not os.path.exists(WHITE_LOGO):
        print("ERROR: white logo missing: " + WHITE_LOGO, file=sys.stderr)
        return 1
    logo = Image.open(WHITE_LOGO).convert("RGBA")
    print("logo art:", logo.size)

    for name, size in LEGACY_SIZES:
        icon = vertical_gradient(size).convert("RGBA")
        art = fit_inside(logo, round(size * LEGACY_ART_FRACTION))
        icon.alpha_composite(
            art, ((size - art.width) // 2, (size - art.height) // 2))
        out = os.path.join(RES, "mipmap-" + name, "ic_launcher.png")
        icon.convert("RGB").save(out, optimize=True)
        print("wrote", out)

    # Adaptive background: the deep gradient, full-bleed.
    bg_path = os.path.join(RES, "mipmap-xxxhdpi",
                           "ic_launcher_background.png")
    vertical_gradient(ADAPTIVE_SIZE).save(bg_path, optimize=True)
    print("wrote", bg_path)

    # Adaptive foreground: white art on transparency.
    fg = Image.new("RGBA", (ADAPTIVE_SIZE, ADAPTIVE_SIZE), (0, 0, 0, 0))
    art = fit_inside(logo, round(ADAPTIVE_SIZE * ADAPTIVE_ART_FRACTION))
    fg.alpha_composite(
        art, ((ADAPTIVE_SIZE - art.width) // 2,
              (ADAPTIVE_SIZE - art.height) // 2))
    fg_path = os.path.join(RES, "mipmap-xxxhdpi",
                           "ic_launcher_foreground.png")
    fg.save(fg_path, optimize=True)
    print("wrote", fg_path)

    # Splash launch image: white logo, full canvas, transparency kept.
    launch = Image.new("RGBA", (LAUNCH_IMAGE_SIZE, LAUNCH_IMAGE_SIZE),
                       (0, 0, 0, 0))
    art = fit_inside(logo, LAUNCH_IMAGE_SIZE)
    launch.alpha_composite(
        art, ((LAUNCH_IMAGE_SIZE - art.width) // 2,
              (LAUNCH_IMAGE_SIZE - art.height) // 2))
    launch_path = os.path.join(RES, "mipmap-xxxhdpi", "launch_image.png")
    launch.save(launch_path, optimize=True)
    print("wrote", launch_path)

    print("Deep-blue icons written (gradient #082061/#0D2C74/#0A2566).")
    return 0


if __name__ == "__main__":
    sys.exit(main())
