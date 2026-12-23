#!/usr/bin/env python3
"""Render the three original crash cues. No samples, plug-ins or game tools needed.

    uv run --python 3.11 --with numpy==1.26.4 scripts/after-the-bell/impacts.py

The first strike triggers the shot. The floor impact lands 650 ms later in
real time to match the slowed animation. Each uses one MathAudio voice.
"""

from pathlib import Path
import wave

import numpy as np


AUDIO = Path(__file__).resolve().parents[2] / "ios/Tuttles/Shared/Math/MathAssets/audio"
RATE = 44100
LENGTH = 1.42


class Strike:
    def __init__(self, seed):
        self.sound = np.zeros(round(LENGTH * RATE))
        self.rng = np.random.default_rng(seed)

    def add(self, when, wavelet):
        start = round(when * RATE)
        dst = self.sound[start:start + len(wavelet)]
        dst += wavelet[:len(dst)]

    def noise(self, when, gain, low, high, decay, attack=0.0004):
        """A short pressure wave in the given frequency band."""
        n = 1 << int(np.ceil(np.log2(6 * decay * RATE)))
        t = np.arange(n) / RATE
        f = np.fft.rfftfreq(n, 1 / RATE)
        band = (1 - np.exp(-(f / low) ** 4)) / (1 + (f / high) ** 4)
        x = np.fft.irfft(np.fft.rfft(self.rng.normal(size=n)) * band)
        envelope = -np.expm1(-t / attack) * np.exp(-t / decay)
        self.add(when, gain * envelope * x / x.std())

    def ring(self, when, gain, frequency, decay, ratios):
        """Damped bending modes of a single shard, plank or metal panel."""
        for ratio in ratios:
            hz = frequency * ratio
            if hz > 15000:
                continue
            tau = decay / ratio ** 0.45
            t = np.arange(round(tau * 6 * RATE)) / RATE
            phase = 2 * np.pi * hz * t + self.rng.uniform(-1, 1)
            self.add(when, gain / np.sqrt(ratio) * np.sin(phase) * np.exp(-t / tau))

    def hit(self, when, gain):
        # Low mass impulse, floor resonances and the close, dry slap that
        # carries the same beat on small speakers with little response at 60 Hz.
        t = np.arange(round(RATE * 0.65)) / RATE
        phase = 2 * np.pi * (51 * t - 1.94 * np.expm1(-t / 0.017))
        pulse = np.sin(phase) + 0.34 * np.sin(phase * 2.04) + 0.18 * np.sin(phase * 3.08)
        self.add(when, gain * pulse * -np.expm1(-t / 0.002) * np.exp(-t / 0.102))
        self.noise(when, 0.41 * gain, 110, 390, 0.049)
        self.noise(when, 0.53 * gain, 450, 2100, 0.010)
        self.noise(when + 0.018, 0.20 * gain, 45, 160, 0.128, 0.01)
        self.ring(when + 0.008, 0.25 * gain, 153, 0.054, [1, 1.38, 2.22, 4.96])

    def crack(self, material):
        r = self.rng.uniform
        # The frame splinters in staggered groups under the main impact.
        for when, gain in [(0, 1), (0.031, 0.63), (0.076, 0.55), (0.149, 0.34)]:
            self.noise(when, 0.48 * gain, 760, 7600, 0.007)
            self.noise(when + 0.003, 0.25 * gain, 240, 920, 0.031)
            for _ in range(9):
                self.noise(when + r(0, 0.044), gain * r(0.08, 0.21), 900, 6200, r(0.001, 0.005))
        if material == 'wood':
            for when in (0.004, 0.033, 0.11, 0.201):
                self.ring(when, 0.27, r(173, 301), 0.020, [1, 2.75, 5.4, 8.93])
        else:
            # The broad panel flexes first, then smaller fittings pop off.
            for when, hz in [(0.002, 184), (0.034, 301), (0.080, 227), (0.172, 465)]:
                self.ring(when, 0.145, hz, 0.087, [1, 1.06, 1.61, 2.29, 2.73, 3.90, 5.79, 8.5])
                self.noise(when, 0.10, 430, 2800, 0.041)
        if material == 'glass':
            # Shatter front followed by individual fragments ringing out.
            self.noise(0.017, 0.18, 2600, 10700, 0.078)
            for _ in range(105):
                when = 0.016 + r(0, 1) ** 2 * 0.37
                self.ring(when, r(0.016, 0.065), r(1700, 8300), r(0.009, 0.057), [1, 2.33, 3.86])

    def scatter(self, material):
        r = self.rng.uniform
        # Slow rush through the shot and the short scrape after landing.
        self.noise(0.110, 0.16, 85, 425, 0.205, 0.103)
        self.noise(0.238, 0.113, 385, 2400, 0.149, 0.109)
        self.noise(0.690, 0.13, 300, 1270, 0.125, 0.026)
        for _ in range(89):
            self.noise(r(0.65, 0.96), r(0.012, 0.035), 800, 4500, 0.005)
        # Fragments keep their individual pitches across successive bounces.
        count, base, tau = {'wood': (20, 375, .009), 'metal': (21, 525, .027),
                            'glass': (47, 1850, .022)}[material]
        for _ in range(count):
            hz = base * r(0.65, 4)
            when, flight = r(0.301, 1.007), r(0.052, 0.192)
            gain = r(0.11, 0.25) * np.sqrt(365 / hz)
            for _ in range(3):
                self.ring(when, gain * 0.54, hz, tau * r(.55, 1.1), [1, 1.73, 3.18])
                self.noise(when, gain, hz * 0.7, hz * 3, 0.004)
                self.noise(when, gain * 0.34, 170, 730, 0.012)
                when += flight
                flight *= 0.49
                gain *= 0.52

    def finish(self, material):
        # Early wall reflections followed by a short, diffuse corridor tail.
        t = np.arange(round(0.62 * RATE)) / RATE
        diffuse = self.rng.normal(size=len(t)) * np.exp(-t / .091) * (1 - np.exp(-t / .015))
        impulse = np.convolve(diffuse, np.hanning(11), 'same')
        impulse *= 0.30 / np.linalg.norm(impulse)
        for delay, amplitude in [(0.009, .24), (0.017, -.18), (0.032, .14), (0.051, -.10)]:
            impulse[round(delay * RATE)] += amplitude
        n = 1 << int(np.ceil(np.log2(len(self.sound) + len(t))))
        wet = np.fft.irfft(np.fft.rfft(self.sound, n) * np.fft.rfft(impulse, n))
        x = np.tanh((self.sound + wet[:len(self.sound)]) * 0.64)
        x[:24] *= np.linspace(0, 1, 24)
        x[-5000:] *= np.linspace(1, 0, 5000) ** 2
        x *= 10 ** (-3 / 20) / np.max(np.abs(x))
        with wave.open(str(AUDIO / f"break-{material}.wav"), 'wb') as out:
            out.setparams((1, 2, RATE, 0, 'NONE', ''))
            out.writeframes(np.round(x * 32767).astype('<i2').tobytes())


if __name__ == "__main__":
    for i, name in enumerate(('wood', 'metal', 'glass')):
        cue = Strike(101 + i)
        cue.hit(0, 1)
        cue.crack(name)
        cue.hit(0.65, 0.71)
        cue.scatter(name)
        cue.finish(name)
