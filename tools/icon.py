"""Draws the app's icon, a room's corner in lines of light, into App/Icon. Needs Pillow."""
from pathlib import Path

from PIL import Image, ImageChops, ImageDraw, ImageFilter

S = 1024
CYAN, GREEN, AMBER = (64, 242, 255), (89, 255, 153), (255, 184, 64)


def main():
    out = Image.new("RGB", (S, S), (4, 9, 16))
    # the corner seen from inside the room: where two walls meet the floor and the ceiling
    top, foot = (512, 300), (512, 640)
    left, right = -80, S + 80
    lines = [
        (top, (left, 60), CYAN, 10), (top, (right, 60), CYAN, 10),
        (foot, (left, 1010), CYAN, 10), (foot, (right, 1010), CYAN, 10),
        (top, foot, GREEN, 22),
    ]
    for i in range(1, 5):  # the mesh on the walls, closer together towards the corner
        t = (i / 5) ** 1.4
        for side in (left, right):
            x = 512 + (side - 512) * t
            lines.append(((x, 300 - 240 * t), (x, 640 + 370 * t), CYAN, 4))
    for i in range(1, 4):
        y, far = 300 + 340 * i / 4, 60 + 950 * i / 4
        lines += [((512, y), (left, far), CYAN, 4), ((512, y), (right, far), CYAN, 4)]

    sharp = Image.new("RGB", (S, S))
    d = ImageDraw.Draw(sharp)
    for a, b, colour, width in lines:
        d.line([a, b], fill=tuple(c // 2 for c in colour) if width == 4 else colour, width=width)
    for x, y in (top, foot):
        d.ellipse([x - 34, y - 34, x + 34, y + 34], outline=AMBER, width=10)
    for blur in (40, 12):
        out = ImageChops.add(out, sharp.filter(ImageFilter.GaussianBlur(blur)))
    out = ImageChops.add(out, sharp)

    folder = Path(__file__).resolve().parents[1] / "App" / "Icon"
    folder.mkdir(exist_ok=True)
    for times in (2, 3):
        out.resize((60 * times, 60 * times), Image.LANCZOS).save(folder / f"Icon60@{times}x.png")


if __name__ == "__main__":
    main()
