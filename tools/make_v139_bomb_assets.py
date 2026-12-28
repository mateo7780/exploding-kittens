#!/usr/bin/env python3
"""v1.39 unified mechanical bomb assets.

Source artwork is Hosein's approved bomb-animation-v2 layers
(../../design-mockup/bomb-animation-v2/approved-{small,large}-bomb-layer.png),
themselves extracted from the approved unified-bombs-polish mockup.
Nothing is redrawn here.  Only technical extraction steps:

1. Despill the emerald keying fringe / speckles left around the object.
2. Erase the baked fuse+flame above the collar and the baked dial
   interior (75% / 08 and its baked ring): the game draws the live
   fuse, flame, perfect-circle ring and serif numerals over the exact
   painted brass housing, so they can represent arbitrary values.
3. The extracted layers are slightly wider than tall (the body
   measures ~1.11x / ~1.20x wider than high).  The image is restored
   vertically around the body centre so the body and dial are true
   circles -- spherical and symmetrical as approved.  In game the
   texture is then only ever drawn with a uniform scale.

Output canvases place the dial centre (the shared centre of ring,
clock text and progress in game) at a documented pixel:
  bomb_small.png  352x352, dial centre (176, 190), body radius 148px
  bomb_large.png  560x560, dial centre (280, 300), body radius 242px
Body radius in source pixels: small 77.5, large 132 (horizontal
radius, preserved).  Dial radius / body radius: small 50/77.5,
large 78/132 -- the game uses 0.66 for both and covers the baked
rim's inner edge with its own brass ring.
"""
from PIL import Image, ImageDraw, ImageFilter
import numpy as np
import os

ROOT = os.path.join(os.path.dirname(__file__), "..")
SRC = os.path.join(ROOT, "..", "design-mockup", "bomb-animation-v2")

# name, source, body centre, body rx, body ry, dial centre, dial r,
# collar top y (erase above), canvas, dial centre on canvas, body r px
SPECS = [
    ("bomb_small.png", "approved-small-bomb-layer.png",
     (104.5, 138.0), 77.5, 70.0, (105.0, 130.0), 50.0, 64,
     (352, 352), (176.0, 190.0), 148.0),
    ("bomb_large.png", "approved-large-bomb-layer.png",
     (170.0, 232.0), 132.0, 110.0, (160.0, 225.0), 78.0, 110,
     (560, 560), (280.0, 300.0), 242.0),
]


def despill(im: Image.Image) -> Image.Image:
    a = np.array(im).astype(np.int16)
    r, g, b, al = a[..., 0], a[..., 1], a[..., 2], a[..., 3]
    # Emerald fringe: green clearly dominant over both neighbours.
    fringe = (g > r + 16) & (g > b + 8) & (al > 0)
    # Fully green-dominant dark pixels are background speckle: drop.
    speckle = fringe & (g > 60) & (r < g - 34)
    al = np.where(speckle, 0, al)
    # Remaining fringe: pull green down to the warmer neighbour.
    g = np.where(fringe, np.maximum(r, b), g)
    out = np.stack([r, g, b, al], axis=-1).clip(0, 255).astype(np.uint8)
    return Image.fromarray(out, "RGBA")


def build(spec) -> Image.Image:
    (name, src, body_c, rx, ry, dial_c, dial_r, collar_top,
     canvas, dial_out, body_r_out) = spec
    im = Image.open(os.path.join(SRC, src)).convert("RGBA")
    im = despill(im)
    # Erase baked fuse/flame above the collar (live fuse is drawn).
    d = ImageDraw.Draw(im)
    d.rectangle([0, 0, im.size[0], collar_top], fill=(0, 0, 0, 0))
    # Erase baked dial interior + numerals, keep the brass housing.
    d.ellipse([dial_c[0] - dial_r * 0.97, dial_c[1] - dial_r * 0.97 * ry / rx,
               dial_c[0] + dial_r * 0.97, dial_c[1] + dial_r * 0.97 * ry / rx],
              fill=(0, 0, 0, 0))
    # Restore circularity: stretch vertically around the body centre.
    stretch = rx / ry
    new_h = int(round(im.size[1] * stretch))
    im2 = im.resize((im.size[0], new_h), Image.LANCZOS)
    # Body centre y after stretch (resize scales about the origin,
    # so compensate when placing on the output canvas below).
    dial_c2 = (dial_c[0], dial_c[1] * stretch)
    scale = body_r_out / rx
    scaled = im2.resize((int(round(im2.size[0] * scale)),
                         int(round(im2.size[1] * scale))), Image.LANCZOS)
    out = Image.new("RGBA", canvas, (0, 0, 0, 0))
    out.alpha_composite(scaled, (int(round(dial_out[0] - dial_c2[0] * scale)),
                                 int(round(dial_out[1] - dial_c2[1] * scale))))
    # Gentle sharpening after the two resamples; no colour change.
    rgb = out.convert("RGB").filter(
        ImageFilter.UnsharpMask(radius=2, percent=60, threshold=2))
    out = Image.merge("RGBA", (*rgb.split(), out.getchannel("A")))
    path = os.path.join(ROOT, "assets", "gauge", name)
    out.save(path)
    print(name, out.size, "dial centre", dial_out, "body r", body_r_out)
    return out


if __name__ == "__main__":
    for spec in SPECS:
        build(spec)
