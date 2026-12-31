"""Paints the notice board: planks, eight pinned cards, the reading page and the wax seal."""
import os
import numpy as np
from texture import noise, smooth, blur, paper, ball, over, save, blp

HERE = os.path.dirname(os.path.abspath(__file__))
MEDIA = os.path.join(HERE, "..", "Media")
OUT = os.path.join(HERE, "out")
os.makedirs(OUT, exist_ok=True)


def planks(size=512, rows=4):
    height = size // rows
    rgb = np.zeros((size, size, 3))
    rng = np.random.default_rng(5)
    for row in range(rows):
        shape = (height, size)
        bend = noise(shape, (2, 3), 40 + row, 3) - 0.5
        yy, xx = np.mgrid[0:height, 0:size].astype(float)
        knot = 0
        for _ in range(2):
            kx, ky = rng.uniform(60, size - 60), rng.uniform(28, height - 28)
            distance = np.hypot((xx - kx) / 2.6, yy - ky)
            knot = knot + np.exp(-(distance / 15) ** 2)
        rings = np.sin((yy + bend * 34 + knot * 26) * 0.55 + 7 * noise(shape, (3, 1), 60 + row, 2))
        fine = noise(shape, (64, 4), 80 + row, 3)
        streak = noise(shape, (18, 2), 90 + row, 4)
        light = 0.62 + 0.10 * rings + 0.30 * (fine - 0.5) + 0.55 * (streak - 0.5) - 0.28 * np.clip(knot, 0, 1)
        light *= rng.uniform(0.88, 1.08)
        tone = np.array([112, 74, 45]) / 255.0 * rng.uniform(0.94, 1.06, 3)
        plank = tone[None, None] * light[..., None]
        from_edge = np.minimum(yy, height - 1 - yy)
        plank *= (0.30 + 0.70 * smooth(0, 5, from_edge))[..., None]
        plank += (0.05 * np.exp(-((yy - 4) / 1.3) ** 2))[..., None]
        rgb[row * height:(row + 1) * height] = plank
    return np.dstack([rgb, np.ones((size, size))])


def cards():
    sheet = np.zeros((512, 512, 4))
    tilts = [-0.7, 0.5, 0.9, -0.4, 0.3, -0.9, 0.6, -0.2]
    for index, tilt in enumerate(tilts):
        cell = (128, 256)
        card = paper(cell, (7, 12, 247, 112), 200 + index * 11, tilt, 1.7)
        nail = ball(cell, (128 + (index * 37 % 41 - 20) * 0.5, 17), 4.6, (150, 150, 158) if index % 2 else (176, 140, 74))
        card = over(nail, card)
        row, column = divmod(index, 2)
        sheet[row * 128:(row + 1) * 128, column * 256:(column + 1) * 256] = card
    return sheet


def page():
    return paper((512, 512), (12, 8, 498, 500), 77, 0, 2.6, (0.7, 1.0), (0.34, 0.67), 0.012)


def seal(size=64):
    shape = (size, size)
    yy, xx = np.mgrid[0:size, 0:size].astype(float)
    angle = np.arctan2(yy - 31, xx - 31)
    wobble = 23 + 1.6 * np.sin(angle * 5 + 1) + 1.1 * np.sin(angle * 9)
    r = np.hypot(xx - 31, yy - 31)
    alpha = np.clip(wobble - r + 0.5, 0, 1)
    ring = np.exp(-((r - 15.5) / 1.6) ** 2)
    rim = np.exp(-((r - wobble + 3.2) / 2.2) ** 2)
    slope = (-(xx - 31) * 0.6 - (yy - 31) * 0.8) / np.maximum(r, 1)
    light = 0.74 + 0.30 * rim * slope - 0.26 * ring * slope + 0.05 * (noise(shape, (6, 6), 9) - 0.5)
    # A quill stroke pressed into the wax.
    stroke = np.abs((xx - 31) + (yy - 31)) / 1.414
    along = ((xx - 31) - (yy - 31)) / 1.414
    feather = np.clip(1 - stroke / (4.2 * smooth(-11, 3, along) * (1 - smooth(6, 11, along)) + 0.9), 0, 1)
    light += 0.34 * feather
    rgb = np.array([158, 32, 26])[None, None] / 255.0 * light[..., None]
    rgb += 0.35 * np.clip(rim * slope - 0.55, 0, 1)[..., None]
    shadow = np.roll(np.roll(blur(alpha, 2.2), 2, 0), 2, 1) * 0.6
    return over(np.dstack([rgb, alpha]), np.dstack([np.zeros((size, size, 3)), shadow]))


for name, image in (("Board", planks()), ("Cards", cards()), ("Page", page()), ("Seal", seal())):
    png = os.path.join(OUT, name + ".png")
    save(image, png)
    blp(png, os.path.join(MEDIA, name + ".blp"))
