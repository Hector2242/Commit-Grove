"""Paints game/art/plants/leaf_puffs.png: four sprays of leaves that build up a crown.

Red is the tone of each leaf and alpha its outline. plant.gdshader turns the tone into the
species' own colors, so one picture serves the oak and the cherry. Run it again after a change:
    python art_src/python/make_leaf_puffs.py
"""
import math
import random
from pathlib import Path
from PIL import Image, ImageDraw

SIZE, SHARP = 40, 8
OUT = Path(__file__).resolve().parents[2] / "game/art/plants/leaf_puffs.png"


def leaf(draw, x, y, length, width, angle, tone):
    """One leaf: a pointed oval, lighter on the half that faces up."""
    steps, sides = 9, ([], [])
    ax, ay = math.cos(angle), math.sin(angle)
    for i in range(steps + 1):
        u = i / steps
        w = width * math.sin(math.pi * u ** 0.8)
        for k, s in enumerate((-1, 1)):
            sides[k].append(((x + ax * length * u - ay * w * s) * SHARP, (y + ay * length * u + ax * w * s) * SHARP))
    spine = [((x + ax * length * i / steps) * SHARP, (y + ay * length * i / steps) * SHARP) for i in range(steps + 1)]
    upper = 0 if ax < 0 else 1
    for k in (0, 1):
        lit = tone + (26 if (k == upper) == (ax < 0) else -16)
        draw.polygon(sides[k] + spine[::-1], fill=(round(max(0, min(255, lit))), 0, 0, 255))


def spray(rng):
    big = Image.new("RGBA", (SIZE * SHARP, SIZE * SHARP), (0, 0, 0, 0))
    draw = ImageDraw.Draw(big)
    middle = SIZE / 2
    draw.ellipse([(middle - 6.5) * SHARP, (middle - 6.5) * SHARP, (middle + 6.5) * SHARP, (middle + 6.5) * SHARP], fill=(128, 0, 0, 255))
    # Back leaves first and dark, front leaves last and pale, all pointing outward.
    for ring, (many, reach, low, high) in enumerate(((13, 11.5, 88, 112), (11, 7.0, 118, 146), (7, 2.5, 150, 182))):
        for i in range(many):
            angle = math.tau * (i + rng.random() * 0.7) / many + ring
            start = reach * rng.uniform(0.55, 1.0) * 0.62
            leaf(draw, middle + math.cos(angle) * start, middle + math.sin(angle) * start * 0.92,
                 rng.uniform(6.0, 8.8), rng.uniform(1.9, 2.8), angle + rng.uniform(-0.55, 0.55), rng.uniform(low, high))
    small = big.resize((SIZE, SIZE), Image.BOX)
    pixels = small.load()
    for y in range(SIZE):
        for x in range(SIZE):
            r, g, b, a = pixels[x, y]
            tone = min(255, round(r * 255 / a)) if a else 0
            pixels[x, y] = (tone, tone, tone, 255 if a > 118 else 0)
    return small


def main():
    rng = random.Random(12)
    sheet = Image.new("RGBA", (SIZE * 2, SIZE * 2), (0, 0, 0, 0))
    for i in range(4):
        sheet.paste(spray(rng), (i % 2 * SIZE, i // 2 * SIZE))
    # Bleed the tone outward so mipmaps never pull in black.
    solid = sheet.copy()
    for _ in range(6):
        wide = Image.new("RGBA", sheet.size, (0, 0, 0, 0))
        for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
            wide.alpha_composite(solid.transform(sheet.size, Image.AFFINE, (1, 0, dx, 0, 1, dy)))
        wide.alpha_composite(solid)
        solid = wide
    r, g, b, _ = solid.split()
    Image.merge("RGBA", (r, g, b, sheet.getchannel("A"))).save(OUT)


if __name__ == "__main__":
    main()
