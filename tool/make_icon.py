"""Draws the app icon: a 3.5 inch floppy disk.

Run from the project root:
    python tool/make_icon.py

Writes windows/runner/resources/app_icon.ico at every size Windows asks for.
The shape is drawn per size rather than scaled from one bitmap, so the small
sizes stay legible instead of turning to mush.
"""
from PIL import Image, ImageDraw

OUT = "windows/runner/resources/app_icon.ico"
SIZES = [16, 24, 32, 48, 64, 128, 256]

# Amber-on-slate, matching the editor's theme seed.
BODY = (38, 44, 54, 255)
BODY_EDGE = (24, 28, 35, 255)
SHUTTER = (176, 182, 193, 255)
SHUTTER_DARK = (128, 135, 147, 255)
LABEL = (224, 163, 62, 255)
LABEL_LINE = (150, 105, 34, 255)
HOLE = (24, 28, 35, 255)


def draw(size: int) -> Image.Image:
    """Renders the disk at `size`, working in a 64-unit space then scaling up."""
    # Supersample so edges are smooth at any size.
    scale = max(1, 512 // size)
    s = size * scale
    image = Image.new("RGBA", (s, s), (0, 0, 0, 0))
    pen = ImageDraw.Draw(image)

    def px(units: float) -> float:
        """64 design units -> pixels."""
        return units * s / 64.0

    radius = px(4)
    # Body: a rounded square with one clipped corner, as a real disk has.
    pen.rounded_rectangle(
        [px(6), px(4), px(58), px(60)],
        radius=radius,
        fill=BODY,
        outline=BODY_EDGE,
        width=max(1, int(px(1))),
    )
    # Clip the top-right corner.
    pen.polygon(
        [(px(58), px(4)), (px(58), px(14)), (px(48), px(4))],
        fill=(0, 0, 0, 0),
    )
    pen.line(
        [(px(48), px(4)), (px(58), px(14))],
        fill=BODY_EDGE,
        width=max(1, int(px(1))),
    )

    # Metal shutter across the top, with the offset slot.
    pen.rectangle([px(20), px(6), px(44), px(24)], fill=SHUTTER)
    pen.rectangle([px(20), px(6), px(27), px(24)], fill=SHUTTER_DARK)
    pen.rectangle([px(30), px(9), px(41), px(21)], fill=BODY)

    # Label, the part everyone actually recognises.
    pen.rectangle([px(14), px(32), px(50), px(56)], fill=LABEL)
    if size >= 32:
        # Write-on lines, only where there are pixels to spare.
        for offset in (38, 44, 50):
            pen.line(
                [(px(18), px(offset)), (px(46), px(offset))],
                fill=LABEL_LINE,
                width=max(1, int(px(1.2))),
            )

    # Write-protect hole, bottom left.
    if size >= 24:
        pen.rectangle([px(9), px(50), px(12), px(56)], fill=HOLE)

    return image.resize((size, size), Image.LANCZOS)


def main() -> None:
    # Largest first, with the rest appended: passing `sizes=` instead would make
    # Pillow downscale a single bitmap and throw away the per-size drawing.
    frames = [draw(size) for size in sorted(SIZES, reverse=True)]
    frames[0].save(OUT, format="ICO", append_images=frames[1:])

    from PIL import IcoImagePlugin  # noqa: F401  (registers the reader)

    with Image.open(OUT) as check:
        written = sorted(check.info["sizes"])
    print(f"wrote {OUT}")
    print(f"sizes: {[w for w, _ in written]}")


if __name__ == "__main__":
    main()
