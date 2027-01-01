"""Writes the co-driver's voice (ADR-180) to godot/assets/audio/codriver/: one short file per phrase of CoDriver.

    python3 tools/audio/make_codriver_voice.py MODEL_DIR [PART PARTS]        needs numpy, sherpa-onnx, and ffmpeg with libvorbis

MODEL_DIR is the unpacked kokoro-int8-multi-lang-v1_0 (Kokoro-82M, Apache 2.0) from the tts-models release of k2-fsa/sherpa-onnx.
The voice is computer-made, not a recording of a person. The game only plays the files; the model is not part of it.
"""
import pathlib
import subprocess
import sys
import tempfile

import numpy as np

OUT = pathlib.Path(__file__).resolve().parents[2] / "godot/assets/audio/codriver"
VOICE = 26              # bm_george, British English
SPEED = 1.12
NUMBERS = {0: "", 1: "one", 2: "two", 3: "three", 4: "four", 5: "five", 6: "six"}
DISTANCES = {30: "thirty", 40: "forty", 50: "fifty", 60: "sixty", 80: "eighty", 100: "one hundred", 120: "one twenty", 150: "one fifty",
             200: "two hundred", 250: "two fifty", 300: "three hundred", 400: "four hundred", 500: "five hundred"}
WORDS = "tightens t ˈ I t ə n z\nopens ˈ Q p ə n z\nhairpin h ˈ ɛ ː p ˌ ɪ n\n"      # said like this; not in the model's own word list
LOUD = 0.17             # rms of the spoken part


def phrases():
    out = {}
    for side in ("left", "right"):
        for g, word in NUMBERS.items():
            name = f"hairpin {side}" if g == 0 else f"{side} {word}"
            for shape in ("", "long", "tightens", "opens"):
                out["_".join(x for x in (side, str(g), shape) if x)] = f"{name}, {shape}." if shape else f"{name}."
    out.update({f"d_{m}": f"{w}." for m, w in DISTANCES.items()})
    out.update({"into": "into.", "over_crest": "over crest.", "finish": "finish.",
                "back_1": "Okay, keep going.", "back_2": "Right, let's get going again.",
                "done_1": "And that is the stage. Nice work.", "done_2": "Stage done. Good driving.", "done_cut": "Finished, but we cut a corner."})
    return out


def trim(x, rate):
    """Without the silence at both ends, so that phrases follow each other closely."""
    w = rate // 100
    e = np.sqrt(np.convolve(x * x, np.ones(w) / w, "same"))
    on = np.nonzero(e > 0.02 * e.max())[0]
    x = x[max(on[0] - w, 0) : on[-1] + 4 * w].copy()
    n = w // 2
    x[:n] *= np.linspace(0, 1, n)
    x[-2 * n :] *= np.linspace(1, 0, 2 * n)
    return x


def intercom(x, rate):
    """The narrow sound of a helmet intercom, which also carries over the engine; then an even loudness."""
    f = np.fft.rfftfreq(len(x), 1 / rate)
    band = 1 / (1 + (220 / np.maximum(f, 1)) ** 4) / (1 + (f / 5200) ** 6) * (1 + 0.7 * np.exp(-(((f - 2400) / 1200) ** 2)))
    x = np.fft.irfft(np.fft.rfft(x) * band, len(x))
    x /= np.sqrt(np.mean(x[np.abs(x) > 0.05 * np.abs(x).max()] ** 2))
    return np.tanh(x * 0.7) / 0.7 * LOUD


def main(model, part=0, parts=1):
    """part, parts: makes only every parts-th phrase, so that several copies can share the work."""
    import sherpa_onnx as so

    m = pathlib.Path(model)
    words = pathlib.Path(tempfile.mkdtemp()) / "words.txt"
    words.write_text(WORDS)
    tts = so.OfflineTts(so.OfflineTtsConfig(model=so.OfflineTtsModelConfig(num_threads=2, kokoro=so.OfflineTtsKokoroModelConfig(
        model=str(m / "model.int8.onnx"), voices=str(m / "voices.bin"), tokens=str(m / "tokens.txt"), data_dir=str(m / "espeak-ng-data"),
        dict_dir=str(m / "dict"), lexicon=f"{words},{m / 'lexicon-gb-en.txt'}"))))
    OUT.mkdir(parents=True, exist_ok=True)
    for key, text in list(phrases().items())[part::parts]:
        a = tts.generate(text, sid=VOICE, speed=SPEED)
        rate = a.sample_rate
        x = intercom(trim(np.array(a.samples), rate), rate)
        subprocess.run(["ffmpeg", "-loglevel", "error", "-y", "-f", "f32le", "-ar", str(rate), "-ac", "1", "-i", "-", "-c:a", "libvorbis", "-q:a", "3",
                        "-fflags", "+bitexact", "-flags:a", "+bitexact", str(OUT / f"{key}.ogg")], input=x.astype("<f4").tobytes(), check=True)
        print(f"{key:20} {len(x) / rate:5.2f} s  peak {np.abs(x).max():.2f}")


if __name__ == "__main__":
    main(sys.argv[1], *map(int, sys.argv[2:4]))
