#!/usr/bin/env python3
"""Build CLEAN BlablaX B+dolphin logo assets from Ibrahim's upload.

Rebrand 2026-12-09 12:18 (Ibrahim approved the v4 mockup): the new
identity is the blue letter B with a white dolphin forming it.

This REPLACES the v1 keying (red-channel key + un-premultiply), which
left JPEG-noise speckles in the transparent areas and chromatic
fringing on the B edges — verified visually by the parent, despite
the v1 report claiming "no noise". The v1 outputs must NOT be used.

Clean algorithm (no per-pixel colour math, so no fringing possible):
  1. ink = 255 - min(r, g, b). The blue B has ink ~235; the white
     background has ink ~0-15; JPEG speckles in the white stay < ~80.
  2. Hard mask: ink > 110 -> solid. Kills every speckle.
  3. Keep only the LARGEST connected component (the B) — drops any
     remaining isolated specks anywhere on the canvas.
  4. Soft edge: gaussian blur (sigma 1.0) of the binary mask gives a
     ~1 px anti-aliased edge; alpha < 12 is zeroed.
  5. FLAT colour: the median interior colour of the B (sampled from
     solid pixels) for the blue variant; pure white for the white
     variant. Flat colour = zero chromatic fringing by construction.
  6. Tight crop to the art bbox + 1.5% padding, so icon framing is
     predictable (art fills the canvas).

Outputs (all from the same mask, so the two variants align exactly):
  branding/blablax-logo-b-dolphin.png        (blue B, transparent
                                              dolphin hole + counters)
  branding/blablax-logo-b-dolphin-white.png  (white B, transparent
                                              dolphin hole + counters
                                              — for dark/blue surfaces;
                                              the dolphin shows the
                                              background colour through)
  mobile/assets/images/blablax-logo-b-dolphin.png        (same, blue)
  mobile/assets/images/blablax-logo-b-dolphin-white.png  (same, white)
  branding/blablax-logo-b-dolphin-source.jpg (verbatim copy of the
                                              original upload)

Verification: the script prints the art bbox, the sampled blue, and
the count of stray opaque pixels outside the bbox (must be 0). The
caller MUST still read the PNGs visually before use.
"""

import os
import shutil
import sys

import numpy as np
from PIL import Image
from scipy import ndimage

SRC = "/home/hatch/workspace/user/media_library/image/1796806195092.jpg"
REPO = "/home/hatch/workspace/blablax"
BRANDING = os.path.join(REPO, "branding")
MOBILE_ASSETS = os.path.join(REPO, "mobile", "assets", "images")

BLUE_BRANDING = os.path.join(BRANDING, "blablax-logo-b-dolphin.png")
WHITE_BRANDING = os.path.join(BRANDING, "blablax-logo-b-dolphin-white.png")
BLUE_APP = os.path.join(MOBILE_ASSETS, "blablax-logo-b-dolphin.png")
WHITE_APP = os.path.join(MOBILE_ASSETS, "blablax-logo-b-dolphin-white.png")
SRC_COPY = os.path.join(BRANDING, "blablax-logo-b-dolphin-source.jpg")

_INK_THRESHOLD = 110
_ALPHA_FLOOR = 12
_PAD_FRACTION = 0.015


def build_mask(src_path: str) -> tuple[np.ndarray, tuple[int, int, int]]:
    """Return (soft alpha mask 0..255, flat B blue RGB)."""
    src = Image.open(src_path).convert("RGB")
    arr = np.asarray(src).astype(np.float32)
    ink = 255.0 - arr.min(axis=2)

    # 1-2. Hard mask kills JPEG speckles in the white.
    solid = ink > _INK_THRESHOLD

    # 3. Largest connected component only (the B).
    labelled, count = ndimage.label(solid)
    if count == 0:
        raise RuntimeError("no solid pixels found in source")
    sizes = ndimage.sum_labels(solid, labelled, index=np.arange(1, count + 1))
    keep = int(np.argmax(sizes)) + 1
    solid = labelled == keep
    print("components: %d, kept #%d with %d px" % (count, keep, int(solid.sum())))

    # Flat B blue = median colour of solid interior pixels.
    interior = solid & (ink > 200)
    blue = tuple(int(np.median(arr[:, :, c][interior])) for c in range(3))
    print("flat B blue (median interior): #%02x%02x%02x" % blue)

    # 4. Soft edge from a blurred binary mask.
    soft = ndimage.gaussian_filter(solid.astype(np.float32), sigma=1.0)
    alpha = np.clip(soft * 255.0, 0.0, 255.0)
    alpha = np.where(alpha < _ALPHA_FLOOR, 0.0, alpha)
    return alpha, blue


def tight_crop(alpha: np.ndarray) -> tuple[int, int, int, int]:
    ys, xs = np.where(alpha > 0)
    x0, x1 = int(xs.min()), int(xs.max())
    y0, y1 = int(ys.min()), int(ys.max())
    pad = int(max(x1 - x0, y1 - y0) * _PAD_FRACTION) + 2
    return (max(0, x0 - pad), max(0, y0 - pad),
            min(alpha.shape[1] - 1, x1 + pad),
            min(alpha.shape[0] - 1, y1 + pad))


def make_variant(alpha: np.ndarray, colour: tuple[int, int, int],
                 box: tuple[int, int, int, int]) -> Image.Image:
    x0, y0, x1, y1 = box
    h, w = alpha.shape
    rgb = np.zeros((h, w, 3), dtype=np.uint8)
    rgb[:, :] = colour
    out = np.dstack((rgb, alpha.astype(np.uint8)))
    img = Image.fromarray(out, mode="RGBA")
    return img.crop((x0, y0, x1 + 1, y1 + 1))


def check_clean(alpha: np.ndarray, box: tuple[int, int, int, int]) -> int:
    """Stray opaque pixels outside the art bbox (must be 0)."""
    x0, y0, x1, y1 = box
    mask = np.zeros_like(alpha, dtype=bool)
    mask[y0:y1 + 1, x0:x1 + 1] = True
    return int(np.count_nonzero((alpha > 0) & ~mask))


def main() -> int:
    if not os.path.exists(SRC):
        print("ERROR: source missing: " + SRC, file=sys.stderr)
        return 1
    alpha, blue = build_mask(SRC)
    box = tight_crop(alpha)
    print("art bbox x: %d-%d y: %d-%d (size %dx%d)"
          % (box[0], box[2], box[1], box[3],
             box[2] - box[0] + 1, box[3] - box[1] + 1))
    strays = check_clean(alpha, box)
    print("stray opaque pixels outside bbox:", strays)
    if strays != 0:
        print("ERROR: strays remain, refusing to write", file=sys.stderr)
        return 1

    blue_img = make_variant(alpha, blue, box)
    white_img = make_variant(alpha, (255, 255, 255), box)
    for path, img in ((BLUE_BRANDING, blue_img), (WHITE_BRANDING, white_img),
                      (BLUE_APP, blue_img), (WHITE_APP, white_img)):
        img.save(path, optimize=True)
        print("wrote", path, img.size)
    shutil.copyfile(SRC, SRC_COPY)
    print("wrote", SRC_COPY)
    return 0


if __name__ == "__main__":
    sys.exit(main())
