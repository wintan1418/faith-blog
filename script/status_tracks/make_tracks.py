"""Brethreign status soundtracks: original instrumental loops, synthesised here.

Every sound is generated from maths (oscillators, envelopes, noise), so there
is no third-party audio and no licence to track: Brethreign owns them.
Each track is a seamless 36-40s loop (the tail of the reverb wraps around to
the start), written as 16-bit stereo WAV at 44.1kHz, then encoded by ffmpeg.
"""
import json
import sys
import wave
from pathlib import Path

import numpy as np

SR = 44100
rng = np.random.default_rng(7)


def midi(n):
    return 440.0 * 2 ** ((n - 69) / 12)


NOTE = {n: i for i, n in enumerate(["C", "C#", "D", "D#", "E", "F", "F#", "G", "G#", "A", "A#", "B"])}


def m(name):  # "C4" -> midi number
    pitch, octave = name[:-1], int(name[-1])
    return 12 * (octave + 1) + NOTE[pitch]


def chord(root, kind="maj", octave=3):
    base = m(f"{root}{octave}")
    shape = {"maj": [0, 4, 7, 11], "min": [0, 3, 7, 10], "sus": [0, 5, 7, 14], "add9": [0, 4, 7, 14], "min9": [0, 3, 7, 14]}[kind]
    return [base + s for s in shape]


def adsr(n, a, d, s, r):
    env = np.ones(n) * s
    a_n, d_n, r_n = int(a * SR), int(d * SR), int(r * SR)
    a_n = min(a_n, n)
    env[:a_n] = np.linspace(0, 1, a_n, endpoint=False)
    d_end = min(a_n + d_n, n)
    env[a_n:d_end] = np.linspace(1, s, d_end - a_n, endpoint=False)
    if r_n and r_n < n:
        env[-r_n:] *= np.linspace(1, 0, r_n)
    return env


def pad(freqs, dur, bright=0.35, detune=0.004):
    n = int(dur * SR)
    t = np.arange(n) / SR
    out = np.zeros(n)
    for f in freqs:
        for d in (-detune, 0, detune):
            ff = f * (1 + d)
            phase = rng.uniform(0, 2 * np.pi)
            w = np.sin(2 * np.pi * ff * t + phase)
            w += bright * 0.5 * np.sin(4 * np.pi * ff * t + phase)
            w += bright * 0.25 * np.sin(6 * np.pi * ff * t + phase)
            out += w
    out *= adsr(n, min(1.6, dur / 3), 0.5, 0.85, min(1.8, dur / 3))
    out = soft_start(out, 20)
    lfo = 0.85 + 0.15 * np.sin(2 * np.pi * 0.18 * t)
    return out * lfo / (len(freqs) * 3)


def soft_start(sig, ms=6):
    n = min(len(sig), int(ms / 1000 * SR))
    sig[:n] *= np.linspace(0, 1, n) ** 2
    tail = min(len(sig), int(0.03 * SR))
    sig[-tail:] *= np.linspace(1, 0, tail)
    return sig


def piano(f, dur, vel=0.8):
    n = int(dur * SR)
    t = np.arange(n) / SR
    tone = np.zeros(n)
    for k, amp in enumerate([1.0, 0.45, 0.22, 0.12, 0.06], start=1):
        tone += amp * np.sin(2 * np.pi * f * k * t * (1 + 0.0004 * k * k)) * np.exp(-t * (1.6 + 0.9 * k))
    return soft_start(tone * vel * 0.35, 8)


def pluck(f, dur, vel=0.7):  # soft marimba / kalimba
    n = int(dur * SR)
    t = np.arange(n) / SR
    tone = np.sin(2 * np.pi * f * t) + 0.25 * np.sin(2 * np.pi * f * 4.0 * t) * np.exp(-t * 18)
    return soft_start(tone * np.exp(-t * 4.5) * vel * 0.3, 5)


def bell(f, dur, vel=0.6):
    n = int(dur * SR)
    t = np.arange(n) / SR
    mod = np.sin(2 * np.pi * f * 3.5 * t) * 2.0 * np.exp(-t * 2.5)
    return soft_start(np.sin(2 * np.pi * f * t + mod) * np.exp(-t * 1.8) * vel * 0.22, 6)


def kick(vel=0.9):
    n = int(0.35 * SR)
    t = np.arange(n) / SR
    f = 110 * np.exp(-t * 18) + 45
    return soft_start(np.sin(2 * np.pi * np.cumsum(f) / SR) * np.exp(-t * 9) * vel * 0.55, 2)


def snare(vel=0.5, soft=True):
    n = int(0.22 * SR)
    t = np.arange(n) / SR
    noise = rng.normal(0, 1, n)
    if soft:  # lo-fi brush: filtered
        noise = np.convolve(noise, np.ones(6) / 6, mode="same")
    noise = np.convolve(noise, np.ones(4) / 4, mode="same")
    return soft_start((noise * np.exp(-t * 22) * 0.4 + np.sin(2 * np.pi * 190 * t) * np.exp(-t * 30) * 0.3) * vel * 0.3, 2)


def hat(vel=0.25):
    n = int(0.06 * SR)
    t = np.arange(n) / SR
    noise = rng.normal(0, 1, n)
    noise = noise - np.convolve(noise, np.ones(3) / 3, mode="same")
    return soft_start(noise * np.exp(-t * 70) * vel * 0.18, 1)


def add(buf, sig, at, pan=0.0):
    i = int(at * SR) % len(buf)
    sig = np.asarray(sig)
    l, r = np.cos((pan + 1) * np.pi / 4), np.sin((pan + 1) * np.pi / 4)
    end = i + len(sig)
    if end <= len(buf):
        buf[i:end, 0] += sig * l
        buf[i:end, 1] += sig * r
    else:  # wrap around: seamless loop
        k = len(buf) - i
        buf[i:, 0] += sig[:k] * l
        buf[i:, 1] += sig[:k] * r
        buf[: end - len(buf), 0] += sig[k:] * l
        buf[: end - len(buf), 1] += sig[k:] * r


def reverb(buf, mix=0.3, room=1.0):
    out = buf.copy()
    for delay, gain in [(0.029, 0.5), (0.047, 0.42), (0.071, 0.36), (0.113, 0.3), (0.173, 0.24), (0.241, 0.18), (0.337, 0.12)]:
        d = int(delay * room * SR)
        rolled = np.roll(buf, d, axis=0)  # circular: the tail wraps to the start
        rolled[:, [0, 1]] = rolled[:, [1, 0]] if d % 2 else rolled[:, [0, 1]]
        out += rolled * gain * mix
    return out


def lowpass(buf, k=5):
    kern = np.ones(k) / k
    return np.stack([np.convolve(buf[:, c], kern, mode="same") for c in range(2)], axis=1)


def vinyl(buf, amount=0.0012):
    noise = rng.normal(0, amount, buf.shape)
    crackle = (rng.random(buf.shape[0]) > 0.99985) * rng.normal(0, 0.03, buf.shape[0])
    noise[:, 0] += crackle
    noise[:, 1] += crackle
    return buf + noise


def finish(buf, peak=0.86):
    buf = np.tanh(buf * 1.1)  # gentle soft clip / glue
    buf = buf / (np.max(np.abs(buf)) + 1e-9) * peak
    fade = int(0.01 * SR)  # the loop seam has no click
    return buf


def song(bpm, bars, prog, voices, beat=None, lofi=False, room=1.0, mix=0.32, pad_oct=3, pad_bright=0.3):
    spb = 60 / bpm
    bar = spb * 4
    total = bars * bar
    buf = np.zeros((int(total * SR), 2))
    for i in range(bars):
        root, kind = prog[i % len(prog)]
        add(buf, pad([midi(n) for n in chord(root, kind, pad_oct)], bar * 1.08, bright=pad_bright) * 0.9, i * bar)
        add(buf, pad([midi(chord(root, kind, pad_oct - 1)[0])], bar, bright=0.1) * 0.55, i * bar)  # soft bass
        for v in voices:
            v(buf, i, bar, spb, root, kind)
        if beat:
            beat(buf, i, bar, spb)
    buf = reverb(buf, mix=mix, room=room)
    if lofi:
        buf = vinyl(lowpass(buf, 7))
    return finish(buf), total


def arp(instrument, pattern, octave=4, vel=0.7, swing=0.0, every=0.5):
    def run(buf, i, bar, spb, root, kind):
        notes = chord(root, kind, octave)
        steps = int(4 / every)
        for s in range(steps):
            idx = pattern[s % len(pattern)]
            if idx is None:
                continue
            at = i * bar + s * spb * every + (swing * spb * every if s % 2 else 0)
            f = midi(notes[idx % len(notes)] + 12 * (idx // len(notes)))
            add(buf, instrument(f, spb * every * 3, vel * (0.85 + 0.15 * rng.random())), at, pan=rng.uniform(-0.4, 0.4))
    return run


def melody(instrument, phrase, vel=0.8):
    # phrase: list of (beat_offset_in_song, note_name, length_beats)
    done = set()

    def run(buf, i, bar, spb, root, kind):
        if "once" in done:
            return
        done.add("once")
        for at, name, length in phrase:
            add(buf, instrument(midi(m(name)), spb * length * 2.2, vel), at * spb, pan=0.1)
    return run


def drums(pattern):
    def run(buf, i, bar, spb):
        for s, hit in enumerate(pattern):
            at = i * bar + s * spb / 2
            if "k" in hit:
                add(buf, kick(), at)
            if "s" in hit:
                add(buf, snare(), at, pan=0.05)
            if "h" in hit:
                add(buf, hat(), at + (0.04 * spb if s % 2 else 0), pan=0.3)
    return run


TRACKS = [
    # key, title, mood, recipe
    ("calm-morning", "Morning Stillness", "Calm",
     lambda: song(64, 10, [("D", "add9"), ("A", "sus"), ("B", "min9"), ("G", "maj")], [arp(piano, [0, 2, 1, 3], 4, 0.55, every=1.0)])),
    ("calm-still-waters", "Still Waters", "Calm",
     lambda: song(60, 9, [("F", "maj"), ("C", "add9"), ("D", "min9"), ("A#", "maj")], [arp(bell, [2, None, 0, None, 3, None, 1, None], 5, 0.4, every=0.5)], room=1.4, mix=0.4)),
    ("calm-evening", "Evening Light", "Calm",
     lambda: song(58, 9, [("E", "min9"), ("C", "maj"), ("G", "add9"), ("D", "sus")], [], room=1.6, mix=0.45, pad_bright=0.45)),
    ("worship-holy-ground", "Holy Ground", "Worship",
     lambda: song(68, 11, [("C", "add9"), ("G", "sus"), ("A", "min9"), ("F", "maj")], [arp(piano, [0, None, 2, None, 3, None, 1, None], 4, 0.6)], room=1.5, mix=0.42)),
    ("worship-grace", "Grace Like Rain", "Worship",
     lambda: song(72, 12, [("G", "maj"), ("D", "add9"), ("E", "min9"), ("C", "add9")], [arp(piano, [0, 1, 2, 3, 2, 1], 4, 0.5, every=0.66)], room=1.3)),
    ("worship-sanctuary", "Sanctuary", "Worship",
     lambda: song(62, 10, [("A", "sus"), ("A", "maj"), ("F#", "min9"), ("D", "add9")], [arp(bell, [0, None, None, 2, None, None, 3, None], 5, 0.35)], room=1.7, mix=0.5)),
    ("joy-sunrise", "Sunrise Dance", "Joy",
     lambda: song(112, 18, [("C", "maj"), ("A", "min"), ("F", "maj"), ("G", "maj")], [arp(pluck, [0, 1, 2, 1, 3, 2, 1, 2], 4, 0.7)], beat=drums(["kh", "h", "sh", "h", "kh", "kh", "sh", "h"]), mix=0.22)),
    ("joy-celebrate", "Celebrate", "Joy",
     lambda: song(120, 20, [("D", "maj"), ("G", "maj"), ("B", "min"), ("A", "maj")], [arp(pluck, [0, 2, 1, 3, 0, 2, 3, 1], 5, 0.65)], beat=drums(["k", "h", "sh", "h", "k", "kh", "sh", "hh"]), mix=0.2)),
    ("joy-good-news", "Good News", "Joy",
     lambda: song(104, 16, [("F", "maj"), ("C", "maj"), ("D", "min"), ("A#", "maj")], [arp(bell, [0, 1, 2, 3], 5, 0.45, every=1.0), arp(pluck, [0, None, 2, None, 1, None, 3, 2], 4, 0.55)], beat=drums(["kh", "h", "sh", "h", "kh", "h", "sh", "kh"]), mix=0.24)),
    ("focus-deep-work", "Deep Work", "Focus",
     lambda: song(80, 12, [("A", "min9"), ("F", "maj"), ("C", "add9"), ("G", "sus")], [arp(pluck, [0, 2, 1, 3, 0, 2, 1, 3], 4, 0.45)], room=0.9, mix=0.25)),
    ("focus-steady", "Steady Mind", "Focus",
     lambda: song(76, 11, [("E", "min9"), ("E", "min9"), ("C", "maj"), ("D", "sus")], [arp(piano, [0, 2, 3, 2], 4, 0.4, every=1.0)], room=1.1)),
    ("hope-new-mercies", "New Mercies", "Hope",
     lambda: song(70, 11, [("D", "maj"), ("B", "min9"), ("G", "add9"), ("A", "sus")], [arp(piano, [0, 1, 2, 3, 3, 2, 1, 0], 4, 0.5)], room=1.3, mix=0.35)),
    ("hope-rising", "Rising", "Hope",
     lambda: song(84, 13, [("C", "add9"), ("E", "min9"), ("F", "maj"), ("G", "sus")], [arp(bell, [0, 2, 3, 2], 5, 0.4, every=1.0), arp(pluck, [0, None, 1, 2, None, 3, None, 1], 4, 0.45)], room=1.2, mix=0.32)),
    ("hope-open-door", "Open Door", "Hope",
     lambda: song(66, 10, [("F", "add9"), ("A", "min9"), ("A#", "maj"), ("C", "sus")], [arp(piano, [3, 2, 1, 0], 4, 0.45, every=1.0)], room=1.4, mix=0.4)),
    ("lofi-study-hall", "Study Hall", "Lo-fi",
     lambda: song(82, 12, [("D", "min9"), ("G", "min9"), ("C", "maj"), ("F", "maj")], [arp(piano, [0, None, 2, 3, None, 1, None, None], 4, 0.5, swing=0.2)], beat=drums(["k", "h", "s", "h", "k", "kh", "s", "h"]), lofi=True, mix=0.2)),
    ("lofi-rainy-sunday", "Rainy Sunday", "Lo-fi",
     lambda: song(76, 11, [("A", "min9"), ("D", "min9"), ("G", "maj"), ("C", "add9")], [arp(piano, [0, 2, None, 1, 3, None, 2, None], 4, 0.45, swing=0.25)], beat=drums(["k", "h", "s", "h", "", "kh", "s", "h"]), lofi=True, mix=0.22)),
    ("lofi-late-night", "Late Night Notes", "Lo-fi",
     lambda: song(72, 10, [("E", "min9"), ("C", "add9"), ("A", "min9"), ("B", "min")], [arp(bell, [0, None, None, 2, None, 3, None, None], 5, 0.35, swing=0.2)], beat=drums(["k", "h", "s", "h", "k", "h", "s", "kh"]), lofi=True, mix=0.25)),
]


def write_wav(path, buf):
    data = (np.clip(buf, -1, 1) * 32767).astype("<i2")
    with wave.open(str(path), "wb") as w:
        w.setnchannels(2)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(data.tobytes())


if __name__ == "__main__":
    out = Path(sys.argv[1])
    out.mkdir(parents=True, exist_ok=True)
    meta = []
    for key, title, mood, recipe in TRACKS:
        buf, seconds = recipe()
        write_wav(out / f"{key}.wav", buf)
        meta.append({"key": key, "title": title, "mood": mood, "seconds": round(seconds, 1)})
        print(key, round(seconds, 1), flush=True)
    (out / "tracks.json").write_text(json.dumps(meta, indent=2))
