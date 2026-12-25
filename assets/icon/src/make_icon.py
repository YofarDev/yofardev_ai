"""Builds the icon masters from bust.webp (the avatar) and mark.png (its hair and glasses).

    uv run --with pillow assets/icon/src/make_icon.py

Then export and wire them: see README.md next to this file.
"""

from pathlib import Path

from PIL import Image, ImageChops, ImageDraw, ImageFilter

SRC = Path(__file__).parent
W = 1024
K = 2  # supersampling
HEAD = (420, 60, 1642, 1673)  # the head inside bust.webp
PINK = (233, 142, 164, 255)
CREAM = (255, 247, 232, 255)
# Tail tip of the bubble. The Android one is shorter so the bubble stays large
# inside the 66 dp safe circle.
TAIL = (120, 940)
SHORT_TAIL = (168, 872)

bust = Image.open(SRC / "bust.webp").convert("RGBA")


def sky() -> Image.Image:
    top, bottom = (132, 192, 222), (206, 230, 232)
    column = Image.new("RGBA", (1, W * K))
    for y in range(W * K):
        t = y / (W * K)
        column.putpixel((0, y), (*(round(a + (b - a) * t) for a, b in zip(top, bottom)), 255))
    return column.resize((W * K, W * K))


def character() -> Image.Image:
    """The sky, its clouds and the avatar, on the full canvas."""
    inner = sky()
    draw = ImageDraw.Draw(inner)
    for x, y, r in [(190, 700, 110), (300, 660, 120), (760, 690, 110), (860, 720, 130), (520, 800, 200)]:
        draw.ellipse([(x - r) * K, (y - r) * K, (x + r) * K, (y + r) * K], fill=(250, 246, 232, 255))
    scale = 450 * K / (HEAD[2] - HEAD[0])
    resized = bust.resize((round(bust.width * scale), round(bust.height * scale)), Image.LANCZOS)
    at = (round(512 * K - (HEAD[0] + HEAD[2]) / 2 * scale), round(160 * K - HEAD[1] * scale))
    inner.paste(resized, at, resized)
    return inner


def bubble_mask(tail: tuple[int, int]) -> Image.Image:
    mask = Image.new("L", (W * K, W * K))
    draw = ImageDraw.Draw(mask)
    draw.ellipse([92 * K, 92 * K, 932 * K, 890 * K], fill=255)
    draw.polygon([(190 * K, 700 * K), (tail[0] * K, tail[1] * K), (420 * K, 850 * K)], fill=255)
    return mask


def bubble(tail: tuple[int, int]) -> Image.Image:
    """The character in its cream-rimmed speech bubble, on transparent."""
    mask = bubble_mask(tail)
    rim = mask.filter(ImageFilter.GaussianBlur(14)).point(lambda v: 255 if v > 6 else 0)
    out = Image.new("RGBA", (W * K, W * K))
    out.paste(CREAM, (0, 0), rim)
    out.paste(character(), (0, 0), mask)
    return out


def fit_circle(art: Image.Image, diameter: int) -> Image.Image:
    """Scales and centres the art so that all of it lies inside the circle."""
    art = art.crop(art.getbbox())
    alpha = art.getchannel("A").point(lambda v: 255 if v > 16 else 0).load()
    cx, cy = art.width / 2, art.height / 2
    reach = max(
        ((x - cx) ** 2 + (y - cy) ** 2) ** 0.5
        for x in range(0, art.width, 3)
        for y in range(0, art.height, 3)
        if alpha[x, y]
    )
    scale = diameter / 2 / reach
    art = art.resize((round(art.width * scale), round(art.height * scale)), Image.LANCZOS)
    out = Image.new("RGBA", (W, W))
    out.alpha_composite(art, ((W - art.width) // 2, (W - art.height) // 2))
    return out


def mono() -> Image.Image:
    """One flat shape: the bubble with the hair, glasses and smile cut out."""
    mark = Image.open(SRC / "mark.png").convert("L")
    width = 540 * K
    mark = mark.resize((width, round(mark.height * width / mark.width)), Image.LANCZOS)
    holes = Image.new("L", (W * K, W * K))
    holes.paste(mark, ((W * K - mark.width) // 2, 495 * K - mark.height // 2))
    out = Image.new("RGBA", (W * K, W * K), (255, 255, 255, 0))
    out.putalpha(ImageChops.subtract(bubble_mask(SHORT_TAIL), holes))
    return out


full = bubble(TAIL)
icon = Image.new("RGBA", full.size, PINK)
icon.alpha_composite(full)
icon.resize((W, W), Image.LANCZOS).convert("RGB").save(SRC / "icon.png")
full.resize((W, W), Image.LANCZOS).save(SRC / "ios_symbol.png")
fit_circle(bubble(SHORT_TAIL), 620).save(SRC / "android_fg.png")
fit_circle(mono(), 620).save(SRC / "android_mono.png")

# macOS draws no mask of its own: rounded square with the margin of Apple's grid
tile = icon.resize((824 * K, 824 * K), Image.LANCZOS)
round_mask = Image.new("L", tile.size)
ImageDraw.Draw(round_mask).rounded_rectangle([0, 0, *tile.size], radius=186 * K, fill=255)
mac = Image.new("RGBA", (W * K, W * K))
mac.paste(tile, (100 * K, 100 * K), round_mask)
mac.resize((W, W), Image.LANCZOS).save(SRC / "macos.png")

# Web maskable icons: the whole bubble inside the 80 % safe circle
maskable = Image.new("RGBA", (W, W), PINK)
maskable.alpha_composite(fit_circle(bubble(SHORT_TAIL), 800))
maskable.convert("RGB").save(SRC / "web_maskable.png")
