"""Adds a 4x inset on the seed's landing spot to Movie Maker frames, from the seed phase on.
Usage: python tools/clip_inset.py <frames folder> <first frame with the inset>
The landing spot comes from event.txt, written by game/tools/record_clip.gd. Frames are rewritten in place.
The inset sits in the lower right, over open meadow, so it never hides the cherry or the waterfall."""
import os
import sys

from PIL import Image, ImageDraw

ZOOM = 4
SIZE = (120, 68)
frames, first = sys.argv[1], int(sys.argv[2])
x, y = (int(v) for v in open(os.path.join(frames, "event.txt")).read().split())
names = sorted(n for n in os.listdir(frames) if n.startswith("frame") and n.endswith(".png"))
for index, name in enumerate(names):
    if index < first:
        continue
    path = os.path.join(frames, name)
    frame = Image.open(path).convert("RGB")
    box = (max(0, x - SIZE[0] // 2), max(0, y - SIZE[1] // 2))
    box = box + (box[0] + SIZE[0], box[1] + SIZE[1])
    inset = frame.crop(box).resize((SIZE[0] * ZOOM, SIZE[1] * ZOOM), Image.NEAREST)
    ring = ImageDraw.Draw(inset)
    cx, cy = (x - box[0]) * ZOOM, (y - box[1]) * ZOOM
    ring.ellipse((cx - 26, cy - 26, cx + 26, cy + 26), outline=(255, 237, 187), width=2)
    left, top = frame.width - inset.width - 16, frame.height - inset.height - 16
    draw = ImageDraw.Draw(frame)
    draw.rectangle(box, outline=(255, 237, 187))
    frame.paste(inset, (left, top))
    draw.rectangle((left - 2, top - 2, left + inset.width + 1, top + inset.height + 1), outline=(255, 237, 187), width=2)
    draw.text((left + 6, top + 6), "4x zoom: the ringed spot is where the seed lands", fill=(255, 237, 187))
    frame.save(path)
print("inset added to", len(names) - first, "frames")
