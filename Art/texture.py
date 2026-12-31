"""Small helpers for painting the addon's textures: noise, paper, wood and the BLP container."""
import struct, subprocess, tempfile, os
import numpy as np
from PIL import Image, ImageFilter


def noise(shape, cells, seed, octaves=4, tile=True):
    """Smooth fractal noise from 0 to 1. cells = (rows, columns) of the coarsest octave."""
    h, w = shape
    rng = np.random.default_rng(seed)
    total, weight, out = 0.0, 1.0, np.zeros(shape)
    for octave in range(octaves):
        cy, cx = max(1, int(cells[0] * 2 ** octave)), max(1, int(cells[1] * 2 ** octave))
        grid = rng.random((cy + 1, cx + 1))
        if tile:
            grid[-1], grid[:, -1] = grid[0], grid[:, 0]
        y, x = np.linspace(0, cy, h, endpoint=False), np.linspace(0, cx, w, endpoint=False)
        iy, ix = y.astype(int), x.astype(int)
        fy, fx = y - iy, x - ix
        fy, fx = (fy * fy * (3 - 2 * fy))[:, None], (fx * fx * (3 - 2 * fx))[None, :]
        a, b = grid[iy][:, ix], grid[iy][:, ix + 1]
        c, d = grid[iy + 1][:, ix], grid[iy + 1][:, ix + 1]
        out += weight * ((a * (1 - fx) + b * fx) * (1 - fy) + (c * (1 - fx) + d * fx) * fy)
        total += weight
        weight *= 0.5
    return out / total


def smooth(low, high, value):
    t = np.clip((value - low) / (high - low), 0, 1)
    return t * t * (3 - 2 * t)


def blur(array, radius):
    image = Image.fromarray((np.clip(array, 0, 1) * 255).astype(np.uint8))
    return np.asarray(image.filter(ImageFilter.GaussianBlur(radius)), dtype=float) / 255


def paper(shape, rect, seed, tilt=0.0, ragged=2.0, stretch=(1.0, 1.0), folds=(), stains=0.045):
    """An aged sheet with soft shadow on a transparent ground. Returns RGBA floats."""
    h, w = shape
    x0, y0, x1, y1 = rect
    yy, xx = np.mgrid[0:h, 0:w].astype(float)
    cx, cy, a = (x0 + x1) / 2, (y0 + y1) / 2, np.radians(tilt)
    u = (xx - cx) * np.cos(a) + (yy - cy) * np.sin(a)
    v = -(xx - cx) * np.sin(a) + (yy - cy) * np.cos(a)
    edge = (noise(shape, (h / 26 * stretch[1], w / 26 * stretch[0]), seed, 3, False) - 0.5) * 2 * ragged
    inside = np.minimum((x1 - x0) / 2 - np.abs(u), (y1 - y0) / 2 - np.abs(v)) + edge
    mask = np.clip(inside + 0.5, 0, 1)

    cloud = noise(shape, (h / 90 * stretch[1] + 1, w / 90 * stretch[0] + 1), seed + 1, 5, False)
    grain = noise(shape, (h / 3, w / 3), seed + 2, 2, False)
    fibre = noise(shape, (h / 2, w / 40 + 1), seed + 3, 2, False)
    light = 0.90 + 0.20 * (cloud - 0.5) + 0.07 * (grain - 0.5) + 0.05 * (fibre - 0.5)
    stain = smooth(0.62, 0.80, noise(shape, (h / 120 * stretch[1] + 1, w / 120 * stretch[0] + 1), seed + 4, 3, False))
    light -= stains * stain
    for fold in folds:
        distance = v - (fold - 0.5) * (y1 - y0)
        light += 0.05 * np.exp(-((distance + 1.2) / 1.1) ** 2) - 0.07 * np.exp(-((distance - 1.0) / 1.4) ** 2)
    burn = np.exp(-np.maximum(inside, 0) / 7.0)
    rim = np.exp(-np.maximum(inside, 0) / 1.4)

    base = np.array([236, 214, 168]) / 255.0
    brown = np.array([150, 104, 58]) / 255.0
    dark = np.array([84, 54, 28]) / 255.0
    rgb = base[None, None] * light[..., None]
    rgb = rgb * (1 - 0.42 * burn[..., None]) + brown[None, None] * (0.42 * burn[..., None])
    rgb = rgb * (1 - 0.55 * rim[..., None]) + dark[None, None] * (0.55 * rim[..., None])

    shadow = np.roll(np.roll(blur(mask, 3.2), 3, 0), 2, 1) * 0.62
    alpha = mask + shadow * (1 - mask)
    rgb = rgb * mask[..., None] / np.maximum(alpha, 1e-6)[..., None]
    return np.dstack([rgb, alpha])


def over(top, bottom):
    """Composites two RGBA float images."""
    ta, ba = top[..., 3:4], bottom[..., 3:4]
    alpha = ta + ba * (1 - ta)
    rgb = (top[..., :3] * ta + bottom[..., :3] * ba * (1 - ta)) / np.maximum(alpha, 1e-6)
    return np.dstack([rgb, alpha])


def ball(shape, centre, radius, colour, shine=0.8, squash=1.0):
    """A round nail head or drop of wax, lit from the upper left."""
    h, w = shape
    yy, xx = np.mgrid[0:h, 0:w].astype(float)
    x, y = (xx - centre[0]) / radius, (yy - centre[1]) / (radius * squash)
    r = np.sqrt(x * x + y * y)
    z = np.sqrt(np.clip(1 - r * r, 0, 1))
    lit = np.clip(-0.5 * x - 0.6 * y + 0.62 * z, 0, 1)
    rgb = np.array(colour)[None, None] / 255.0 * (0.35 + 0.8 * lit)[..., None] + shine * (lit ** 14)[..., None]
    alpha = np.clip((1 - r) * radius + 0.5, 0, 1)
    shadow = np.clip(1 - np.hypot(xx - centre[0] - radius * 0.35, yy - centre[1] - radius * 0.55) / (radius * 1.5), 0, 1) * 0.55
    return over(np.dstack([rgb, alpha]), np.dstack([np.zeros((h, w, 3)), shadow]))


def save(array, path):
    Image.fromarray((np.clip(array, 0, 1) * 255 + 0.5).astype(np.uint8)).save(path)


def blp(png, path):
    """Packs a PNG as DXT5 with mipmaps into a BLP2 file."""
    with tempfile.TemporaryDirectory() as folder:
        dds = os.path.join(folder, "t.dds")
        subprocess.run(["magick", png, "-define", "dds:compression=dxt5", "-define", "dds:cluster-fit=true",
                        "-define", "dds:mipmaps=12", dds], check=True)
        data = open(dds, "rb").read()
    height, width = struct.unpack("<II", data[12:20])
    body, offsets, sizes, position = data[128:], [], [], 1172
    w, h, used = width, height, 0
    while len(offsets) < 16:
        size = max(1, (w + 3) // 4) * max(1, (h + 3) // 4) * 16
        if used + size > len(body):
            break
        offsets.append(position + used)
        sizes.append(size)
        used += size
        if w == 1 and h == 1:
            break
        w, h = max(1, w // 2), max(1, h // 2)
    header = b"BLP2" + struct.pack("<IBBBBII", 1, 2, 8, 7, 1, width, height)
    header += struct.pack("<16I", *(offsets + [0] * (16 - len(offsets))))
    header += struct.pack("<16I", *(sizes + [0] * (16 - len(sizes))))
    header += b"\0" * 1024
    open(path, "wb").write(header + body[:used])
