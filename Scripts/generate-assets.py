"""Generate original icon and alarm; no third party runtime assets or dependencies."""
import math
import pathlib
import struct
import sys
import wave
import zlib

output = pathlib.Path(sys.argv[1])
output.mkdir(parents=True, exist_ok=True)

with wave.open(str(output / "Alarm.wav"), "wb") as sound:
    rate = 22050
    sound.setparams((1, 2, rate, 0, "NONE", "not compressed"))
    samples = []
    for i in range(int(rate * 1.35)):
        t = i / rate
        value = 0.0
        for onset, frequency in [(0.0, 880), (0.24, 1174.66)]:
            age = t - onset
            if age >= 0:
                envelope = min(1, age / 0.012) * math.exp(-age * 4.5)
                value += envelope * (math.sin(2 * math.pi * frequency * age) + 0.15 * math.sin(4 * math.pi * frequency * age))
        samples.append(struct.pack("<h", int(max(-1, min(1, value * 0.32)) * 32767)))
    sound.writeframes(b"".join(samples))

def png(size):
    # Supersampled geometric clock tile, transparent outside rounded corners.
    rows = bytearray()
    for y in range(size):
        rows.append(0)
        for x in range(size):
            u, v = (x + 0.5) / size, (y + 0.5) / size
            dx, dy = max(abs(u - 0.5) - 0.29, 0), max(abs(v - 0.5) - 0.29, 0)
            inside = math.hypot(dx, dy) < 0.17
            distance = math.hypot(u - 0.5, v - 0.5)
            ring = abs(distance - 0.285) < 0.014
            hand1 = abs(u - 0.5) < 0.014 and 0.31 < v < 0.51
            # Distance to segment from clock center to lower-right.
            a, b = 0.12, 0.08
            q = max(0, min(1, ((u - 0.5) * a + (v - 0.5) * b) / (a*a+b*b)))
            hand2 = math.hypot(u - 0.5 - q*a, v - 0.5 - q*b) < 0.014
            dot = math.hypot(u - 0.5, v - 0.215) < 0.025
            if not inside: color = (0, 0, 0, 0)
            elif dot: color = (246, 65, 47, 255)
            elif ring or hand1 or hand2: color = (245, 245, 247, 255)
            else:
                shade = int(24 + 13 * (1-v))
                color = (shade, shade, shade + 2, 255)
            rows.extend(color)
    def chunk(kind, data):
        return struct.pack(">I", len(data)) + kind + data + struct.pack(">I", zlib.crc32(kind + data))
    return b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", size, size, 8, 6, 0, 0, 0)) + chunk(b"IDAT", zlib.compress(rows)) + chunk(b"IEND", b"")

icons = [(b"icp4", 16), (b"icp5", 32), (b"icp6", 64), (b"ic07", 128), (b"ic08", 256), (b"ic09", 512), (b"ic10", 1024)]
payload = bytearray()
for kind, size in icons:
    data = png(size)
    payload.extend(kind + struct.pack(">I", len(data) + 8) + data)
(output / "AppIcon.icns").write_bytes(b"icns" + struct.pack(">I", len(payload) + 8) + payload)
