"""Draws the sign-up sheet, hands the scene to render.c and saves logo and icon."""
import os, subprocess, sys, tempfile
import numpy as np
from PIL import Image, ImageDraw, ImageFont, ImageFilter
from texture import noise, smooth, blp

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, "out")
MEDIA = os.path.join(HERE, "..", "Media")
FONT = "/usr/share/fonts/noto/NotoSerifDisplay-Black.ttf"


def scribble(draw, rng, x, y, width, height, pen):
    """One handwritten word: joined loops, some of them tall, some of them hanging below the line."""
    letters = max(3, int(width / (height * 0.62)))
    points, step = [], width / letters
    for letter in range(letters):
        kind = "tall" if letter == 0 else rng.choice(["low", "low", "low", "tall", "drop", "hump", "hump"])
        rise = {"tall": 1.75, "low": 0.80, "hump": 0.85, "drop": 0.75}[kind] * rng.uniform(0.9, 1.1)
        loop = {"tall": 0.42, "low": 0.40, "hump": 0.12, "drop": 0.38}[kind]
        for t in np.linspace(0, 2 * np.pi, 26, endpoint=False):
            up = (1 - np.cos(t)) / 2 * rise
            if kind == "drop" and t > np.pi:
                up -= 1.15 * np.sin((t - np.pi) / 2 * 2) ** 2 * 0.9
            across = letter + t / (2 * np.pi) - loop * np.sin(t)
            points.append((x + across * step + up * height * 0.42, y - up * height * 0.62, t))
    last = None
    for px, py, t in points:
        thick = pen * (0.55 + 0.75 * max(0.0, np.sin(t - np.pi)))
        if last:
            draw.line([last, (px, py)], fill=255, width=max(2, int(round(thick))))
        r = thick / 2
        draw.ellipse([px - r, py - r, px + r, py + r], fill=255)
        last = (px, py)


def sheet(size=1536):
    shape = (size, size)
    cloud, grain = noise(shape, (9, 7), 11, 5, False), noise(shape, (420, 420), 12, 2, False)
    fibre = noise(shape, (500, 26), 13, 2, False)
    light = 0.93 + 0.22 * (cloud - 0.5) + 0.06 * (grain - 0.5) + 0.05 * (fibre - 0.5)
    yy, xx = np.mgrid[0:size, 0:size] / size
    edge = np.minimum(np.minimum(xx, 1 - xx) * 0.81, np.minimum(yy, 1 - yy)) + (noise(shape, (30, 30), 14, 3, False) - 0.5) * 0.02
    burn = np.exp(-np.maximum(edge, 0) / 0.022)
    paper = np.array([0.88, 0.74, 0.50])[None, None] * light[..., None]
    paper = paper * (1 - 0.60 * burn[..., None]) + np.array([0.34, 0.19, 0.08])[None, None] * (0.60 * burn[..., None])

    ink = Image.new("L", (size, size), 0)
    draw = ImageDraw.Draw(ink)
    rng = np.random.default_rng(23)
    font = ImageFont.truetype(FONT, int(size * 0.195))
    box = draw.textbbox((0, 0), "ENLIST", font=font)
    draw.text(((size - box[2] - box[0]) / 2, size * 0.045 - box[1]), "ENLIST", font=font, fill=255)
    top = size * 0.045 + (box[3] - box[1]) + size * 0.035
    for offset, thick in ((0, 9), (18, 4)):
        draw.line([(size * 0.09, top + offset), (size * 0.91, top + offset)], fill=255, width=thick)
    y = size * 0.345
    while y < size * 0.93:
        x, end = size * 0.10, size * rng.uniform(0.72, 0.90)
        while x < end:
            width = min(size * rng.uniform(0.12, 0.30), end - x)
            if width > size * 0.06:
                scribble(draw, rng, x, y, width, size * 0.040, 9)
            x += width + size * 0.045
        draw.line([(size * 0.09, y + size * 0.034), (size * 0.91, y + size * 0.034)], fill=120, width=3)
        y += size * 0.083
    ink = np.asarray(ink.filter(ImageFilter.GaussianBlur(1.1)), dtype=float) / 255
    ink = np.clip(ink * (0.80 + 0.35 * noise(shape, (90, 90), 15, 3, False)), 0, 0.95)
    return paper * (1 - ink[..., None]) + np.array([0.075, 0.035, 0.018])[None, None] * ink[..., None]


def planks():
    wood = np.asarray(Image.open(os.path.join(OUT, "Board.png")).convert("RGB"), dtype=float) / 255
    return wood * 0.9


def tone(linear):
    x = linear * 0.86
    x = (x * (2.51 * x + 0.03)) / (x * (2.43 * x + 0.59) + 0.14)
    return np.clip(x, 0, 1) ** (1 / 2.2)


def render(program, size, samples, *view):
    with tempfile.TemporaryDirectory() as folder:
        paths = {}
        for name, image in (("sheet", sheet()), ("wood", planks())):
            paths[name] = os.path.join(folder, name)
            (np.clip(image, 0, 1) ** 2.2).astype(np.float32).tofile(paths[name])
        out = os.path.join(folder, "out")
        subprocess.run([program, str(size), str(samples), paths["sheet"], "1536", paths["wood"], "512", out, *map(str, view)], check=True)
        return np.fromfile(out, dtype=np.float32).reshape(size, size, 3)


def shot(name, size, samples, *view):
    big = tone(render(sys.argv[1], size * 2, samples, *view))
    image = Image.fromarray((big * 255 + 0.5).astype(np.uint8)).resize((size, size), Image.LANCZOS)
    image.save(os.path.join(OUT, name + ".png"))
    return image


if __name__ == "__main__":
    quality = int(sys.argv[2])
    shot("Logo", 512, quality)
    small = shot("Closeup", 256, quality, 0.118, 0.06, -0.10).resize((128, 128), Image.LANCZOS)
    small = small.filter(ImageFilter.UnsharpMask(1.2, 60, 0)).convert("RGBA")
    small.save(os.path.join(OUT, "Icon.png"))
    blp(os.path.join(OUT, "Icon.png"), os.path.join(MEDIA, "Icon.blp"))
