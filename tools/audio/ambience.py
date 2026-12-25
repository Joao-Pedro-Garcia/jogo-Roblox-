"""Ambiências (estéreo), loops de cenário (mono) e músicas. Tudo circular nos loops."""
from __future__ import annotations

import numpy as np

from dsp import (SR, band, breathe, burst, curve, decay, drift, fade, fft_filter, freq_phase, high, lfo, loop_hz,
                 low, modal, normalize, place, resonate, reverb, samples, saturate, scrape, shaped_noise,
                 squeak, sweep_filter, thump, times, tone, voice, white, widen, zeros)
from creatures import LULLABY, crt, furniture_drag, hum_melody, midi_hz, sub, typekey
from foley import click, keys, paper, phone_bell


def stereo(seconds):
    return np.zeros((samples(seconds), 2))


def bed(rng, seconds, lo, hi, tilt, level, motion=0.25, cycles=3):
    """Cama de ruído com os dois canais independentes, respirando devagar."""
    n = samples(seconds)
    return np.stack([shaped_noise(rng, n, lo, hi, tilt) * (1 - motion + motion * lfo(rng, n, cycles)) for _ in range(2)], axis=1) * level


def hum(seconds, hz, harmonics, level):
    """Zumbido de rede: no Brasil são 60 Hz, então os harmônicos caem em 120, 180..."""
    n = samples(seconds)
    x = tone(loop_hz(hz, n), n, harmonics) * level
    return np.stack([x, x], axis=1)


def scatter(rng, buf, make, count, gain=(0.2, 0.6), width=0.8):
    """Eventos espalhados pelo loop, um por fatia de tempo para não se amontoarem."""
    seconds = len(buf) / SR
    for i in range(count):
        at = (i + rng.uniform(0.1, 0.9)) * seconds / count
        place(buf, make(), at, rng.uniform(*gain), wrap=True, pan=rng.uniform(-width, width))


def drip(rng, hz=None):
    n = samples(0.14)
    f = (hz or rng.uniform(900, 2000)) * np.linspace(1, 1.9, n) ** 1.5
    return np.sin(freq_phase(f)) * decay(n, 0.09, 0.003)


def creak(rng, hz, seconds=0.9):
    return low(squeak(rng, seconds, hz, 0.25, 0.9), 2500)


def air(rng, buf, t60=2.0, wet=0.3, bright=3000):
    return reverb(rng, buf, t60, wet, bright, wrap=True)


def room(rng, seconds, level=0.1):
    return bed(rng, seconds, 30, 500, 0.7, level)


def amb_corridor(rng):
    s = 15.0
    buf = room(rng, s, 0.09) + hum(s, 60, (0.2, 1.0, 0.25, 0.15), 0.008)
    events = stereo(s)
    scatter(rng, events, lambda: drip(rng), 4, (0.05, 0.14))
    scatter(rng, events, lambda: creak(rng, rng.uniform(90, 160)), 2, (0.06, 0.12))
    scatter(rng, events, lambda: low(thump(rng, 70, 0.4, 0.2), 500), 2, (0.08, 0.18))
    return buf + air(rng, events, 2.6, 0.55, 2500)


def amb_lab(rng):
    s = 14.0
    buf = room(rng, s, 0.06) + hum(s, 60, (0.1, 0.7, 0.1, 0.35, 0.05, 0.12), 0.022)
    buf += bed(rng, s, 3000, 9000, 0, 0.006)
    events = stereo(s)
    scatter(rng, events, lambda: modal(rng, rng.uniform(1700, 3200), 0.6, "glass", 0.5, 0.35), 5, (0.02, 0.07))
    for i in range(46):
        n = samples(0.05)
        bubble = np.sin(freq_phase(rng.uniform(250, 600) * np.linspace(1, 1.8, n))) * decay(n, 0.04, 0.004)
        place(events, bubble, 4.0 + rng.uniform(0, 3.5), rng.uniform(0.02, 0.08), wrap=True, pan=-0.6)
    return buf + air(rng, events, 1.4, 0.35, 5000)


def amb_infirmary(rng):
    s = 16.0
    buf = room(rng, s, 0.075) + bed(rng, s, 700, 3500, 0.5, 0.012, 0.6, 2)
    events = stereo(s)
    scatter(rng, events, lambda: creak(rng, rng.uniform(300, 520), 0.6), 3, (0.04, 0.09))
    scatter(rng, events, lambda: modal(rng, rng.uniform(380, 700), 0.9, "metal", 0.6, 0.25), 2, (0.03, 0.07))
    scatter(rng, events, lambda: breathe(rng, 2.0, False, 500), 2, (0.03, 0.05))
    scatter(rng, events, lambda: drip(rng, 1300), 3, (0.03, 0.07))
    return buf + air(rng, events, 1.9, 0.45)


def amb_observation(rng):
    s = 13.0
    n = samples(s)
    buf = room(rng, s, 0.05) + widen(rng, crt(n, rng), 0.7) * 0.014 + bed(rng, s, 4000, 12000, 0, 0.006)
    events = stereo(s)
    scatter(rng, events, lambda: modal(rng, rng.uniform(2200, 3400), 0.06, "plastic", 0.3, 0.9), 6, (0.05, 0.12))
    return buf + air(rng, events, 1.1, 0.3, 4000)


def amb_containment(rng):
    s = 18.0
    n = samples(s)
    buf = bed(rng, s, 22, 180, 0.8, 0.16, 0.45, 2)
    for hz, cyc in ((43.0, 1), (64.5, 2), (97.0, 3)):
        partial_tone = tone(loop_hz(hz, n), n) * (0.55 + 0.45 * lfo(rng, n, cyc)) * 0.028
        buf += widen(rng, partial_tone, 0.6)
    events = stereo(s)
    scatter(rng, events, lambda: modal(rng, rng.uniform(70, 150), 3.0, "bell", 2.4, 0.2), 3, (0.05, 0.12))
    scatter(rng, events, lambda: low(squeak(rng, 1.6, rng.uniform(55, 90), 0.2, 1.0), 900), 2, (0.08, 0.14))
    return buf + air(rng, events, 3.2, 0.6, 1800)


def amb_machines(rng):
    s = 12.0
    n = samples(s)
    buf = bed(rng, s, 40, 700, 0.6, 0.1, 0.15) + hum(s, 60, (0.6, 1.0, 0.3, 0.2), 0.018)
    events = stereo(s)
    for i in range(16):  # pistão: 80 golpes por minuto
        at = i * s / 16
        place(events, low(thump(rng, 58, 0.3, 0.14), 900), at, 0.3, wrap=True, pan=-0.3)
        place(events, scrape(rng, 0.2, 400, 1800, 60), at + 0.34, 0.035, wrap=True, pan=-0.3)
        place(events, modal(rng, 310, 0.3, "tin", 0.25, 0.3), at + 0.375, 0.07, wrap=True, pan=0.5)
    scatter(rng, events, lambda: high(burst(rng, 1.2, 1500, 8000, 0.7, 0.05), 1500), 2, (0.05, 0.09))
    return buf + air(rng, events, 1.6, 0.35)


def amb_underground(rng):
    s = 18.0
    n = samples(s)
    wind = np.stack([sweep_filter(np.tile(white(rng, n), 2), np.tile(380 + 190 * lfo(rng, n, 2), 2), 3.0, "band")[n:]
                     for _ in range(2)], axis=1)
    buf = bed(rng, s, 20, 120, 0.8, 0.13, 0.4, 2) + normalize(wind) * 0.05
    events = stereo(s)
    scatter(rng, events, lambda: drip(rng), 9, (0.05, 0.18), 1.0)
    scatter(rng, events, lambda: modal(rng, rng.uniform(200, 600), 0.15, "wood", 0.6, 0.6), 4, (0.03, 0.08))
    return buf + air(rng, events, 3.0, 0.6, 2200)


def amb_archive(rng):
    s = 16.0
    buf = room(rng, s, 0.05)
    events = stereo(s)
    for i in range(16):
        place(events, modal(rng, 1500 if i % 2 else 1150, 0.06, "wood", 0.2, 0.7), i * 1.0 + 0.2, 0.025, wrap=True, pan=0.6)
    scatter(rng, events, lambda: paper(rng, 0.8, 45), 3, (0.08, 0.16))
    scatter(rng, events, lambda: creak(rng, rng.uniform(140, 220), 0.7), 3, (0.04, 0.09))
    return buf + air(rng, events, 1.0, 0.3, 3000)


def amb_office(rng):
    s = 14.0
    n = samples(s)
    buzz = fft_filter(np.tanh(4 * tone(loop_hz(120, n), n)), 100, 3500) * (0.9 + 0.1 * lfo(rng, n, 17))
    buf = room(rng, s, 0.055) + widen(rng, buzz, 0.3) * 0.014
    events = stereo(s)
    scatter(rng, events, lambda: creak(rng, rng.uniform(420, 640), 0.35), 3, (0.04, 0.08))
    scatter(rng, events, lambda: modal(rng, rng.uniform(800, 1200), 0.15, "wood", 0.3, 0.5), 3, (0.02, 0.06))
    scatter(rng, events, lambda: paper(rng, 0.5, 40), 2, (0.05, 0.1))
    return buf + air(rng, events, 0.8, 0.25)


def amb_admin(rng):
    s = 16.0
    buf = room(rng, s, 0.06) + bed(rng, s, 200, 1400, 0.6, 0.016, 0.2)
    events = stereo(s)
    for i in range(16):
        place(events, modal(rng, 1900 if i % 2 else 1450, 0.09, "wood", 0.35, 0.8), i * 1.0 + 0.5, 0.06, wrap=True, pan=-0.4)
    scatter(rng, events, lambda: low(thump(rng, 75, 0.5, 0.2), 450), 2, (0.1, 0.18))
    distant = stereo(s)
    for k in range(26):
        place(distant, modal(rng, 1340 if k % 2 else 1685, 0.4, "bell", 0.3, 0.3, 0.002), 9.0 + k / 22, 0.02, wrap=True, pan=0.7)
    return buf + air(rng, events, 1.5, 0.3) + air(rng, fft_filter2(distant, 300, 2200), 2.5, 0.8, 2000)


def fft_filter2(buf, lo, hi):
    return np.stack([fft_filter(buf[:, c], lo, hi) for c in range(2)], axis=1)


def amb_maintenance(rng):
    s = 15.0
    buf = room(rng, s, 0.08) + bed(rng, s, 2500, 7000, 0, 0.008, 0.7, 2)
    events = stereo(s)
    for start, hits in ((1.5, 3), (7.8, 2), (11.6, 4)):
        for k in range(hits):
            place(events, modal(rng, rng.uniform(230, 260), 0.8, "metal", 0.7, 0.5), start + k * 0.31, 0.11 - 0.015 * k, wrap=True, pan=0.5)
    scatter(rng, events, lambda: drip(rng, 800), 5, (0.04, 0.1))
    scatter(rng, events, lambda: low(squeak(rng, 1.0, rng.uniform(110, 170), 0.15, 0.8), 1500), 2, (0.05, 0.09))
    return buf + air(rng, events, 2.2, 0.45)


def cricket(rng, hz):
    buf = zeros(0.5)
    for k in range(int(rng.integers(3, 7))):
        n = samples(0.022)
        place(buf, np.sin(2 * np.pi * hz * times(n)) * np.sin(np.linspace(0, np.pi, n)), k * 0.04, 1.0)
    return buf


def night(rng, seconds, level):
    """Noite do interior: grilos em vozes separadas, cada um no seu ritmo."""
    buf = stereo(seconds)
    for hz, rate, pan in ((4300, 1.3, -0.8), (4750, 0.9, 0.55), (3900, 0.55, 0.85), (5100, 0.7, -0.25)):
        count = int(seconds * rate)
        for i in range(count):
            place(buf, cricket(rng, hz), (i + rng.uniform(0, 0.35)) * seconds / count, level * rng.uniform(0.5, 1.0), wrap=True, pan=pan)
    return buf


def amb_exit(rng):
    s = 16.0
    buf = bed(rng, s, 120, 1100, 0.5, 0.075, 0.55, 2) + bed(rng, s, 25, 140, 0.8, 0.07, 0.3) + night(rng, s, 0.02)
    events = stereo(s)
    scatter(rng, events, lambda: creak(rng, rng.uniform(200, 320), 1.2), 2, (0.04, 0.08))
    return buf + air(rng, events, 1.4, 0.3)


def amb_secret(rng):
    s = 20.0
    n = samples(s)
    buf = bed(rng, s, 30, 250, 0.8, 0.07, 0.3, 2)
    for hz, cyc in ((220.0, 2), (277.3, 3), (415.6, 1)):
        buf += widen(rng, tone(loop_hz(hz, n), n) * np.clip(lfo(rng, n, cyc), 0, 1) ** 2, 0.8) * 0.014
    box = stereo(s)
    at = 3.0
    for note, dur in LULLABY[:5]:
        place(box, modal(rng, midi_hz(note + 12), 2.0, "bell", 1.3, 0.1, 0.001), at, 0.05, wrap=True, pan=0.5)
        at += dur * 1.15
    return buf + air(rng, fft_filter2(box, 300, 3000), 3.5, 0.75, 2500)


def amb_depot(rng):
    """Depósito 9: galpão de zinco no meio da noite, com um trem muito longe."""
    s = 20.0
    n = samples(s)
    buf = room(rng, s, 0.05) + night(rng, s, 0.014)
    events = stereo(s)
    scatter(rng, events, lambda: modal(rng, rng.uniform(600, 1400), 0.2, "tin", 0.15, 0.5), 6, (0.02, 0.06), 1.0)
    scatter(rng, events, lambda: creak(rng, rng.uniform(100, 150), 1.1), 2, (0.05, 0.09))
    buf += air(rng, events, 2.0, 0.4)
    horn = zeros(s)
    for hz in (311.1, 370.0):
        m = samples(2.8)
        place(horn, tone(hz, m, (1.0, 0.5, 0.25)) * curve(m, [(0, 0), (0.2, 1), (0.8, 0.8), (1, 0)]), 11.0, 0.5, wrap=True)
    return buf + widen(rng, reverb(rng, fft_filter(horn, 150, 900), 3.0, 0.8, 900, wrap=True), 0.6) * 0.03


def amb_void(rng):
    """O Vão: quase nada. Um sub que mal se sente e o tom do próprio ouvido."""
    s = 20.0
    n = samples(s)
    low_tone = tone(loop_hz(31, n), n) * (0.6 + 0.4 * lfo(rng, n, 1)) + 0.6 * tone(loop_hz(31.35, n), n)
    ear = tone(loop_hz(5200, n), n) * np.clip(lfo(rng, n, 2), 0, 1)
    return widen(rng, low_tone * 0.1 + ear * 0.0025, 0.5) + bed(rng, s, 40, 160, 0.8, 0.008, 0.5, 1)


def amb_dining(rng):
    """A Sala de Jantar: TV com conversa sem palavras, talheres e relógio de cozinha."""
    s = 18.0
    n = samples(s)
    talk = zeros(s)
    at = 0.2
    while at < 17.0:
        phrase = int(rng.integers(3, 9))
        base = rng.choice([118.0, 205.0, 160.0])
        for _ in range(phrase):
            m = samples(rng.uniform(0.1, 0.24))
            f = base * np.linspace(rng.uniform(0.9, 1.15), rng.uniform(0.85, 1.1), m)
            vowels = "".join(rng.choice(list("aeiouma"), 2))
            place(talk, voice(rng, f, vowels, 0.1, 0.004) * np.sin(np.linspace(0, np.pi, m)) ** 0.6, at, rng.uniform(0.4, 1.0), wrap=True)
            at += m / SR * rng.uniform(0.8, 1.15)
        at += rng.uniform(0.25, 1.1)
    tv = saturate(fft_filter(talk, 350, 3000), 2.5)
    buf = room(rng, s, 0.045)
    events = stereo(s)
    place(events, reverb(rng, tv, 0.6, 0.25, wrap=True), 0.0, 0.085, wrap=True, pan=0.6)
    scatter(rng, events, lambda: modal(rng, rng.uniform(2600, 4200), 0.3, "porcelain", 0.3, 0.6), 7, (0.02, 0.07))
    for i in range(18):
        place(events, modal(rng, 1750 if i % 2 else 1350, 0.07, "wood", 0.25, 0.8), i * 1.0 + 0.4, 0.045, wrap=True, pan=-0.7)
    return buf + air(rng, events, 0.7, 0.2) + widen(rng, crt(n, rng), 0.3) * 0.004


# ---------------------------------------------------------------- loops de cenário (mono, posicionais)
def lamp(rng):
    n = samples(8.0)
    buzz = np.tanh(5 * tone(loop_hz(120, n), n))
    x = fft_filter(buzz, 100, 6000) * 0.4 + tone(loop_hz(120, n), n, (1, 0.5, 0.3, 0.2)) * 0.4
    x += shaped_noise(rng, n, 3000, 9000) * 0.05 * np.abs(lfo(rng, n, 23))
    for _ in range(9):
        place(x, burst(rng, 0.012, 1500, 8000, 0.008), rng.uniform(0, 8), rng.uniform(0.2, 0.5), wrap=True)
    return x * (0.88 + 0.12 * lfo(rng, n, 5))


def generator(rng):
    s = 10.0
    n = samples(s)
    buf = shaped_noise(rng, n, 80, 1800, 0.5) * 0.12
    for i in range(int(s * 24)):  # motor a explosão: 24 tempos por segundo, um deles falha mais forte
        at = i / 24
        place(buf, low(thump(rng, 72 if i % 4 else 58, 0.09, 0.045), 1200), at + rng.uniform(-0.002, 0.002), 0.5 if i % 4 else 0.8, wrap=True)
        place(buf, modal(rng, 520, 0.05, "tin", 0.04, 0.5), at + 0.02, 0.07, wrap=True)
    buf += tone(loop_hz(120, n), n, (1, 0.4, 0.2)) * 0.07
    return saturate(reverb(rng, buf, 0.8, 0.15, wrap=True), 1.6)


def ventilation(rng):
    n = samples(10.0)
    blade = 1 + 0.16 * np.sin(2 * np.pi * loop_hz(11.3, n) * times(n))
    x = shaped_noise(rng, n, 60, 1500, 0.55) * blade * (0.9 + 0.1 * lfo(rng, n, 3))
    x += resonate(np.tile(x, 2), 214, 9)[n:] * 0.6 + tone(loop_hz(92, n), n) * 0.06
    return x


def radio_static(rng):
    n = samples(10.0)
    x = shaped_noise(rng, n, 500, 5000, 0.2) * (0.7 + 0.3 * lfo(rng, n, 13)) * 0.35
    f = 1350 + 500 * lfo(rng, n, 2)
    f *= loop_hz(float(np.mean(f)), n) / np.mean(f)
    x += np.sin(freq_phase(f)) * np.clip(lfo(rng, n, 3), 0, 1) ** 2 * 0.07
    for _ in range(130):
        place(x, burst(rng, rng.uniform(0.002, 0.012), 800, 7000), rng.uniform(0, 10), rng.uniform(0.1, 0.9) ** 2, wrap=True)
    return saturate(x, 2.2)


def elevator(rng):
    s = 12.0
    n = samples(s)
    x = tone(loop_hz(74, n), n, (1, 0.6, 0.35, 0.2, 0.15)) * 0.2 + shaped_noise(rng, n, 30, 600, 0.6) * 0.25
    x *= 0.92 + 0.08 * lfo(rng, n, 7)
    for i in range(8):
        at = i * s / 8 + 0.3
        place(x, modal(rng, 160, 0.5, "tin", 0.3, 0.3), at, 0.22, wrap=True)
        place(x, thump(rng, 60, 0.2, 0.1), at, 0.25, wrap=True)
    place(x, low(squeak(rng, 1.4, 520, 0.06, 0.6), 3000), 4.2, 0.07, wrap=True)
    place(x, low(squeak(rng, 1.0, 470, -0.08, 0.6), 3000), 9.1, 0.06, wrap=True)
    return reverb(rng, x, 1.4, 0.2, wrap=True)


def mine_cart(rng):
    s = 9.6
    n = samples(s)
    x = shaped_noise(rng, n, 40, 500, 0.5) * 0.3 * (0.8 + 0.2 * lfo(rng, n, 8))
    for i in range(12):  # duas juntas de trilho por eixo
        at = i * 0.8
        for off, g in ((0.0, 0.8), (0.11, 0.6), (0.42, 0.5), (0.53, 0.4)):
            place(x, modal(rng, rng.uniform(340, 380), 0.3, "metal", 0.2, 0.6), at + off, g * 0.35, wrap=True)
            place(x, thump(rng, 85, 0.12, 0.06), at + off, g * 0.4, wrap=True)
    place(x, squeak(rng, 0.9, 1400, 0.1, 0.5), 3.3, 0.07, wrap=True)
    place(x, squeak(rng, 0.6, 1750, -0.1, 0.5), 7.4, 0.05, wrap=True)
    return reverb(rng, x, 1.6, 0.22, wrap=True)


def ambulance(rng):
    """Ambulância antiga parada com o motor ligado e a sirene de duas notas, baixa."""
    s = 12.0
    n = samples(s)
    x = shaped_noise(rng, n, 50, 900, 0.5) * 0.15
    for i in range(int(s * 18)):
        place(x, low(thump(rng, 64, 0.1, 0.05), 700), i / 18, 0.35 + 0.08 * (i % 3 == 0), wrap=True)
    t = times(n)
    which = (np.floor(t / 0.75) % 2 == 0).astype(float)
    which = fft_filter(which, 0, 14)
    f = loop_hz(466, n) + which * (loop_hz(622, n) - loop_hz(466, n))
    f *= np.round(np.sum(f) / SR) * SR / np.sum(f)
    ph = freq_phase(f)
    x += fft_filter(np.tanh(2 * np.sin(ph)), 200, 2500) * 0.16
    return reverb(rng, x, 1.2, 0.18, wrap=True)


def alarm(rng):
    s = 8.0
    buf = zeros(s)
    for burst_start in range(8):
        for k in range(15):  # campainha de fábrica: meio segundo tocando, meio calada
            place(buf, modal(rng, 870 if k % 2 else 905, 0.45, "bell", 0.35, 0.8, 0.002), burst_start + k / 26, 0.4, wrap=True)
    return saturate(reverb(rng, buf, 1.3, 0.2, wrap=True), 1.8)


def dripping(rng):
    s = 11.0
    buf = zeros(s)
    for at, hz, g in ((0.3, 1100, 0.9), (1.9, 1450, 0.5), (2.2, 1250, 0.3), (4.1, 980, 1.0), (5.6, 1700, 0.4),
                      (6.9, 1100, 0.8), (8.4, 1500, 0.45), (9.7, 1020, 0.7)):
        place(buf, drip(rng, hz), at, g, wrap=True)
    return reverb(rng, buf, 1.8, 0.35, wrap=True)


def clock_loop(rng):
    buf = zeros(10.0)
    for i in range(10):
        place(buf, modal(rng, 1900 if i % 2 == 0 else 1420, 0.12, "wood", 0.45, 0.85, 0.001), i + 0.02, 1.0, wrap=True)
        place(buf, modal(rng, 4200, 0.04, "metal", 0.03, 0.7, 0.001), i + 0.025, 0.2, wrap=True)
    return reverb(rng, buf, 0.6, 0.18, wrap=True)


def tv_hum(rng):
    n = samples(9.0)
    x = crt(n, rng) * 0.35 + shaped_noise(rng, n, 1000, 9000, 0.1) * 0.22 * (0.7 + 0.3 * lfo(rng, n, 19))
    x += tone(loop_hz(60, n), n, (0.3, 1.0, 0.2, 0.3)) * 0.12
    return x


def projector(rng):
    s = 10.0
    n = samples(s)
    buf = shaped_noise(rng, n, 200, 3000, 0.4) * 0.1 + tone(loop_hz(48, n), n, (0.6, 1, 0.4)) * 0.08
    for i in range(int(s * 24)):  # obturador a 24 quadros por segundo
        place(buf, modal(rng, 2100 if i % 2 else 1600, 0.03, "plastic", 0.3, 0.8), i / 24, 0.28 if i % 24 else 0.42, wrap=True)
    return reverb(rng, buf * (0.92 + 0.08 * lfo(rng, n, 9)), 0.5, 0.12, wrap=True)


def roof_rain(rng):
    s = 12.0
    n = samples(s)
    buf = shaped_noise(rng, n, 500, 8000, 0.45) * 0.14 * (0.85 + 0.15 * lfo(rng, n, 2))
    kernels = [modal(rng, rng.uniform(900, 3600), 0.06, "tin", 0.05, 0.6) for _ in range(12)]
    for _ in range(1500):
        place(buf, kernels[rng.integers(12)], rng.uniform(0, s), rng.uniform(0.02, 0.4) ** 1.6, wrap=True)
    return reverb(rng, buf, 1.4, 0.2, wrap=True)


# ---------------------------------------------------------------- música
def pad(rng, n, note, detune=0.004, bright=1400):
    """Três osciladores levemente desafinados: cordas cansadas de fita."""
    t = times(n)
    x = np.zeros(n)
    for d in (-detune, 0.0, detune * 1.3):
        f = loop_hz(midi_hz(note) * (1 + d), n)
        x += sum(np.sin(2 * np.pi * f * k * t + rng.uniform(0, 6.28)) / k**1.7 for k in range(1, 9))
    return fft_filter(x / 3, 0, bright)


def keytone(rng, note, seconds=3.0):
    """Piano de repartição: cordas com leve inarmonicidade e martelo."""
    n = samples(seconds)
    t = times(n)
    f = midi_hz(note)
    x = sum(np.sin(2 * np.pi * f * k * np.sqrt(1 + 0.0004 * k * k) * t) / k**1.5 * np.exp(-t * (1.2 + 0.7 * k))
            for k in range(1, 9) if f * k < 9000)
    k = min(n, samples(0.015))
    x[:k] += burst(rng, 0.015, 300, 3000)[:k] * 0.15
    return normalize(fade(x, 0.004, 0.05))


def music_box(rng, note):
    return modal(rng, midi_hz(note), 2.4, "bell", 1.5, 0.12, 0.0015)


def chords(rng, buf, progression, span, level, bright=1400):
    """Acordes com fade cruzado circular: o último encadeia no primeiro."""
    for i, notes in enumerate(progression):
        m = samples(span * 1.5)
        env = curve(m, [(0, 0), (0.33, 1), (0.67, 1), (1, 0)])
        for j, note in enumerate(notes):
            voice_x = pad(rng, m, note, 0.004, bright) * env
            place(buf, voice_x, i * span - span * 0.25, level, wrap=True, pan=(j / max(len(notes) - 1, 1) - 0.5) * 1.2)


def mus_menu(rng):
    s = 32.0
    buf = stereo(s)
    chords(rng, buf, [(45, 57, 60, 64), (41, 53, 57, 64), (38, 50, 57, 62), (40, 52, 56, 62)], 8.0, 0.06)
    melody = stereo(s)
    at = 1.0
    for note, dur in LULLABY:
        if note:
            place(melody, music_box(rng, note + 12), at, 0.11, wrap=True, pan=0.25)
        at += dur * 1.45
    buf += air(rng, melody, 3.0, 0.5, 3500)
    buf += bed(rng, s, 2000, 8000, 0.3, 0.004)
    return np.stack([drift(np.random.default_rng(7), buf[:, c], 0.0025, 5) for c in range(2)], axis=1)


def mus_descent(rng):
    s = 24.0
    buf = stereo(s)
    n = samples(s)
    for note, g, pan in ((45, 0.1, -0.4), (52, 0.07, 0.4), (57, 0.05, 0.0)):
        ph = freq_phase(midi_hz(note) * 2 ** (-curve(n, [(0, 0), (1, 7)]) / 12))
        x = sum(np.sin(ph * k) / k**1.6 for k in range(1, 8)) * curve(n, [(0, 0), (0.2, 1), (0.82, 0.9), (1, 0)])
        place(buf, x, 0.0, g, pan=pan)
    for i in range(20):
        at = 1.0 + i * (1.0 + i * 0.012)
        if at < 22:
            place(buf, low(thump(rng, 52, 0.5, 0.25), 300), at, 0.12 + 0.004 * i)
    place(buf, keytone(rng, 76, 4.0), 5.0, 0.07, pan=-0.3)
    place(buf, keytone(rng, 71, 4.0), 12.0, 0.06, pan=0.3)
    place(buf, keytone(rng, 65, 4.0), 18.5, 0.06)
    return reverb(rng, buf, 2.8, 0.35, tail=False)


def mus_tension(rng):
    s = 24.0
    n = samples(s)
    buf = stereo(s)
    chords(rng, buf, [(33, 45, 46), (33, 45, 51), (32, 44, 50)], 8.0, 0.075, 900)
    for i in range(24):  # pulso a 60 bpm
        place(buf, low(thump(rng, 48, 0.45, 0.22), 250), i * 1.0, 0.2, wrap=True)
        place(buf, low(thump(rng, 48, 0.35, 0.15), 250), i * 1.0 + 0.3, 0.09, wrap=True)
    high_cluster = sum(tone(loop_hz(midi_hz(x), n), n, (1, 0.3)) for x in (88, 89)) * np.clip(lfo(rng, n, 3), 0, 1) ** 2
    buf += widen(rng, high_cluster, 0.9) * 0.008
    scratch = stereo(s)
    scatter(rng, scratch, lambda: modal(rng, rng.uniform(180, 420), 2.5, "bell", 2.0, 0.2, 0.02), 5, (0.04, 0.08))
    return buf + air(rng, scratch, 3.0, 0.6, 2000)


def mus_extraction(rng):
    s = 20.0
    buf = stereo(s)
    chords(rng, buf, [(45, 52, 57), (41, 48, 57), (43, 50, 59), (40, 47, 56)], 5.0, 0.055, 1800)
    pattern = [57, 64, 60, 64, 57, 65, 60, 65]
    for i in range(80):  # ostinato de 240 notas por minuto, como um relógio correndo
        place(buf, keytone(rng, pattern[i % 8] - (2 if 40 <= i % 80 < 60 else 0), 0.7), i * 0.25,
              0.075 if i % 4 == 0 else 0.045, wrap=True, pan=0.5 if i % 2 else -0.5)
    for i in range(40):
        place(buf, low(thump(rng, 55, 0.3, 0.14), 400), i * 0.5, 0.2 if i % 4 == 0 else 0.11, wrap=True)
        place(buf, burst(rng, 0.03, 4000, 11000, 0.02), i * 0.5 + 0.25, 0.018, wrap=True, pan=0.3)
    return air(rng, buf, 1.4, 0.2, 4000)


def mus_result(rng):
    s = 24.0
    buf = stereo(s)
    for at, notes in ((0.5, (45, 57, 60, 64)), (4.5, (41, 57, 60, 65)), (8.5, (38, 57, 62, 65)),
                      (12.5, (40, 56, 59, 64)), (16.5, (45, 57, 60, 64))):
        for j, note in enumerate(notes):
            place(buf, keytone(rng, note, 4.5), at + j * 0.09, 0.11, pan=(j - 1.5) * 0.25)
        place(buf, keytone(rng, notes[-1] + 12, 3.0), at + 2.1, 0.07, pan=0.35)
    for at in (3.2, 3.38, 3.52, 11.1, 11.3, 19.4):
        k = zeros(0.2)
        typekey(rng, k, 0.0)
        place(buf, k, at, 0.035, pan=-0.6)
    place(buf, modal(rng, 2093, 1.8, "bell", 1.2, 0.4, 0.0015), 20.2, 0.05, pan=-0.6)
    return reverb(rng, fade(buf, 0.01, 1.5), 2.0, 0.28, tail=False)


def mus_finale(rng):
    """A cantiga inteira, finalmente reconhecível, e a resolução em lá maior."""
    s = 36.0
    buf = stereo(s)
    beat = 1.15
    place(buf, hum_melody(rng, LULLABY, beat, 0), 3.0, 0.16, pan=0.1)
    at = 3.0
    for note, dur in LULLABY:
        if note:
            place(buf, music_box(rng, note + 12), at, 0.07, pan=-0.35)
        at += dur * beat
    for start, length, notes in ((0.0, 9.0, (45, 52, 60)), (8.0, 9.0, (41, 53, 57)), (16.0, 9.0, (38, 50, 57)),
                                 (23.5, 12.5, (45, 52, 61, 64))):
        m = samples(length)
        for j, note in enumerate(notes):
            place(buf, pad(rng, m, note) * curve(m, [(0, 0), (0.25, 1), (0.7, 0.9), (1, 0)]), start, 0.05,
                  pan=(j / (len(notes) - 1) - 0.5) * 1.2)
    for i, note in enumerate((69, 73, 76, 81)):
        place(buf, music_box(rng, note), 27.0 + i * 0.9, 0.09, pan=(i - 1.5) * 0.3)
    return reverb(rng, fade(buf, 0.05, 2.5), 3.2, 0.34, 3500, tail=False)


SOUNDS = {
    "amb_corredor": amb_corridor, "amb_laboratorio": amb_lab, "amb_enfermaria": amb_infirmary,
    "amb_observacao": amb_observation, "amb_contencao": amb_containment, "amb_maquinas": amb_machines,
    "amb_subsolo": amb_underground, "amb_arquivo": amb_archive, "amb_escritorio": amb_office,
    "amb_administracao": amb_admin, "amb_manutencao": amb_maintenance, "amb_saida": amb_exit,
    "amb_secreta": amb_secret, "amb_base": amb_depot, "amb_vao": amb_void, "amb_jantar": amb_dining,
    "lampada_zumbido": lamp, "gerador_loop": generator, "ventilacao_loop": ventilation, "radio_chiado": radio_static,
    "elevador_loop": elevator, "vagonete_loop": mine_cart, "ambulancia_loop": ambulance, "alarme_loop": alarm,
    "gotejo_loop": dripping, "relogio_tique_loop": clock_loop, "tv_zumbido_loop": tv_hum,
    "projetor_loop": projector, "chuva_telhado_loop": roof_rain,
    "mus_menu_loop": mus_menu, "mus_descida": mus_descent, "mus_tensao_loop": mus_tension,
    "mus_extracao_loop": mus_extraction, "mus_resultado": mus_result, "mus_final": mus_finale,
}
