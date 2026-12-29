"""Writes the music of the cutscenes, our own composition made from plain waves (numpy), to godot/assets/audio/.

    python3 tools/audio/make_cutscene_music.py        needs ffmpeg with libvorbis

opening.ogg: 27 s, quiet under the workshop, the beat comes in with the road, a held chord under the title.
map_intro.ogg: 13 s, the same tune, straight in.
"""
import pathlib
import subprocess
import tempfile
import wave

import numpy as np

RATE = 44100
BPM = 112.0
BEAT = 60.0 / BPM
OUT = pathlib.Path(__file__).resolve().parents[2] / "godot/assets/audio"
CHORDS = {"Am": (45, 57, 60, 64), "F": (41, 57, 60, 65), "C": (48, 55, 60, 64), "G": (43, 55, 59, 62), "Am9": (45, 57, 60, 71)}
TUNE = (76, 72, 69, 72, 74, 72, 67, 69)          # MIDI notes, one per half beat over a chord
rng = np.random.default_rng(5)


def hz(n):
    return 440.0 * 2.0 ** ((n - 69) / 12.0)


def low(x, cut):
    """Gentle low-pass through the spectrum."""
    f = np.fft.rfftfreq(len(x), 1 / RATE)
    return np.fft.irfft(np.fft.rfft(x) / (1.0 + (f / cut) ** 4), len(x))


def env(n, rise, fall):
    t = np.arange(n) / RATE
    return np.clip(t / rise, 0, 1) * np.exp(-t / fall)


def saw(f, n, detune=0.0):
    t = np.arange(n) / RATE
    x = np.zeros(n)
    for k in range(1, 40):
        if f * k > 9000:
            break
        x += np.sin(2 * np.pi * f * (1 + detune) * k * t + k) / k
    return x


class Mix:
    def __init__(self, seconds):
        self.x = np.zeros((int(seconds * RATE), 2))

    def put(self, at, s, gain=1.0, pan=0.0):
        i = int(at * RATE)
        s = s[: max(0, len(self.x) - i)]
        self.x[i : i + len(s), 0] += s * gain * (1 - max(pan, 0))
        self.x[i : i + len(s), 1] += s * gain * (1 + min(pan, 0))

    def pad(self, at, chord, seconds, gain, cut=900):
        n = int((seconds + 0.8) * RATE)
        t = np.arange(n) / RATE
        shape = np.clip(t / 0.5, 0, 1) * np.clip((seconds + 0.8 - t) / 0.8, 0, 1)
        for d, pan in ((-0.004, -0.6), (0.004, 0.6)):
            s = sum(saw(hz(k), n, d) for k in CHORDS[chord][1:])
            self.put(at, low(s, cut) * shape, gain, pan)

    def bass(self, at, chord, gain):
        n = int(BEAT * 0.5 * RATE)
        self.put(at, low(saw(hz(CHORDS[chord][0] - 12), n), 420) * env(n, 0.004, 0.16), gain)

    def pluck(self, at, note, gain, pan):
        n = int(0.7 * RATE)
        t = np.arange(n) / RATE
        f = hz(note)
        s = (np.sin(2 * np.pi * f * t) + 0.4 * np.sin(4 * np.pi * f * t) * np.exp(-t * 9) + 0.15 * np.sin(6 * np.pi * f * t) * np.exp(-t * 16)) * env(n, 0.003, 0.22)
        self.put(at, s, gain, pan)
        self.put(at + 0.75 * BEAT, s, gain * 0.35, -pan)          # an echo on the other side

    def kick(self, at, gain):
        n = int(0.32 * RATE)
        t = np.arange(n) / RATE
        self.put(at, np.sin(2 * np.pi * (46 * t + 5.2 * (1 - np.exp(-t * 32)))) * np.exp(-t * 11), gain)

    def snare(self, at, gain):
        n = int(0.22 * RATE)
        s = rng.standard_normal(n)
        self.put(at, (s - low(s, 1400)) * env(n, 0.001, 0.055) + np.sin(2 * np.pi * 185 * np.arange(n) / RATE) * env(n, 0.001, 0.05), gain)

    def hat(self, at, gain, pan=0.2):
        n = int(0.06 * RATE)
        s = rng.standard_normal(n)
        self.put(at, (s - low(s, 6500)) * env(n, 0.001, 0.014), gain, pan)

    def rise(self, at, seconds, gain):
        n = int(seconds * RATE)
        s = rng.standard_normal(n)
        self.put(at, (s - low(s, 2500)) * (np.arange(n) / n) ** 3, gain)

    def hit(self, at, gain):
        n = int(2.4 * RATE)
        s = rng.standard_normal(n)
        self.put(at, (s - low(s, 3500)) * env(n, 0.002, 0.6), gain * 0.35)
        self.kick(at, gain * 1.3)

    def bar(self, at, chord, full=True):
        """Four beats."""
        self.pad(at, chord, 4 * BEAT, 0.035)
        for k in range(8):
            t = at + k * BEAT / 2
            self.bass(t, chord, 0.30)
            self.pluck(t, TUNE[k], 0.11, 0.45 if k % 2 else -0.45)
            if full:
                self.hat(t, 0.10 if k % 2 else 0.05)
                if k % 2 == 0:
                    self.kick(t, 0.62)
                if k in (2, 6):
                    self.snare(t, 0.17)

    def save(self, name, fade):
        x = self.x
        n = int(fade * RATE)
        x[-n:] *= (np.linspace(1, 0, n) ** 1.5)[:, None]
        x = np.tanh(x * 1.1)
        x *= 0.72 / np.abs(x).max()
        with tempfile.TemporaryDirectory() as d:
            w = wave.open(d + "/a.wav", "wb")
            w.setnchannels(2), w.setsampwidth(2), w.setframerate(RATE)
            w.writeframes((x * 32767).astype("<i2").tobytes())
            w.close()
            OUT.mkdir(parents=True, exist_ok=True)
            subprocess.run(["ffmpeg", "-loglevel", "error", "-y", "-i", d + "/a.wav", "-c:a", "libvorbis", "-q:a", "3", "-fflags", "+bitexact", "-flags:a", "+bitexact", str(OUT / name)], check=True)
        rms = np.sqrt((x**2).mean())
        print(f"{name}: {len(x) / RATE:.1f} s, peak {np.abs(x).max():.2f}, rms {rms:.3f}")


def opening(road_at=10.6, title_at=20.8):
    m = Mix(27.0)
    m.pad(0.0, "Am9", 5.0, 0.020, 420)
    m.pad(5.0, "F", road_at - 5.0, 0.026, 650)
    for k in range(6):
        m.pluck(road_at - 3 * BEAT + (k - 3) * BEAT, TUNE[k], 0.05, 0.4)
    m.rise(road_at - 1.9, 1.9, 0.10)
    m.hit(road_at, 0.55)
    bar = 4 * BEAT
    for k in range(5):
        at = road_at + k * bar
        if at + bar > title_at + 0.2:
            break
        m.bar(at, ("Am", "F", "C", "G", "Am")[k])
    m.rise(title_at - 1.4, 1.4, 0.08)
    m.hit(title_at, 0.6)
    m.pad(title_at, "C", 4.6, 0.045, 1200)
    for k, n in enumerate((76, 79, 84)):
        m.pluck(title_at + k * BEAT, n, 0.12, 0.3)
    m.save("opening.ogg", 1.8)


def intro():
    m = Mix(13.0)
    m.hit(0.0, 0.45)
    bar = 4 * BEAT
    for k, c in enumerate(("Am", "F", "C", "G")):
        m.bar(k * bar, c, True)
    m.hit(4 * bar, 0.5)
    m.pad(4 * bar, "Am", 3.0, 0.045, 1100)
    m.pluck(4 * bar, 81, 0.12, 0.0)
    m.save("map_intro.ogg", 2.2)


if __name__ == "__main__":
    opening()
    intro()
