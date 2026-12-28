#!/usr/bin/env python3
"""v1.34 technical asset reframing (no artwork redrawn, no stretch).

1. Species cards: the approved art is a narrow card (x 102..618 of a
   720x1008 canvas) with dark side margins, while the card back and
   action cards fill the full 5:7 frame. Each species card is
   slice-recomposed at a uniform 1.27x scale: title slice and
   paw/text slice keep every pixel's proportions, the art-window
   slice is cropped vertically (scene only, subject kept) to the
   remaining height, and the result sits on an emerald frame mat
   with a brass pinstripe, matching the action-card frame. Output
   is exactly 720x1008 (5:7), same as the card back.
   Originals: ../art-prototype/species-original-v133/{0..4}.png
   (outside the game repo; this script reads them from there).

2. Modern bomb: cropped from the exact approved concept
   design-mockup/modern-bomb-comparison/media-generation-...webp
   (right spherical bomb) and the emerald background is keyed to
   transparency by flood-filling green-dominant pixels connected
   to the crop border, so the dial's green zone is preserved.
   Output: assets/gauge/bomb.png (dial face is overlaid live in
   kitten_gauge.gd because the baked 27% cannot show real values).

Run from the game directory: python3 tools/reframe_v134_assets.py
"""
from PIL import Image, ImageDraw
import numpy as np
from scipy import ndimage
import os

GAME = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
ROOT = os.path.dirname(GAME)

# --- species -------------------------------------------------------------
SCALE = 1.27
ART_OFFSET = {0: 75, 1: 90, 2: 65, 3: 85, 4: 70}  # per-species subject crop
for v in range(5):
    src = os.path.join(ROOT, "art-prototype", "species-original-v133",
                       f"{v}.png")
    im = Image.open(src).convert("RGB")
    assert im.size == (720, 1008), (src, im.size)
    inner = im.crop((102, 6, 618, 1004))          # 516x998 approved card
    w = int(516 * SCALE)                          # 655
    top = inner.crop((0, 0, 516, 246)).resize(
        (w, int(246 * SCALE)), Image.LANCZOS)     # title + emblem
    bot = inner.crop((0, 812, 516, 998)).resize(
        (w, int(186 * SCALE)), Image.LANCZOS)     # paw medallion + text
    art_h = 1008 - top.height - bot.height
    src_art_h = int(art_h / SCALE)
    y0 = 246 + ART_OFFSET[v]
    art = inner.crop((0, y0, 516, y0 + src_art_h)).resize(
        (w, art_h), Image.LANCZOS)
    canvas = Image.new("RGB", (720, 1008), (8, 64, 38))
    a = np.asarray(canvas).astype(float)
    grad = np.linspace(1.15, 0.75, 1008)[:, None, None]
    canvas = Image.fromarray(np.clip(a * grad, 0, 255).astype("uint8"))
    x = (720 - w) // 2
    canvas.paste(top, (x, 0))
    canvas.paste(art, (x, top.height))
    canvas.paste(bot, (x, top.height + art_h))
    d = ImageDraw.Draw(canvas)
    d.rectangle([3, 3, 716, 1004], outline=(190, 150, 80), width=4)
    out = os.path.join(GAME, "assets", "cards", "cat_card", f"{v}.png")
    canvas.save(out)
    print("species", v, out, canvas.size)

# --- modern bomb -----------------------------------------------------------
concept = os.path.join(
    ROOT, "design-mockup", "modern-bomb-comparison",
    "media-generation-create-a-polished-side-by-side-0-"
    "5c9a0d92-da6c-4d27-aa90-ba79eaa4ca3b.webp")
im = Image.open(concept).convert("RGB")
assert im.size == (1408, 1760), im.size
crop = im.crop((730, 330, 1290, 1115))  # right bomb; bottom shadow excluded
a = np.asarray(crop).astype(int)
R, G, B = a[:, :, 0], a[:, :, 1], a[:, :, 2]
greenish = (G > R * 1.02) & (G > B * 0.92) & (G > 10)
lab, _ = ndimage.label(greenish)
border = set(np.unique(np.concatenate(
    [lab[0], lab[-1], lab[:, 0], lab[:, -1]]))) - {0}
fg = ~np.isin(lab, list(border))
lab2, n2 = ndimage.label(fg)
sizes = ndimage.sum(fg, lab2, range(1, n2 + 1))
keep = np.argsort(sizes)[::-1][:3] + 1   # bomb + fuse spark/smoke
fg = np.isin(lab2, keep)
fg = ndimage.binary_erosion(fg, iterations=1)
alpha = ndimage.gaussian_filter(np.where(fg, 255, 0).astype(float), 0.7)
# Soft-fade the baked contact shadow under the body (last rows).
fade = np.ones(alpha.shape[0])
fade[-45:] = np.linspace(1.0, 0.0, 45)
alpha = alpha * fade[:, None]
out_img = Image.fromarray(
    np.dstack([a, np.clip(alpha, 0, 255)]).astype("uint8"), "RGBA")
bbox = out_img.getchannel("A").point(lambda v: 255 if v > 40 else 0).getbbox()
out_img = out_img.crop((max(0, bbox[0] - 4), max(0, bbox[1] - 4),
                        min(crop.width, bbox[2] + 4),
                        min(crop.height, bbox[3] + 4)))
out = os.path.join(GAME, "assets", "gauge", "bomb.png")
out_img.save(out)
print("bomb", out, out_img.size)
