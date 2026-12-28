"""Tạo bộ tiếng của app vào assets/sounds. Chạy: python3 tool/make_sounds.py

Tự tổng hợp hoàn toàn nên không vướng bản quyền. Cùng thang âm ngũ cung để các tiếng hợp nhau.
"""

import math
import random
import struct
import wave
from pathlib import Path

RATE = 44100
OUT = Path(__file__).resolve().parent.parent / "assets" / "sounds"


def note(length, start, end=None, *, attack=0.004, fall=5.0, soft=0.18, wobble=0.0):
    """Một nốt trượt từ tần số start tới end, tắt dần, pha chút họa âm cho ấm."""
    end = end or start
    count = int(length * RATE)
    phase = 0.0
    out = []
    for i in range(count):
        t = i / count
        pitch = start * (end / start) ** t
        pitch *= 1 + wobble * math.sin(2 * math.pi * 22 * i / RATE)
        phase += 2 * math.pi * pitch / RATE
        level = min(1, i / (attack * RATE)) * math.exp(-fall * t)
        level *= min(1, (count - i) / (0.008 * RATE))  # tắt hẳn để không kêu "tách"
        out.append(level * (math.sin(phase) + soft * math.sin(2 * phase)))
    return out


def mix(*parts):
    """Mỗi phần là (giây bắt đầu, âm lượng, mẫu)."""
    total = max(int(at * RATE) + len(samples) for at, _, samples in parts)
    out = [0.0] * total
    for at, volume, samples in parts:
        offset = int(at * RATE)
        for i, sample in enumerate(samples):
            out[offset + i] += volume * sample
    return out


def dust():
    """Tiếng rào nhẹ trôi đi, lấp lánh vài hạt."""
    rnd = random.Random(7)
    count = int(0.7 * RATE)
    low = band = 0.0
    hiss = []
    for i in range(count):
        t = i / count
        cut = 0.32 * (1 - t) + 0.05
        low += cut * band
        band += cut * (rnd.uniform(-1, 1) - low - 0.9 * band)
        hiss.append(band * min(1, t / 0.06) * (1 - t) ** 2)
    scale = (1046.5, 1174.7, 1318.5, 1568.0, 1760.0, 2093.0)
    grains = [
        (0.03 + 0.05 * i + rnd.random() * 0.03, 0.22 * (1 - i / 12),
         note(0.07, rnd.choice(scale), fall=6))
        for i in range(10)
    ]
    return mix((0, 0.5, hiss), *grains)


C5, D5, E5, G5, A5 = 523.3, 587.3, 659.3, 784.0, 880.0
C6, D6, E6, G6 = 1046.5, 1174.7, 1318.5, 1568.0

# Tên: (đỉnh âm lượng, mẫu). Tiếng nghe nhiều thì nhỏ và ngắn.
SOUNDS = {
    "tap": (0.22, note(0.045, 1250, 900, attack=0.001, fall=6)),
    "toggle": (0.3, mix((0, 1, note(0.06, G5)), (0.06, 1, note(0.11, C6)))),
    "swipe": (0.28, note(0.14, 480, 980, attack=0.02, fall=3, soft=0.05)),
    "light": (0.32, mix((0, 1, note(0.26, C5, C6, attack=0.02, fall=2.5)),
                        (0.17, 0.7, note(0.25, G6)))),
    "dark": (0.34, mix((0, 1, note(0.3, A5, 330, attack=0.02, fall=2.5)),
                       (0.2, 0.6, note(0.3, 262)))),
    "wink": (0.36, mix((0, 1, note(0.07, E5, G5)), (0.09, 1, note(0.13, C6, D6)))),
    "happy": (0.36, mix((0, 1, note(0.08, C5, E5)), (0.09, 1, note(0.08, E5, G5)),
                        (0.18, 1, note(0.16, G5, C6)))),
    "love": (0.36, mix((0, 1, note(0.16, G5, wobble=0.015)),
                       (0.15, 1, note(0.34, E6, D6, wobble=0.02, fall=3.5)))),
    "wow": (0.36, note(0.32, 420, 1250, attack=0.02, fall=2, wobble=0.02)),
    "sleepy": (0.32, mix((0, 1, note(0.18, 392, 440, attack=0.03, fall=2)),
                         (0.18, 0.9, note(0.28, 440, 294, attack=0.02, fall=3)))),
    "success": (0.4, mix((0, 1, note(0.14, C5)), (0.09, 1, note(0.14, E5)),
                         (0.18, 1, note(0.16, G5)), (0.27, 1.1, note(0.42, C6)))),
    "error": (0.4, mix((0, 1, note(0.13, 330, 294, soft=0.4)),
                       (0.14, 1, note(0.24, 247, 196, soft=0.4)))),
    "dust": (0.34, dust()),
    # Mỗi số của mã lên một nốt.
    **{
        f"digit{i + 1}": (0.26, note(0.09, pitch, attack=0.002))
        for i, pitch in enumerate((C5, D5, E5, G5, A5, C6))
    },
}


def main():
    OUT.mkdir(parents=True, exist_ok=True)
    for name, (peak, samples) in SOUNDS.items():
        gain = peak / max(abs(s) for s in samples)
        data = b"".join(struct.pack("<h", int(s * gain * 32767)) for s in samples)
        with wave.open(str(OUT / f"{name}.wav"), "wb") as f:
            f.setnchannels(1)
            f.setsampwidth(2)
            f.setframerate(RATE)
            f.writeframes(data)
        print(f"{name:8} {len(samples) / RATE * 1000:5.0f} ms  {len(data) // 1024:3} KB")


if __name__ == "__main__":
    main()
