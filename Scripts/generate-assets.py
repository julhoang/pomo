"""Generate the alarm; no third party runtime assets or dependencies."""
import math
import pathlib
import struct
import subprocess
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


def note(t, hz, decay, attack=0.008, partials=(), rise=0):
    """A decaying tone with optional overtones and an upward pitch glide."""
    if t < 0:
        return 0
    phase = math.tau * (hz * t + rise * (t - 0.045 * (1 - math.exp(-t / 0.045))))
    tone = math.sin(phase)
    for ratio, gain in partials:
        tone += gain * math.sin(ratio * phase) * math.exp(-4 * t)
    return tone * min(1, t / attack) * math.exp(-decay * t)


def render(name, duration, peak, synth):
    # Fade to silence before the next two-second alarm repeat.
    frames = [synth(i / rate) * min(1, (duration - i / rate) / 0.06)
              for i in range(int(rate * duration))]
    scale = peak * 32767 / max(map(abs, frames))
    source = output / (name + ".wav")
    with wave.open(str(source), "wb") as sound:
        sound.setparams((1, 2, rate, 0, "NONE", "not compressed"))
        sound.writeframes(b"".join(struct.pack("<h", round(x * scale)) for x in frames))
    subprocess.run(["afconvert", "-f", "m4af", "-d", "aac", "-b", "48000",
                    source, source.with_suffix(".m4a")], check=True)
    source.unlink()


render("Bloom", 1.65, 0.42, lambda t: sum(
    note(t - i * 0.19, hz, 3.6, attack=0.055)
    for i, hz in enumerate((392, 493.88, 587.33))))
render("Drop", 0.72, 0.46, lambda t: note(t, 520, 10, rise=620))
render("Wood", 0.8, 0.56, lambda t: sum(
    note(t - onset, hz, 16, attack=0.002, partials=((2.67, 0.48), (4.1, 0.2)))
    for onset, hz in ((0, 480), (0.16, 360))))
render("Crystal", 1.65, 0.32, lambda t: note(
    t, 1318.51, 3.1, partials=((1.004, 0.45), (2.76, 0.28), (4.07, 0.12))))
render("Zen", 1.9, 0.52, lambda t: note(
    t, 246.94, 1.7, attack=0.026, partials=((2.01, 0.62), (3.03, 0.35), (5.4, 0.14))))
render("Pulse", 0.75, 0.35, lambda t: sum(
    note(t - onset, 988, 4) * min(1, max(0, (onset + 0.13 - t) / 0.018))
    for onset in (0, 0.24, 0.48)))
render("Ripple", 1.8, 0.4, lambda t: sum(
    0.82 ** i * note(t - i * 0.17, hz, 4, attack=0.028, partials=((2, 0.18),))
    for i, hz in enumerate((783.99, 587.33, 392, 783.99, 587.33))))
