"""Synthesize the release soundtrack locally using NumPy and FFmpeg."""
from pathlib import Path
import subprocess
import tempfile
import wave

import numpy as np

RATE = 24000
OUTPUT = Path(__file__).resolve().parents[1] / "game/audio"
RNG = np.random.default_rng(621)


def tone(note, seconds, decay, shape=(1, .22, .08)):
    t = np.arange(round(seconds * RATE)) / RATE
    phase = 2 * np.pi * 440 * 2 ** ((note - 69) / 12) * t
    signal = sum(level * np.sin(phase * harmonic) for harmonic, level in enumerate(shape, 1))
    return signal * envelope(t, seconds, decay)


def envelope(t, seconds, decay):
    return np.minimum(t * 230, 1) * np.exp(-decay * t) * np.clip((seconds - t) * 75, 0, 1)


def noise(seconds, decay):
    t = np.arange(round(seconds * RATE)) / RATE
    return RNG.uniform(-1, 1, t.size) * envelope(t, seconds, decay)


def mix(track, start, sound, gain):
    indices = (round(start * RATE) + np.arange(sound.size)) % track.size
    track[indices] += gain * sound


def wav(path, samples):
    with wave.open(str(path), "wb") as file:
        file.setparams((1, 2, RATE, 0, "NONE", "not compressed"))
        file.writeframes((np.clip(samples, -1, 1) * 32767).astype("<i2").tobytes())


def music(service):
    beat = .5 if service else .75
    bars = 60 if service else 16
    track = np.zeros(round(bars * 4 * beat * RATE))
    roots = (50, 46, 48, 45)
    phrases = ((62, 65, 67, 69), (70, 69, 65, 62), (67, 69, 72, 67), (65, 64, 62, 57))
    for bar in range(bars):
        start = 4 * beat * bar
        root = roots[bar % 4]
        phrase = phrases[(bar + bar // 8) % 4]
        for index, offset in enumerate((0, .75, 1.5, 2.75) if service else (0, 1, 2.5)):
            mix(track, start + offset * beat, tone(phrase[index], 1.35, 4.8, (1, .64, .22, .13)), .21)
        for offset, bass in ((0, root), (2, root + 7)):
            mix(track, start + offset * beat, tone(bass, 1.3, 3.3), .15)
        if service:
            for offset in (0, 1, 2, 3, 3.5):
                mix(track, start + offset * beat, noise(.15, 27), .055)
            mix(track, start, tone(33, .3, 14), .13)
    return track


def main():
    OUTPUT.mkdir(parents=True, exist_ok=True)
    effects = {
        "entry": ([(0, 83), (.11, 88)], .43, 11),
        "greet": ([(0, 72), (.075, 76), (.15, 81)], .39, 13),
        "order": ([(0, 58), (.05, 63)], .15, 30),
        "toast": ([(0, 93), (.025, 97)], .28, 17),
        "cash": ([(0, 76), (.08, 84), (.16, 88)], .40, 15),
    }
    for name, (notes, duration, decay) in effects.items():
        track = np.zeros(round(duration * RATE))
        for start, note in notes:
            mix(track, start, tone(note, duration - start, decay, (1, .4, .25)), .26)
        wav(OUTPUT / f"{name}.wav", track)
    sizzle = noise(.63, 5)
    sizzle += (RNG.random(sizzle.size) < .025) * noise(.63, 4) * 1.9
    wav(OUTPUT / "cook.wav", sizzle * .27)
    with tempfile.TemporaryDirectory() as directory:
        scratch = Path(directory) / "score.wav"
        for name, service in (("service", True), ("management", False)):
            wav(scratch, music(service))
            subprocess.run(["ffmpeg", "-v", "error", "-nostdin", "-threads", "1", "-y", "-i", str(scratch),
                            "-c:a", "libvorbis", "-q:a", "4", str(OUTPUT / f"{name}.ogg")], check=True)


if __name__ == "__main__":
    main()
