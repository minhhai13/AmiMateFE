"""Vẽ icon của app (robot nháy mắt) cho iOS và Android. Chạy: python3 tool/make_icons.py"""

import json
import struct
import zlib
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
IOS = ROOT / "ios/Runner/Assets.xcassets/AppIcon.appiconset"
RES = ROOT / "android/app/src/main/res"

BACK, OFF, ON = (11, 11, 12), (38, 38, 42), (252, 252, 255)
GRID = 13  # số chấm mỗi chiều
EDGE = 112 / 1024  # từ mép tới tâm chấm ngoài cùng
STEP = (1 - 2 * EDGE) / (GRID - 1)

SHAPES = [
    (1, 2, [".##.", "####", "####", "####", ".##."]),
    (8, 3, [".##.", "####", "#..#"]),
    (3, 9, ["#.....#", ".#####."]),
]
LIT = {
    (x + dx, y + dy)
    for x, y, rows in SHAPES
    for dy, row in enumerate(rows)
    for dx, cell in enumerate(row)
    if cell == "#"
}


def png(path, size, radius=0.0):
    """radius > 0 thì bo góc và nền ngoài trong suốt; iOS cần ảnh vuông không trong suốt."""
    channels = 4 if radius else 3
    corner = radius * size
    raw = bytearray()
    for py in range(size):
        raw.append(0)
        v = (py + 0.5) / size
        gy = round((v - EDGE) / STEP)
        for px in range(size):
            u = (px + 0.5) / size
            gx = round((u - EDGE) / STEP)
            is_on = (gx, gy) in LIT
            reach = STEP * (0.44 if is_on else 0.13) * size
            far = (((u - EDGE - gx * STEP) ** 2 + (v - EDGE - gy * STEP) ** 2) ** 0.5) * size
            cover = min(1, max(0, reach - far + 0.5))
            ink = ON if is_on else OFF
            raw.extend(round(b + (i - b) * cover) for b, i in zip(BACK, ink))
            if radius:
                dx = max(corner - px - 0.5, px + 0.5 - (size - corner), 0)
                dy = max(corner - py - 0.5, py + 0.5 - (size - corner), 0)
                raw.append(round(255 * min(1, max(0, corner - (dx * dx + dy * dy) ** 0.5 + 0.5))))

    def chunk(kind, data):
        body = kind + data
        return struct.pack(">I", len(data)) + body + struct.pack(">I", zlib.crc32(body))

    head = struct.pack(">IIBBBBB", size, size, 8, 6 if radius else 2, 0, 0, 0)
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_bytes(
        b"\x89PNG\r\n\x1a\n"
        + chunk(b"IHDR", head)
        + chunk(b"IDAT", zlib.compress(bytes(raw), 9))
        + chunk(b"IEND", b"")
    )


def dots(cells, radius):
    """Icon thích ứng rộng 108, phần luôn nhìn thấy là 72 ở giữa."""
    r = 72 * STEP * radius
    path = "".join(
        f"M{18 + 72 * (EDGE + x * STEP) - r:.2f},{18 + 72 * (EDGE + y * STEP):.2f}"
        f"a{r:.2f},{r:.2f} 0 1,0 {2 * r:.2f},0a{r:.2f},{r:.2f} 0 1,0 {-2 * r:.2f},0"
        for x, y in sorted(cells)
    )
    return path


def vector(name, *paths):
    body = "\n".join(
        f'    <path android:fillColor="{color}" android:pathData="{data}" />'
        for color, data in paths
    )
    (RES / "drawable" / name).write_text(
        '<vector xmlns:android="http://schemas.android.com/apk/res/android"\n'
        '    android:width="108dp" android:height="108dp"\n'
        '    android:viewportWidth="108" android:viewportHeight="108">\n'
        f"{body}\n</vector>\n"
    )


def main():
    done = set()
    for image in json.loads((IOS / "Contents.json").read_text())["images"]:
        name = image["filename"]
        if name in done:
            continue
        done.add(name)
        png(IOS / name, round(float(image["size"].split("x")[0]) * int(image["scale"][0])))

    for folder, size in {"mdpi": 48, "hdpi": 72, "xhdpi": 96, "xxhdpi": 144, "xxxhdpi": 192}.items():
        png(RES / f"mipmap-{folder}/ic_launcher.png", size, radius=0.22)

    around = {(x, y) for x in range(-4, GRID + 4) for y in range(-4, GRID + 4)} - LIT
    vector("ic_launcher_background.xml",
           ("#0B0B0C", "M0,0h108v108h-108z"), ("#26262A", dots(around, 0.13)))
    vector("ic_launcher_foreground.xml", ("#FCFCFF", dots(LIT, 0.44)))
    adaptive = RES / "mipmap-anydpi-v26/ic_launcher.xml"
    adaptive.parent.mkdir(exist_ok=True)
    adaptive.write_text(
        '<?xml version="1.0" encoding="utf-8"?>\n'
        '<adaptive-icon xmlns:android="http://schemas.android.com/apk/res/android">\n'
        '    <background android:drawable="@drawable/ic_launcher_background" />\n'
        '    <foreground android:drawable="@drawable/ic_launcher_foreground" />\n'
        '    <monochrome android:drawable="@drawable/ic_launcher_foreground" />\n'
        "</adaptive-icon>\n"
    )


if __name__ == "__main__":
    main()
