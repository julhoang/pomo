"""Generate the alarm; no third party runtime assets or dependencies."""
import math
import pathlib
import struct
import sys
import wave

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
