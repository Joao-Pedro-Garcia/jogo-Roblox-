"""Passos, portas, equipamento, objetos de cenário e interface."""
from __future__ import annotations

from functools import partial

import numpy as np

from dsp import (band, breathe, burst, curve, decay, fade, fft_filter, freq_phase, high, lfo, low, modal,
                 place, resonate, reverb, samples, saturate, scrape, shaped_noise, squeak, sweep_filter,
                 thump, times, white, zeros)


# ---------------------------------------------------------------- passos
def step(surface: str, variant: int, rng):
    """Calcanhar e, ~80 ms depois, a sola. Cada superfície tem corpo e textura próprios."""
    buf = zeros(0.55 if surface != "agua" else 0.8)
    toe = rng.uniform(0.065, 0.095)
    for at, gain in ((0.0, 1.0), (toe, rng.uniform(0.45, 0.65))):
        if surface == "granilite":
            place(buf, thump(rng, rng.uniform(85, 105), 0.1, 0.05), at, gain * 0.45)
            place(buf, burst(rng, 0.05, 900, 6500, 0.028), at, gain * 0.55)
            place(buf, modal(rng, rng.uniform(1500, 1900), 0.08, "plastic", 0.5, 0.6), at, gain * 0.2)
        elif surface == "ladrilho":
            place(buf, modal(rng, rng.uniform(900, 1100), 0.18, "porcelain", 0.12, 0.85), at, gain * 0.55)
            place(buf, burst(rng, 0.04, 2000, 9000, 0.02), at, gain * 0.5)
            place(buf, thump(rng, 110, 0.08, 0.04), at, gain * 0.45)
        elif surface == "madeira":
            place(buf, modal(rng, rng.uniform(130, 170), 0.3, "wood", 1.4, 0.45), at, gain * 0.9)
            place(buf, burst(rng, 0.05, 300, 2500, 0.03), at, gain * 0.3)
        elif surface == "metal":
            place(buf, modal(rng, rng.uniform(190, 250), 0.5, "tin", 1.1, 0.7, 0.03), at, gain * 0.75)
            place(buf, thump(rng, 95, 0.1, 0.06), at, gain * 0.5)
        elif surface == "terra":
            place(buf, thump(rng, rng.uniform(65, 85), 0.12, 0.06), at, gain * 0.8)
            for _ in range(38):
                place(buf, burst(rng, 0.008, 700, 5000, 0.005), at + rng.exponential(0.03), gain * rng.uniform(0.05, 0.28))
        elif surface == "carpete":
            place(buf, thump(rng, rng.uniform(70, 90), 0.14, 0.07), at, gain * 0.8)
            place(buf, burst(rng, 0.12, 250, 1800, 0.07, 0.015), at, gain * 0.3)
        elif surface == "agua":
            place(buf, burst(rng, 0.22, 500, 6000, 0.14, 0.012), at, gain * 0.55)
            place(buf, thump(rng, 120, 0.12, 0.07), at, gain * 0.35)
            for _ in range(14):
                n = samples(rng.uniform(0.012, 0.035))
                f = rng.uniform(500, 1800) * np.linspace(1, rng.uniform(1.4, 2.2), n)
                place(buf, np.sin(freq_phase(f)) * decay(n, 0.02, 0.003), at + rng.uniform(0.02, 0.3), gain * rng.uniform(0.05, 0.2))
    if surface == "madeira" and variant % 2 == 0:
        place(buf, squeak(rng, 0.16, rng.uniform(380, 520), 0.2, 0.6), 0.05, 0.08)
    room = {"metal": (0.6, 0.14), "ladrilho": (0.7, 0.16), "granilite": (0.6, 0.13)}.get(surface, (0.35, 0.07))
    return reverb(rng, buf, room[0], room[1], tail=False)


# ---------------------------------------------------------------- portas
def latch(rng, buf, at, gain=1.0, hz=1900):
    place(buf, modal(rng, hz, 0.12, "metal", 0.08, 0.9), at, gain * 0.5)
    place(buf, modal(rng, hz * 0.72, 0.12, "metal", 0.07, 0.8), at + 0.045, gain * 0.35)


def door_open(rng):
    buf = zeros(1.5)
    latch(rng, buf, 0.02)
    place(buf, squeak(rng, 0.85, 260, 0.35, 0.8), 0.16, 0.32)
    place(buf, scrape(rng, 0.7, 120, 1200, 30), 0.2, 0.18)
    place(buf, thump(rng, 80, 0.25, 0.12), 0.1, 0.3)
    return reverb(rng, buf, 0.9, 0.2)


def door_close(rng):
    buf = zeros(1.1)
    place(buf, squeak(rng, 0.35, 330, 0.2, 0.6), 0.0, 0.15)
    place(buf, thump(rng, 90, 0.4, 0.18), 0.36, 0.8)
    place(buf, modal(rng, 140, 0.4, "wood", 1.6, 0.6), 0.36, 0.6)
    latch(rng, buf, 0.39, 0.8)
    return reverb(rng, buf, 0.9, 0.2)


def door_slam(rng):
    buf = zeros(1.6)
    place(buf, thump(rng, 70, 0.8, 0.4), 0.02, 1.0)
    place(buf, modal(rng, 105, 0.9, "wood", 2.6, 0.9), 0.02, 0.9)
    place(buf, burst(rng, 0.15, 200, 7000, 0.08), 0.02, 0.6)
    latch(rng, buf, 0.05, 0.9)
    place(buf, scrape(rng, 0.25, 800, 5000, 70), 0.1, 0.1)
    return saturate(reverb(rng, buf, 1.8, 0.32), 2.0)


def door_locked(rng):
    buf = zeros(0.9)
    for i, at in enumerate((0.02, 0.2, 0.36, 0.56)):
        latch(rng, buf, at, 0.9 - 0.12 * i, 1500)
        place(buf, modal(rng, 150, 0.2, "wood", 0.8, 0.5), at + 0.01, 0.45)
    return reverb(rng, buf, 0.7, 0.15)


def door_force(rng):
    buf = zeros(2.4)
    for at, g in ((0.05, 0.6), (0.55, 0.8), (1.15, 1.0)):
        place(buf, thump(rng, 75, 0.45, 0.22), at, g)
        place(buf, modal(rng, 120, 0.4, "wood", 1.8, 0.7), at, g * 0.7)
        place(buf, squeak(rng, 0.25, 240, 0.4, 1.0), at + 0.05, 0.18 * g)
    for _ in range(45):
        place(buf, modal(rng, rng.uniform(500, 2400), 0.06, "wood", 0.5, 0.9), 1.17 + rng.exponential(0.12), rng.uniform(0.08, 0.35))
    return saturate(reverb(rng, buf, 1.3, 0.25), 1.8)


def door_unlock(rng):
    buf = zeros(0.9)
    for i in range(5):
        place(buf, modal(rng, 3200 + 150 * i, 0.05, "metal", 0.04, 0.8), 0.03 + 0.055 * i, 0.18)
    place(buf, scrape(rng, 0.14, 1500, 6000, 90), 0.34, 0.25)
    latch(rng, buf, 0.5, 1.2, 1250)
    place(buf, thump(rng, 130, 0.15, 0.08), 0.5, 0.5)
    return reverb(rng, buf, 0.6, 0.13)


def door_slide(rng):
    buf = zeros(1.6)
    n = samples(1.25)
    roll = band(white(rng, n), 90, 900) * (1 + 0.5 * np.sin(2 * np.pi * 13 * times(n))) * curve(n, [(0, 0), (0.2, 1), (0.85, 0.7), (1, 0)])
    place(buf, fade(roll * 0.25, 0.02, 0.05), 0.05)
    place(buf, squeak(rng, 0.5, 720, 0.1, 0.5), 0.4, 0.07)
    place(buf, thump(rng, 100, 0.25, 0.12), 1.28, 0.8)
    place(buf, modal(rng, 420, 0.3, "tin", 0.5, 0.7), 1.28, 0.35)
    return reverb(rng, buf, 0.8, 0.18)


def iron_gate(rng):
    buf = zeros(2.8)
    latch(rng, buf, 0.03, 1.2, 900)
    place(buf, squeak(rng, 1.5, 310, 0.3, 0.9), 0.25, 0.4)
    place(buf, squeak(rng, 0.9, 470, -0.2, 0.7), 0.9, 0.2)
    place(buf, modal(rng, 92, 1.6, "bell", 1.2, 0.8, 0.03), 1.85, 0.8)
    place(buf, thump(rng, 60, 0.5, 0.3), 1.85, 0.7)
    return saturate(reverb(rng, buf, 1.8, 0.3), 1.5)


def secret_passage(rng):
    buf = zeros(3.2)
    latch(rng, buf, 0.05, 0.8, 700)
    n = samples(2.4)
    grind = scrape(rng, 2.4, 60, 1400, 22) * curve(n, [(0, 0), (0.15, 1), (0.85, 0.8), (1, 0)])
    place(buf, grind, 0.3, 0.55)
    place(buf, shaped_noise(rng, n, 25, 110) * curve(n, [(0, 0), (0.3, 1), (1, 0)]), 0.3, 0.4)
    place(buf, thump(rng, 55, 0.45, 0.25), 2.7, 0.8)
    for _ in range(30):
        place(buf, burst(rng, 0.01, 2000, 8000, 0.006), rng.uniform(0.5, 2.9), rng.uniform(0.02, 0.1))
    return reverb(rng, buf, 1.6, 0.3)


# ---------------------------------------------------------------- equipamento
def click(rng, buf, at, hz=2600, gain=1.0, material="plastic"):
    place(buf, modal(rng, hz, 0.05, material, 0.4, 0.95), at, gain)


def flashlight_click(rng):
    buf = zeros(0.18)
    click(rng, buf, 0.004, 2900)
    click(rng, buf, 0.052, 2300, 0.6)
    return buf


def radio_ptt(rng):
    buf = zeros(0.4)
    click(rng, buf, 0.0, 1800)
    place(buf, fade(burst(rng, 0.22, 700, 3400, 0.5), 0.003, 0.08), 0.04, 0.35)
    place(buf, np.sin(2 * np.pi * 1180 * times(samples(0.07))) * decay(samples(0.07), 0.1), 0.05, 0.3)
    return saturate(buf, 2.5)


def radio_end(rng):
    buf = zeros(0.45)
    place(buf, fade(burst(rng, 0.2, 500, 3600, 0.35), 0.002, 0.05), 0.0, 0.55)
    click(rng, buf, 0.23, 1500, 0.8)
    return saturate(buf, 2.5)


def flare(rng):
    buf = zeros(1.8)
    place(buf, scrape(rng, 0.12, 2500, 9000, 120), 0.0, 0.6)
    n = samples(1.65)
    hiss = band(white(rng, n), 900, 9000) * curve(n, [(0, 0), (0.06, 1), (0.3, 0.6), (1, 0.25)])
    place(buf, fade(hiss, 0.01, 0.4), 0.11, 0.35)
    place(buf, thump(rng, 140, 0.3, 0.2), 0.11, 0.6)
    for _ in range(60):
        place(buf, burst(rng, 0.006, 1500, 9000, 0.004), 0.12 + rng.uniform(0, 1.3), rng.uniform(0.05, 0.4))
    return buf


def flare_loop(rng):
    n = samples(9.0)
    buf = shaped_noise(rng, n, 1200, 10000) * (0.7 + 0.3 * lfo(rng, n, 7)) * 0.3
    buf += shaped_noise(rng, n, 90, 500, 0.3) * (0.6 + 0.4 * lfo(rng, n, 29)) * 0.12
    for _ in range(420):
        place(buf, burst(rng, 0.007, 1000, 9000, 0.004), rng.uniform(0, 9), rng.uniform(0.03, 0.45) ** 1.5, wrap=True)
    return saturate(buf, 1.4)


def vacuum_tick(rng):
    buf = zeros(0.14)
    place(buf, modal(rng, 1350, 0.09, "wood", 0.3, 0.95), 0.0, 0.9)
    place(buf, modal(rng, 3800, 0.03, "metal", 0.02, 0.9), 0.001, 0.3)
    return buf


def beep(hz, seconds, wobble=0.0):
    t = times(samples(seconds))
    x = np.sin(2 * np.pi * hz * t + wobble * np.sin(2 * np.pi * 31 * t))
    return fade(np.tanh(2.2 * x), 0.004, 0.015)


def sensor_beep(rng):
    buf = zeros(0.2)
    place(buf, beep(2250, 0.09), 0.01)
    return low(buf, 6000)


def sensor_alert(rng):
    buf = zeros(0.75)
    for i in range(4):
        place(buf, beep(2250 if i % 2 == 0 else 1680, 0.11, 0.8), 0.01 + i * 0.17)
    return low(buf, 6000)


def crowbar(rng):
    buf = zeros(1.6)
    place(buf, modal(rng, 610, 0.5, "metal", 0.45, 0.8), 0.02, 0.5)
    place(buf, squeak(rng, 0.65, 190, 0.6, 1.0), 0.25, 0.5)
    for _ in range(30):
        place(buf, modal(rng, rng.uniform(400, 1700), 0.07, "wood", 0.6, 0.9), 0.82 + rng.exponential(0.07), rng.uniform(0.1, 0.5))
    place(buf, thump(rng, 90, 0.3, 0.15), 0.82, 0.7)
    place(buf, modal(rng, 570, 0.6, "metal", 0.5, 0.6), 1.02, 0.25)
    return reverb(rng, buf, 0.9, 0.18)


def lockpick(rng):
    buf = zeros(1.4)
    at = 0.03
    while at < 1.05:
        click(rng, buf, at, rng.uniform(2800, 5200), rng.uniform(0.12, 0.45), "metal")
        place(buf, scrape(rng, 0.05, 3000, 8000, 150), at + 0.02, rng.uniform(0.04, 0.12))
        at += rng.uniform(0.07, 0.17)
    latch(rng, buf, 1.15, 0.9, 1700)
    return reverb(rng, buf, 0.4, 0.08)


def repair(rng):
    buf = zeros(2.2)
    for i in range(3):
        for k in range(8):
            click(rng, buf, 0.05 + i * 0.6 + k * 0.035, 2100 + 60 * k, 0.3, "metal")
        place(buf, squeak(rng, 0.2, 520, 0.25, 0.5), 0.36 + i * 0.6, 0.16)
    place(buf, modal(rng, 760, 0.35, "metal", 0.25, 0.7), 1.9, 0.45)
    return reverb(rng, buf, 0.6, 0.12)


def cut(rng):
    buf = zeros(0.9)
    place(buf, squeak(rng, 0.3, 900, 0.15, 0.4), 0.0, 0.1)
    place(buf, scrape(rng, 0.28, 1500, 7000, 110), 0.02, 0.3)
    place(buf, modal(rng, 1900, 0.4, "metal", 0.25, 1.0), 0.32, 0.8)
    place(buf, burst(rng, 0.04, 2000, 11000, 0.02), 0.32, 0.9)
    place(buf, modal(rng, 340, 0.3, "tin", 0.4, 0.6), 0.45, 0.3)
    return reverb(rng, buf, 0.6, 0.14)


def wedge(rng):
    buf = zeros(0.85)
    place(buf, scrape(rng, 0.22, 200, 1800, 40), 0.0, 0.35)
    for at, g in ((0.26, 0.8), (0.5, 1.0)):
        place(buf, modal(rng, 210, 0.25, "wood", 1.1, 0.7), at, g)
        place(buf, thump(rng, 95, 0.15, 0.08), at, g * 0.5)
    return reverb(rng, buf, 0.5, 0.12)


def metronome_tick(rng):
    buf = zeros(0.3)
    place(buf, modal(rng, 920, 0.2, "wood", 0.9, 0.95), 0.0, 1.0)
    place(buf, modal(rng, 2600, 0.04, "metal", 0.03, 0.8), 0.002, 0.25)
    return reverb(rng, buf, 0.4, 0.14, tail=False)


def metronome_wind(rng):
    buf = zeros(1.9)
    at = 0.03
    for turn in range(3):
        for k in range(9 - turn):
            click(rng, buf, at, 2300 + 90 * k + 200 * turn, 0.5, "metal")
            at += 0.036 + 0.004 * turn
        at += 0.19
    return reverb(rng, buf, 0.35, 0.08)


def camera_flash(rng):
    buf = zeros(1.6)
    click(rng, buf, 0.01, 3400, 0.8, "metal")
    click(rng, buf, 0.05, 2500, 0.7, "metal")
    place(buf, burst(rng, 0.09, 400, 12000, 0.05), 0.055, 1.0)
    place(buf, thump(rng, 180, 0.15, 0.08), 0.055, 0.5)
    n = samples(1.35)
    f = 1400 + 5200 * (1 - np.exp(-times(n) * 2.2))
    place(buf, np.sin(freq_phase(f)) * curve(n, [(0, 0), (0.1, 1), (0.8, 0.5), (1, 0)]), 0.2, 0.09)
    return reverb(rng, buf, 0.5, 0.1)


def paper(rng, seconds=0.9, density=70):
    buf = zeros(seconds)
    for _ in range(int(density * seconds)):
        at = rng.beta(2, 2) * (seconds - 0.1)
        place(buf, burst(rng, rng.uniform(0.006, 0.05), rng.uniform(1200, 3500), rng.uniform(6000, 11000), None, 0.004), at, rng.uniform(0.05, 0.5) ** 1.3)
    place(buf, sweep_filter(white(rng, len(buf)), curve(len(buf), [(0, 1500), (0.5, 4500), (1, 2000)]), 1.2, "band")
          * curve(len(buf), [(0, 0), (0.4, 1), (1, 0)]), 0.0, 0.06)
    return buf


def stamp(rng):
    buf = zeros(0.7)
    place(buf, burst(rng, 0.09, 300, 2500, 0.05, 0.02), 0.0, 0.12)
    place(buf, thump(rng, 105, 0.3, 0.13), 0.12, 1.0)
    place(buf, modal(rng, 230, 0.25, "wood", 1.0, 0.7), 0.12, 0.65)
    place(buf, burst(rng, 0.05, 1200, 6000, 0.025), 0.12, 0.3)
    place(buf, burst(rng, 0.08, 900, 4000, 0.06, 0.02), 0.34, 0.08)
    return reverb(rng, buf, 0.5, 0.12)


def bandage(rng):
    buf = zeros(1.8)
    for i, at in enumerate((0.05, 0.6, 1.15)):
        n = samples(0.42)
        rip = scrape(rng, 0.42, 900 + 150 * i, 5200, 140) * np.sin(np.linspace(0, np.pi, n))
        place(buf, rip, at, 0.4)
        place(buf, paper(rng, 0.3, 40), at + 0.2, 0.25)
    return buf


def batteries(rng):
    buf = zeros(1.3)
    click(rng, buf, 0.03, 1700, 0.8)
    for at, hz in ((0.3, 1250), (0.55, 1380)):
        place(buf, scrape(rng, 0.12, 1200, 5000, 80), at, 0.15)
        place(buf, modal(rng, hz, 0.15, "tin", 0.18, 0.7), at + 0.12, 0.5)
    click(rng, buf, 0.95, 2100, 1.0)
    click(rng, buf, 1.04, 2700, 0.5)
    return buf


def porcelain(rng):
    buf = zeros(1.2)
    for at, g in ((0.01, 1.0), (0.13, 0.4), (0.21, 0.2)):
        place(buf, modal(rng, rng.uniform(1180, 1260), 0.8, "porcelain", 0.9, 0.75, 0.004), at, g)
    return reverb(rng, buf, 0.8, 0.14)


def keys(rng, seconds=1.0, hits=26):
    buf = zeros(seconds)
    bunch = [rng.uniform(2100, 6200) for _ in range(6)]
    for _ in range(hits):
        place(buf, modal(rng, bunch[rng.integers(6)] * rng.uniform(0.99, 1.01), 0.25, "metal", rng.uniform(0.08, 0.25), 0.8),
              rng.beta(1.6, 2.4) * (seconds - 0.28), rng.uniform(0.1, 0.6))
    return reverb(rng, buf, 0.5, 0.12, bright=8000, tail=False)


def item_pick(rng):
    buf = zeros(0.45)
    place(buf, burst(rng, 0.16, 500, 3500, 0.1, 0.03), 0.0, 0.3)
    click(rng, buf, 0.13, 900, 0.7, "wood")
    place(buf, modal(rng, 2400, 0.15, "tin", 0.12, 0.5), 0.15, 0.2)
    return buf


def item_drop(rng):
    buf = zeros(0.7)
    for at, g in ((0.01, 1.0), (0.17, 0.45), (0.27, 0.18)):
        place(buf, thump(rng, 120, 0.12, 0.06), at, g)
        place(buf, modal(rng, rng.uniform(380, 460), 0.2, "wood", 0.9, 0.7), at, g * 0.7)
    return reverb(rng, buf, 0.6, 0.15)


def item_swap(rng):
    buf = zeros(0.5)
    n = samples(0.28)
    place(buf, sweep_filter(white(rng, n), curve(n, [(0, 600), (0.6, 2600), (1, 900)]), 1.4, "band") * np.sin(np.linspace(0, np.pi, n)) ** 2, 0.0, 0.25)
    click(rng, buf, 0.27, 1500, 0.6)
    click(rng, buf, 0.34, 2200, 0.35)
    return buf


def vest(rng):
    buf = zeros(1.2)
    for at in (0.02, 0.4):
        n = samples(0.35)
        place(buf, sweep_filter(white(rng, n), curve(n, [(0, 400), (0.5, 1700), (1, 500)]), 1.0, "band") * np.sin(np.linspace(0, np.pi, n)), at, 0.22)
    place(buf, scrape(rng, 0.22, 1500, 6000, 160), 0.65, 0.3)
    click(rng, buf, 0.98, 1900, 0.9)
    return buf


# ---------------------------------------------------------------- objetos do cenário
def breaker(rng):
    buf = zeros(1.4)
    place(buf, scrape(rng, 0.14, 600, 3000, 60), 0.0, 0.2)
    place(buf, thump(rng, 85, 0.35, 0.18), 0.15, 0.9)
    place(buf, modal(rng, 340, 0.7, "tin", 0.8, 0.9), 0.15, 0.8)
    place(buf, burst(rng, 0.05, 2000, 10000, 0.03), 0.17, 0.4)
    n = samples(1.0)
    t = times(n)
    hum = sum(np.sin(2 * np.pi * 120 * k * t) / k for k in (1, 2, 3, 5))
    place(buf, hum * curve(n, [(0, 0), (0.15, 1), (1, 0)]), 0.22, 0.07)
    return reverb(rng, buf, 1.0, 0.2)


def fuse(rng):
    buf = zeros(0.8)
    place(buf, scrape(rng, 0.18, 1800, 6000, 90), 0.02, 0.2)
    place(buf, modal(rng, 1500, 0.2, "porcelain", 0.15, 0.9), 0.22, 0.7)
    place(buf, thump(rng, 160, 0.12, 0.06), 0.22, 0.6)
    click(rng, buf, 0.33, 3100, 0.5, "metal")
    for _ in range(14):
        place(buf, burst(rng, 0.004, 3000, 12000, 0.003), 0.36 + rng.exponential(0.06), rng.uniform(0.05, 0.3))
    return reverb(rng, buf, 0.5, 0.1)


def valve(rng):
    buf = zeros(2.0)
    for i, at in enumerate((0.02, 0.6, 1.18)):
        place(buf, squeak(rng, 0.45, 370 + 40 * i, 0.3, 0.9), at, 0.4)
        place(buf, scrape(rng, 0.45, 200, 1500, 28), at, 0.2)
    place(buf, modal(rng, 480, 0.3, "metal", 0.2, 0.7), 1.68, 0.4)
    return reverb(rng, buf, 1.0, 0.2)


def steam(rng):
    n = samples(2.4)
    x = high(white(rng, n), 1500) * curve(n, [(0, 0), (0.04, 1), (0.25, 0.65), (0.7, 0.35), (1, 0)])
    x += band(white(rng, n), 300, 1400) * curve(n, [(0, 0), (0.05, 0.6), (1, 0)]) * 0.4
    x *= 1 + 0.15 * lfo(rng, n, 9)
    return reverb(rng, x * 0.4, 0.9, 0.16)


def clock_set(rng):
    buf = zeros(1.5)
    at = 0.03
    for k in range(14):
        click(rng, buf, at, 2600 + (k % 2) * 500, 0.35, "metal")
        at += 0.045 + 0.002 * k
    place(buf, modal(rng, 620, 0.5, "bell", 0.4, 0.4), at + 0.08, 0.45)
    return reverb(rng, buf, 0.6, 0.14)


def tuning(rng):
    n = samples(2.6)
    t = times(n)
    f = curve(n, [(0, 2800), (0.25, 700), (0.5, 1900), (0.72, 950), (0.85, 1180), (1, 1150)])
    whistle = np.sin(freq_phase(f)) * (0.5 + 0.5 * np.abs(lfo(rng, n, 5)))
    static = band(white(rng, n), 400, 4200) * (0.4 + 0.6 * np.abs(lfo(rng, n, 11)))
    x = whistle * 0.25 + static * 0.3 * curve(n, [(0, 1), (0.7, 0.8), (1, 0.15)])
    x += 0.2 * np.sin(2 * np.pi * 1150 * t) * curve(n, [(0, 0), (0.75, 0), (0.85, 1), (1, 1)])
    return fade(saturate(x, 2.0), 0.02, 0.2)


def transmission_ok(rng):
    buf = zeros(1.7)
    click(rng, buf, 0.0, 1600, 0.7)
    for i, hz in enumerate((784, 988, 1175)):
        place(buf, beep(hz, 0.17), 0.1 + i * 0.2, 0.5)
    place(buf, fade(burst(rng, 0.5, 500, 3500, 0.5), 0.02, 0.1), 0.78, 0.25)
    click(rng, buf, 1.32, 1300, 0.5)
    return saturate(low(buf, 4500), 1.8)


def pedal(rng):
    buf = zeros(0.9)
    place(buf, squeak(rng, 0.28, 440, 0.2, 0.6), 0.0, 0.2)
    place(buf, thump(rng, 110, 0.2, 0.1), 0.24, 0.7)
    place(buf, modal(rng, 520, 0.4, "tin", 0.4, 0.8), 0.25, 0.55)
    click(rng, buf, 0.55, 1800, 0.3, "metal")
    return reverb(rng, buf, 0.8, 0.18)


def chamber_open(rng):
    buf = zeros(3.3)
    latch(rng, buf, 0.05, 1.4, 640)
    n = samples(1.4)
    place(buf, high(white(rng, n), 1100) * curve(n, [(0, 0), (0.05, 1), (1, 0)]), 0.3, 0.2)
    place(buf, squeak(rng, 1.3, 170, 0.25, 0.7), 1.3, 0.35)
    place(buf, shaped_noise(rng, samples(2.0), 25, 140) * curve(samples(2.0), [(0, 0), (0.4, 1), (1, 0)]), 1.0, 0.35)
    place(buf, thump(rng, 60, 0.5, 0.3), 2.65, 0.7)
    return reverb(rng, buf, 1.9, 0.3, tail=False)


def write_off_stamp(rng):
    """A baixa definitiva: o carimbo, seco e grande, numa sala vazia."""
    buf = zeros(1.6)
    place(buf, thump(rng, 68, 0.9, 0.45), 0.08, 1.0)
    place(buf, modal(rng, 175, 0.5, "wood", 1.8, 0.8), 0.08, 0.8)
    place(buf, burst(rng, 0.06, 900, 7000, 0.035), 0.08, 0.45)
    return saturate(reverb(rng, buf, 2.2, 0.38), 1.6)


def key_cabinet(rng):
    buf = zeros(1.6)
    place(buf, squeak(rng, 0.45, 560, 0.2, 0.5), 0.0, 0.2)
    place(buf, keys(rng, 1.0, 20), 0.4, 0.7)
    place(buf, thump(rng, 200, 0.15, 0.08), 1.35, 0.4)
    place(buf, modal(rng, 700, 0.2, "tin", 0.25, 0.8), 1.35, 0.4)
    return reverb(rng, buf, 0.6, 0.12)


def crank(rng):
    buf = zeros(2.3)
    for turn in range(4):
        at = 0.03 + turn * 0.55
        for k in range(6):
            click(rng, buf, at + k * 0.075, 1100 + 80 * (k % 3), 0.4, "metal")
        place(buf, squeak(rng, 0.45, 210, 0.3, 0.8), at + 0.03, 0.18)
        place(buf, scrape(rng, 0.5, 100, 900, 24), at, 0.2)
    return reverb(rng, buf, 0.8, 0.15)


def turnstile(rng):
    buf = zeros(1.3)
    for at, g in ((0.02, 0.9), (0.24, 0.6), (0.46, 0.45), (0.74, 1.0)):
        place(buf, modal(rng, 430, 0.35, "metal", 0.22, 0.85), at, g * 0.7)
        place(buf, thump(rng, 130, 0.1, 0.05), at, g * 0.4)
    place(buf, scrape(rng, 0.6, 300, 2000, 35), 0.08, 0.15)
    return reverb(rng, buf, 1.1, 0.22)


def chain(rng):
    buf = zeros(1.8)
    for _ in range(75):
        place(buf, modal(rng, rng.uniform(700, 2900), 0.15, "metal", rng.uniform(0.05, 0.16), 0.85),
              rng.beta(1.5, 2.0) * 1.55, rng.uniform(0.05, 0.45))
    place(buf, scrape(rng, 1.3, 250, 2500, 45), 0.05, 0.18)
    return reverb(rng, buf, 1.0, 0.2)


def punch_clock(rng):
    buf = zeros(1.4)
    place(buf, scrape(rng, 0.12, 1500, 5000, 100), 0.0, 0.2)
    place(buf, thump(rng, 120, 0.25, 0.1), 0.18, 1.0)
    place(buf, modal(rng, 560, 0.4, "tin", 0.35, 0.9), 0.18, 0.7)
    place(buf, modal(rng, 1760, 1.0, "bell", 0.6, 0.5, 0.004), 0.26, 0.45)
    return reverb(rng, buf, 0.7, 0.15)


def drawer(rng):
    buf = zeros(1.4)
    n = samples(0.75)
    roll = band(white(rng, n), 180, 2200) * (1 + 0.6 * np.sin(2 * np.pi * 19 * times(n))) * curve(n, [(0, 0), (0.2, 1), (0.9, 0.7), (1, 0)])
    place(buf, roll * 0.22, 0.04)
    place(buf, squeak(rng, 0.3, 640, 0.15, 0.6), 0.2, 0.08)
    place(buf, thump(rng, 130, 0.2, 0.1), 0.8, 0.8)
    place(buf, modal(rng, 390, 0.45, "tin", 0.45, 0.7), 0.8, 0.5)
    return reverb(rng, buf, 0.6, 0.14)


def phone_bell(rng, buf, at, seconds):
    """Campainha eletromecânica: um martelo batendo ~22 vezes por segundo em dois sinos."""
    strikes = int(seconds * 22)
    for k in range(strikes):
        hz = 1340 if k % 2 == 0 else 1685
        place(buf, modal(rng, hz, 0.5, "bell", 0.35, 0.65, 0.002), at + k / 22, 0.28)


def phone_ring(rng):
    buf = zeros(3.6)
    phone_bell(rng, buf, 0.02, 0.9)
    phone_bell(rng, buf, 1.9, 0.9)
    return reverb(rng, buf, 0.9, 0.16, tail=False)


def phone_answer(rng):
    buf = zeros(1.3)
    click(rng, buf, 0.02, 1100, 1.0)
    place(buf, modal(rng, 1340, 0.25, "bell", 0.12, 0.3), 0.03, 0.15)
    click(rng, buf, 0.16, 1900, 0.5)
    n = samples(0.95)
    line = band(white(rng, n), 350, 3000) * 0.08 + 0.05 * np.sin(2 * np.pi * 425 * times(n))
    place(buf, fade(line, 0.05, 0.15), 0.3)
    return buf


# ---------------------------------------------------------------- interface
def ui_touch(rng):
    buf = zeros(0.1)
    place(buf, modal(rng, 1500, 0.07, "wood", 0.25, 0.5), 0.0)
    return buf


def ui_confirm(rng):
    buf = zeros(0.45)
    click(rng, buf, 0.0, 2000, 0.7, "metal")
    place(buf, modal(rng, 880, 0.3, "bell", 0.18, 0.3, 0.002), 0.03, 0.45)
    place(buf, modal(rng, 1320, 0.3, "bell", 0.18, 0.3, 0.002), 0.12, 0.45)
    return buf


def ui_deny(rng):
    buf = zeros(0.4)
    for at in (0.0, 0.15):
        t = times(samples(0.11))
        buzz = np.tanh(3 * np.sin(2 * np.pi * 150 * t)) + 0.5 * np.tanh(3 * np.sin(2 * np.pi * 157 * t))
        place(buf, fade(low(buzz, 1800), 0.006, 0.02), at, 0.6)
    return buf


def ui_paper(rng):
    return paper(rng, 0.4, 60)


def ui_stamp(rng):
    buf = zeros(0.4)
    place(buf, thump(rng, 130, 0.2, 0.09), 0.02, 1.0)
    place(buf, modal(rng, 300, 0.15, "wood", 0.7, 0.6), 0.02, 0.6)
    place(buf, burst(rng, 0.04, 1200, 5000, 0.02), 0.02, 0.25)
    return buf


def ui_key(rng):
    buf = zeros(0.12)
    place(buf, modal(rng, 2100, 0.06, "plastic", 0.5, 0.9), 0.0, 0.8)
    place(buf, modal(rng, 520, 0.08, "wood", 0.3, 0.6), 0.008, 0.6)
    return buf


def ui_warning(rng):
    buf = zeros(0.9)
    for at in (0.0, 0.28):
        place(buf, modal(rng, 660, 0.55, "bell", 0.45, 0.45, 0.003), at, 0.6)
    return buf


STEPS = ["granilite", "ladrilho", "madeira", "metal", "terra", "carpete", "agua"]

SOUNDS = {f"passo_{s}_{v}": partial(step, s, v) for s in STEPS for v in range(1, 5)}
SOUNDS.update({
    "porta_abrir": door_open, "porta_fechar": door_close, "porta_bater": door_slam, "porta_trancada": door_locked,
    "porta_arrombar": door_force, "porta_destrancar": door_unlock, "porta_correr": door_slide, "portao_ferro": iron_gate,
    "passagem_secreta": secret_passage,
    "lanterna_clique": flashlight_click, "radio_ptt": radio_ptt, "radio_fim": radio_end, "sinalizador": flare,
    "sinalizador_loop": flare_loop, "vacuometro_tique": vacuum_tick, "sensor_bip": sensor_beep, "sensor_alerta": sensor_alert,
    "pe_de_cabra": crowbar, "gazua": lockpick, "reparo": repair, "corte": cut, "calco": wedge, "metronomo": metronome_tick,
    "metronomo_corda": metronome_wind, "flash": camera_flash, "papel": paper, "carimbo": stamp, "bandagem": bandage,
    "pilhas": batteries, "porcelana": porcelain, "chaves": keys, "item_pegar": item_pick, "item_soltar": item_drop,
    "item_trocar": item_swap, "colete": vest,
    "disjuntor": breaker, "fusivel_encaixe": fuse, "valvula": valve, "vapor": steam, "relogio_acertar": clock_set,
    "console_sintonia": tuning, "transmissao_ok": transmission_ok, "pedal": pedal, "camara_abrir": chamber_open,
    "baixa_carimbo": write_off_stamp, "claviculario": key_cabinet, "manivela": crank, "catraca": turnstile,
    "corrente": chain, "ponto_bater": punch_clock, "gaveta": drawer, "telefone_toque": phone_ring,
    "telefone_atender": phone_answer,
    "ui_toque": ui_touch, "ui_confirma": ui_confirm, "ui_nega": ui_deny, "ui_papel": ui_paper, "ui_carimbo": ui_stamp,
    "ui_tecla": ui_key, "ui_aviso": ui_warning,
})
