"""Assinaturas das seis criaturas (GDD seção 3), eventos do mundo e sons do corpo."""
from __future__ import annotations

import numpy as np

from dsp import (SR, band, breathe, burst, curve, decay, drift, fade, fft_filter, freq_phase, high, impulse, lfo,
                 loop_hz, low, modal, normalize, place, resonate, reverb, samples, saturate, scrape,
                 shaped_noise, squeak, sweep_filter, thump, times, voice, white, zeros)
from foley import click, keys, latch, paper


def felt(rng, seconds: float = 0.5):
    """Feltro: pancada sem ataque nem agudo, a matéria da Surdina."""
    n = samples(seconds)
    x = band(white(rng, n), 40, 420) * curve(n, [(0, 0), (0.18, 1), (1, 0)]) ** 2
    return normalize(x)


def sub(seconds: float, f0: float, f1: float, points):
    n = samples(seconds)
    return np.sin(freq_phase(np.linspace(f0, f1, n))) * curve(n, points)


# ---------------------------------------------------------------- Surdina: a morte do som
def surdina_smother(rng):
    buf = zeros(2.6)
    n = len(buf)
    room = shaped_noise(rng, n, 60, 9000, 0.3)
    closing = sweep_filter(room, curve(n, [(0, 7000), (0.15, 2500), (0.45, 400), (0.7, 90), (1, 50)]), 0.8)
    place(buf, closing * curve(n, [(0, 0), (0.04, 1), (0.5, 0.6), (1, 0)]), 0.0, 0.5)
    place(buf, felt(rng, 0.7), 0.55, 0.8)
    place(buf, sub(1.8, 58, 34, [(0, 0), (0.25, 1), (1, 0)]), 0.6, 0.5)
    return buf


def surdina_inhale(rng):
    buf = zeros(3.0)
    place(buf, breathe(rng, 2.4, True, 650), 0.05, 0.6)
    place(buf, sub(2.8, 31, 52, [(0, 0), (0.7, 1), (0.95, 0.6), (1, 0)]), 0.0, 0.55)
    place(buf, felt(rng, 0.45), 2.45, 0.6)
    return reverb(rng, low(buf, 1400), 0.8, 0.12, bright=1500, tail=False)


def surdina_lift(rng):
    """Captura: as mãos se fecham, o ar é puxado e sobra só um fio de ouvido."""
    buf = zeros(4.6)
    place(buf, felt(rng, 0.4), 0.05, 1.0)
    place(buf, felt(rng, 0.4), 0.22, 0.9)
    place(buf, low(breathe(rng, 1.6, True, 700), 1500), 0.3, 0.45)
    for at in (0.6, 1.15, 1.9):
        place(buf, low(squeak(rng, 0.5, 120, 0.3, 1.0), 900), at, 0.18)
    place(buf, sub(3.8, 38, 66, [(0, 0), (0.3, 1), (0.55, 0.8), (0.7, 0)]), 0.3, 0.55)
    n = samples(2.2)
    place(buf, np.sin(2 * np.pi * 3100 * times(n)) * curve(n, [(0, 0), (0.3, 1), (1, 0)]), 2.3, 0.05)
    return buf


def surdina_release(rng):
    buf = zeros(2.8)
    place(buf, breathe(rng, 1.3, False, 800), 0.05, 0.5)
    place(buf, felt(rng, 0.5), 0.2, 0.5)
    n = samples(2.1)
    opening = sweep_filter(shaped_noise(rng, n, 50, 9000, 0.35), curve(n, [(0, 90), (0.5, 700), (1, 6000)]), 0.8)
    place(buf, opening * curve(n, [(0, 0), (0.6, 1), (1, 0)]), 0.7, 0.3)
    return buf


def surdina_death(rng):
    """Um sino abafado pela mão; depois só os passos dela, que continuam andando."""
    buf = zeros(5.6)
    bell = modal(rng, 392, 2.2, "bell", 1.8, 0.6, 0.002)
    hush = sweep_filter(bell, curve(len(bell), [(0, 8000), (0.28, 7000), (0.4, 250), (1, 80)]), 0.8)
    place(buf, hush * curve(len(bell), [(0, 1), (0.3, 1), (0.55, 0.1), (1, 0)]), 0.05, 0.8)
    place(buf, felt(rng, 0.6), 0.78, 0.9)
    for i in range(6):
        stepn = low(thump(rng, 62, 0.35, 0.16), 500)
        place(buf, stepn, 2.0 + i * 0.55, 0.55 * (1 - i * 0.14))
    return reverb(rng, buf, 1.4, 0.22, bright=900, tail=False)


# ---------------------------------------------------------------- Plantonista: maca e chaves
def plantonista_wheel(rng):
    """Rodinha com um lado torto: range uma vez por volta, a estrutura de ferro chacoalha junto."""
    seconds, turns = 10.0, 9
    n = samples(seconds)
    buf = shaped_noise(rng, n, 45, 420, 0.4) * (0.75 + 0.25 * lfo(rng, n, turns, 2)) * 0.11
    for i in range(turns):
        at = i * seconds / turns
        place(buf, squeak(rng, 0.36, 1180 + rng.uniform(-60, 60), 0.22, 0.45), at + rng.uniform(0, 0.03), 0.34, wrap=True)
        place(buf, squeak(rng, 0.14, 1650, -0.12, 0.3), at + 0.56, 0.13, wrap=True)
        place(buf, modal(rng, 260, 0.4, "tin", 0.3, 0.45), at + 0.42, 0.2, wrap=True)
        for _ in range(5):
            place(buf, modal(rng, rng.uniform(900, 3200), 0.09, "metal", 0.04, 0.6), at + rng.uniform(0, 1.1), rng.uniform(0.02, 0.09), wrap=True)
    return reverb(rng, buf, 1.2, 0.18, wrap=True)


def plantonista_keys(rng):
    buf = zeros(1.7)
    place(buf, keys(rng, 0.8, 22), 0.0, 1.0)
    place(buf, keys(rng, 0.8, 14), 0.75, 0.6)
    return buf


def plantonista_note(rng):
    buf = zeros(2.0)
    latch(rng, buf, 0.02, 0.6, 2400)
    at = 0.3
    while at < 1.55:
        length = rng.uniform(0.05, 0.16)
        stroke = band(white(rng, samples(length)), 2200, 7500) * np.sin(np.linspace(0, np.pi, samples(length)))
        place(buf, stroke, at, rng.uniform(0.12, 0.28))
        at += length + rng.uniform(0.02, 0.09)
    place(buf, modal(rng, 500, 0.12, "wood", 0.4, 0.7), 1.68, 0.6)
    return buf


def plantonista_charge(rng):
    buf = zeros(2.6)
    place(buf, modal(rng, 210, 1.0, "tin", 1.0, 0.9, 0.03), 0.02, 0.8)
    place(buf, thump(rng, 75, 0.4, 0.2), 0.02, 0.8)
    at, gap = 0.2, 0.24
    while at < 2.2:
        place(buf, squeak(rng, gap * 0.8, 1300 + at * 160, 0.2, 0.6), at, 0.35)
        place(buf, keys(rng, 0.35, 5), at, 0.25)
        place(buf, thump(rng, 90, 0.12, 0.06), at + gap * 0.5, 0.45)
        at += gap
        gap = max(0.11, gap * 0.9)
    n = samples(2.2)
    place(buf, shaped_noise(rng, n, 80, 1200, 0.3) * curve(n, [(0, 0), (0.85, 1), (1, 0)]), 0.2, 0.3)
    place(buf, low(breathe(rng, 0.7, False, 600), 1400), 0.5, 0.35)
    return saturate(reverb(rng, buf, 1.0, 0.18, tail=False), 1.8)


def cloth(rng, seconds, lo=500, hi=5500):
    n = samples(seconds)
    x = band(white(rng, n), lo, hi) * np.abs(fft_filter(white(rng, n), 0, 14)) ** 1.5
    return normalize(x * np.sin(np.linspace(0, np.pi, n)) ** 0.8)


def plantonista_sheet(rng):
    buf = zeros(1.9)
    place(buf, cloth(rng, 1.2), 0.02, 0.7)
    place(buf, cloth(rng, 0.8, 300, 3000), 0.95, 0.45)
    place(buf, thump(rng, 110, 0.2, 0.1), 0.9, 0.2)
    return reverb(rng, buf, 0.7, 0.12)


def plantonista_strap(rng):
    buf = zeros(1.3)
    place(buf, squeak(rng, 0.4, 240, 0.25, 1.0), 0.02, 0.35)
    place(buf, scrape(rng, 0.35, 700, 3500, 70), 0.05, 0.25)
    latch(rng, buf, 0.52, 1.3, 2200)
    place(buf, burst(rng, 0.1, 400, 2500, 0.05), 0.62, 0.45)
    latch(rng, buf, 0.85, 0.6, 2900)
    return reverb(rng, buf, 0.6, 0.12)


def plantonista_discharge(rng):
    """Alta: carimbo no prontuário, o lençol sobe, o lençol baixa, o leito range vazio."""
    buf = zeros(5.4)
    place(buf, thump(rng, 80, 0.5, 0.25), 0.15, 1.0)
    place(buf, modal(rng, 210, 0.4, "wood", 1.4, 0.8), 0.15, 0.7)
    place(buf, paper(rng, 0.6, 50), 0.6, 0.25)
    place(buf, cloth(rng, 1.5), 1.35, 0.55)
    place(buf, cloth(rng, 1.3, 250, 2500), 3.1, 0.4)
    place(buf, squeak(rng, 0.8, 340, -0.2, 0.6), 4.1, 0.2)
    place(buf, keys(rng, 0.7, 7), 4.6, 0.16)
    return reverb(rng, buf, 1.7, 0.24, tail=False)


# ---------------------------------------------------------------- Observado: tubo de TV e obturador
def crt(n, rng, loop=True):
    t = times(n)
    f = (lambda hz: loop_hz(hz, n)) if loop else (lambda hz: hz)
    x = 0.28 * np.sin(2 * np.pi * f(3950) * t) + 0.16 * np.sin(2 * np.pi * f(7870) * t) + 0.04 * np.sin(2 * np.pi * f(15625) * t)
    x *= 0.82 + 0.18 * np.sin(2 * np.pi * f(60) * t)
    buzz = np.tanh(3 * np.sin(2 * np.pi * f(120) * t))
    x += 0.05 * fft_filter(buzz, 0, 1500)
    return x


def observado_hum(rng):
    n = samples(10.0)
    x = crt(n, rng) * (0.85 + 0.15 * lfo(rng, n, 6))
    x += shaped_noise(rng, n, 2500, 9000) * 0.035
    return drift(rng, x, 0.0015, 4)


def shutter(rng, buf, at, gain=1.0):
    click(rng, buf, at, 3100, gain, "metal")
    place(buf, scrape(rng, 0.045, 1800, 9000, 300), at + 0.012, gain * 0.6)
    click(rng, buf, at + 0.068, 2200, gain * 0.85, "metal")
    place(buf, thump(rng, 190, 0.07, 0.035), at + 0.068, gain * 0.4)


def observado_shutter(rng):
    buf = zeros(0.45)
    shutter(rng, buf, 0.004)
    return reverb(rng, buf, 0.5, 0.12, tail=False)


def observado_rush(rng):
    buf = zeros(2.2)
    n = samples(1.9)
    f = curve(n, [(0, 1100), (0.7, 3400), (1, 6200)])
    whine = (np.sin(freq_phase(f)) + 0.4 * np.sin(freq_phase(f * 1.503))) * curve(n, [(0, 0), (0.85, 1), (1, 0)])
    place(buf, whine, 0.0, 0.3)
    at, gap = 0.1, 0.36
    while at < 1.8:
        shutter(rng, buf, at, 0.35 + at * 0.3)
        at += gap
        gap = max(0.09, gap * 0.78)
    place(buf, thump(rng, 70, 0.4, 0.2), 1.85, 0.9)
    return saturate(buf, 1.6)


def observado_reveal(rng):
    """Captura: o clarão, depois o banho de revelação e o retrato que fica."""
    buf = zeros(4.2)
    n = samples(0.5)
    place(buf, np.sin(freq_phase(np.linspace(900, 6500, n))) * np.linspace(0, 1, n) ** 2, 0.0, 0.2)
    shutter(rng, buf, 0.5, 1.0)
    place(buf, burst(rng, 0.5, 200, 12000, 0.25), 0.56, 0.9)
    place(buf, thump(rng, 58, 0.9, 0.5), 0.56, 1.0)
    for hz, g in ((1244, 0.2), (1318, 0.18), (2637, 0.08)):
        place(buf, modal(rng, hz, 3.0, "glass", 2.6, 0.2, 0.002), 0.62, g)
    wet = shaped_noise(rng, samples(2.4), 300, 2400, 0.4) * np.abs(lfo(rng, samples(2.4), 8))
    place(buf, fade(wet, 0.4, 0.8), 1.5, 0.2)
    return reverb(rng, buf, 1.6, 0.22, tail=False)


def observado_paper(rng):
    buf = zeros(1.2)
    place(buf, paper(rng, 1.0, 90), 0.02, 1.0)
    for _ in range(9):
        place(buf, modal(rng, rng.uniform(900, 2200), 0.05, "plastic", 0.3, 0.9), rng.uniform(0.05, 0.9), rng.uniform(0.1, 0.35))
    return buf


def observado_burn(rng):
    """Fixador: o retrato amarela e enruga; o zumbido cai junto com a fita."""
    buf = zeros(4.4)
    n = len(buf)
    for _ in range(330):
        at = rng.beta(1.6, 1.8) * 3.8
        place(buf, burst(rng, rng.uniform(0.003, 0.02), rng.uniform(900, 4000), 11000, None, 0.001), at, rng.uniform(0.03, 0.5) ** 1.4)
    place(buf, high(white(rng, n), 3000) * curve(n, [(0, 0), (0.3, 1), (0.85, 0.5), (1, 0)]), 0.0, 0.07)
    f = curve(n, [(0, 3950), (0.35, 2400), (0.7, 700), (1, 120)])
    place(buf, np.sin(freq_phase(f)) * curve(n, [(0, 0.2), (0.1, 1), (0.8, 0.5), (1, 0)]), 0.0, 0.13)
    place(buf, paper(rng, 1.6, 50), 1.8, 0.3)
    return saturate(buf, 1.5)


# ---------------------------------------------------------------- Arquivista: máquina de escrever
def typekey(rng, buf, at, gain=1.0):
    place(buf, burst(rng, 0.02, 1500, 8000, 0.012), at, gain * 0.55)
    place(buf, modal(rng, rng.uniform(1650, 2100), 0.08, "metal", 0.05, 0.9), at, gain * 0.5)
    place(buf, modal(rng, rng.uniform(270, 340), 0.12, "wood", 0.6, 0.8), at + 0.006, gain * 0.7)
    place(buf, burst(rng, 0.015, 800, 4000, 0.01), at + 0.055, gain * 0.2)


def arquivista_key(rng):
    buf = zeros(0.3)
    typekey(rng, buf, 0.004)
    return reverb(rng, buf, 0.45, 0.14, tail=False)


def plim(rng, buf, at, gain=1.0):
    place(buf, modal(rng, 2093, 1.4, "bell", 0.9, 0.55, 0.0015), at, gain)


def arquivista_ding(rng):
    buf = zeros(1.6)
    plim(rng, buf, 0.004)
    return reverb(rng, buf, 0.9, 0.18, tail=False)


def drawer_slide(rng, seconds):
    n = samples(seconds)
    roll = band(white(rng, n), 200, 2400) * (1 + 0.6 * np.sin(2 * np.pi * 21 * times(n)))
    return normalize(roll * np.sin(np.linspace(0, np.pi, n)))


def arquivista_drawer(rng):
    buf = zeros(1.5)
    latch(rng, buf, 0.02, 0.6, 1300)
    place(buf, drawer_slide(rng, 0.65), 0.1, 0.35)
    place(buf, thump(rng, 120, 0.25, 0.12), 0.8, 0.8)
    place(buf, modal(rng, 330, 0.5, "tin", 0.55, 0.8), 0.8, 0.6)
    return reverb(rng, buf, 1.0, 0.18)


def arquivista_riffle(rng):
    """Seis mãos folheando: rajadas de fichas com pausas curtas."""
    n = samples(9.0)
    buf = shaped_noise(rng, n, 1500, 6000) * 0.012
    at = 0.0
    while at < 9.0:
        count, step = int(rng.integers(6, 22)), rng.uniform(0.028, 0.06)
        for k in range(count):
            place(buf, burst(rng, 0.022, rng.uniform(900, 2500), rng.uniform(5000, 10000), 0.014, 0.003),
                  at + k * step, rng.uniform(0.12, 0.45) * np.sin(np.pi * (k + 0.5) / count), wrap=True)
        at += count * step + rng.uniform(0.12, 0.6)
    return reverb(rng, buf, 0.6, 0.12, wrap=True)


def arquivista_knocks(rng):
    """Batidas abafadas de dentro da gaveta, irregulares como um pedido."""
    buf = zeros(10.0)
    for start, hits in ((0.4, 3), (2.9, 2), (4.8, 4), (7.9, 2)):
        for k in range(hits):
            at = start + k * rng.uniform(0.26, 0.38)
            place(buf, modal(rng, rng.uniform(105, 125), 0.45, "wood", 2.0, 0.3), at, rng.uniform(0.6, 1.0), wrap=True)
            place(buf, modal(rng, 410, 0.3, "tin", 0.25, 0.2), at, 0.14, wrap=True)
    buf = fft_filter(buf, 45, 900)
    return reverb(rng, buf, 0.7, 0.16, bright=1200, wrap=True)


def arquivista_file_away(rng):
    """Arquivamento: a gaveta abre, as mãos dobram, a gaveta fecha. Plim."""
    buf = zeros(4.4)
    latch(rng, buf, 0.02, 0.8, 1200)
    place(buf, drawer_slide(rng, 0.8), 0.12, 0.45)
    for i in range(34):
        typekey(rng, buf, 0.9 + i * 0.048, 0.2 + 0.012 * i)
    place(buf, paper(rng, 1.2, 80), 1.3, 0.4)
    place(buf, cloth(rng, 0.9, 300, 2500), 1.7, 0.3)
    place(buf, drawer_slide(rng, 0.35), 2.55, 0.45)
    place(buf, thump(rng, 70, 0.6, 0.3), 2.9, 1.0)
    place(buf, modal(rng, 300, 0.8, "tin", 0.8, 0.9), 2.9, 0.75)
    plim(rng, buf, 3.35, 0.55)
    return reverb(rng, buf, 1.2, 0.2, tail=False)


# ---------------------------------------------------------------- Acompanhante: passos atrasados e cantiga
# Cantiga original (lá menor, 3/4). Notas MIDI e duração em tempos; 0 é pausa.
LULLABY = [(69, 2), (72, 1), (71, 2), (67, 1), (69, 1), (64, 2), (0, 1),
           (65, 2), (69, 1), (67, 1.5), (64, 1.5), (62, 1), (64, 2), (0, 1)]


def midi_hz(note):
    return 440.0 * 2 ** ((note - 69) / 12)


def hum_melody(rng, notes, beat, transpose=0, skip=0.0):
    """Cantarola de boca fechada. skip descarta notas para a melodia ficar quase irreconhecível."""
    total = sum(d for _, d in notes) * beat
    buf = zeros(total + 1.0)
    at = 0.0
    for note, dur in notes:
        if note and rng.random() >= skip:
            n = samples(dur * beat * 1.12)
            f = midi_hz(note + transpose) * np.ones(n)
            glide = min(n, samples(0.14))
            f[:glide] *= np.linspace(0.955, 1.0, glide)
            f *= 1 + rng.uniform(-0.008, 0.008)
            v = voice(rng, f, "mu" if rng.random() < 0.6 else "mo", 0.09, 0.011)
            place(buf, v * curve(n, [(0, 0), (0.22, 1), (0.7, 0.75), (1, 0)]), at, rng.uniform(0.6, 1.0))
        at += dur * beat
    return buf


def acompanhante_step(rng):
    buf = zeros(0.55)
    place(buf, low(thump(rng, 78, 0.14, 0.07), 600), 0.02, 0.8)
    place(buf, burst(rng, 0.07, 300, 2200, 0.045, 0.012), 0.02, 0.28)
    place(buf, low(thump(rng, 95, 0.1, 0.05), 700), 0.105, 0.4)
    place(buf, cloth(rng, 0.3, 700, 3500), 0.12, 0.09)
    return reverb(rng, buf, 0.5, 0.14, bright=1800, tail=False)


def acompanhante_hand(rng):
    buf = zeros(1.8)
    place(buf, cloth(rng, 0.5, 400, 3000), 0.02, 0.45)
    place(buf, low(thump(rng, 130, 0.12, 0.06), 900), 0.4, 0.5)
    n = samples(1.2)
    note = voice(rng, np.linspace(midi_hz(64), midi_hz(64.2), n), "m", 0.12) * curve(n, [(0, 0), (0.4, 1), (1, 0)])
    place(buf, note, 0.5, 0.3)
    return reverb(rng, buf, 1.1, 0.2, tail=False)


def acompanhante_grip(rng):
    buf = zeros(0.9)
    place(buf, low(squeak(rng, 0.45, 170, 0.3, 1.0), 2200), 0.02, 0.6)
    place(buf, scrape(rng, 0.4, 500, 2500, 90), 0.05, 0.22)
    place(buf, low(thump(rng, 90, 0.25, 0.12), 500), 0.4, 0.5)
    return buf


def acompanhante_lullaby(rng):
    seconds = 18.0
    beat = seconds / (sum(d for _, d in LULLABY) + 1.5)
    buf = zeros(seconds)
    place(buf, hum_melody(rng, LULLABY, beat, -5, skip=0.12), 0.3, 0.5, wrap=True)
    place(buf, hum_melody(rng, LULLABY, beat, -5.14, skip=0.45), 0.3 + beat * 0.5, 0.18, wrap=True)
    buf += shaped_noise(rng, len(buf), 150, 3000, 0.5) * 0.012
    buf = drift(rng, fft_filter(buf, 120, 2600), 0.006, 5)
    return reverb(rng, buf, 2.6, 0.45, bright=2200, wrap=True)


def acompanhante_release(rng):
    buf = zeros(3.0)
    place(buf, cloth(rng, 0.6, 400, 3000), 0.02, 0.35)
    place(buf, breathe(rng, 1.0, False, 900), 0.25, 0.35)
    place(buf, hum_melody(rng, [(69, 1), (64, 1.6)], 0.6), 0.7, 0.3)
    return reverb(rng, buf, 1.3, 0.25, tail=False)


def acompanhante_lead(rng):
    """Levado pela mão: a cantiga começa e dois rastros de passos viram um só."""
    buf = zeros(5.6)
    place(buf, hum_melody(rng, LULLABY[:5], 0.55, -5), 0.1, 0.55)
    for i in range(8):
        far = 1 - i * 0.1
        step_snd = low(thump(rng, 80, 0.14, 0.07), 1400 - i * 140)
        place(buf, step_snd, 0.3 + i * 0.6, 0.6 * far)
        if i < 5:
            place(buf, low(thump(rng, 95, 0.12, 0.06), 900), 0.55 + i * 0.6, 0.4 * far)
    place(buf, sub(3.5, 55, 36, [(0, 0), (0.6, 1), (1, 0)]), 2.0, 0.25)
    return reverb(rng, drift(rng, buf, 0.003, 3), 2.0, 0.3, bright=1800, tail=False)


# ---------------------------------------------------------------- Inquilino: móveis no andar de cima
def furniture_drag(rng, seconds, weight=1.0):
    n = samples(seconds)
    env = curve(n, [(0, 0), (0.12, 1), (0.45, 0.45), (0.7, 0.95), (1, 0)])
    stick = scrape(rng, seconds, 90, 900, 17 / weight)
    groan = low(squeak(rng, seconds, 92 / weight, 0.18, 1.0), 800)
    return normalize((stick * 0.8 + groan * 0.6) * env)


def inquilino_drag(rng):
    buf = zeros(3.6)
    place(buf, furniture_drag(rng, 1.9), 0.05, 0.8)
    place(buf, furniture_drag(rng, 1.1, 1.4), 2.05, 0.65)
    place(buf, thump(rng, 62, 0.4, 0.2), 3.15, 0.7)
    buf = low(buf, 750)
    return reverb(rng, buf, 1.2, 0.3, bright=900, tail=False)


def inquilino_crack(rng):
    buf = zeros(1.0)
    place(buf, modal(rng, 420, 0.3, "wood", 1.0, 1.0), 0.004, 1.0)
    place(buf, burst(rng, 0.03, 900, 9000, 0.015), 0.004, 0.7)
    for _ in range(10):
        place(buf, modal(rng, rng.uniform(600, 2200), 0.07, "wood", 0.4, 0.9), 0.03 + rng.exponential(0.07), rng.uniform(0.1, 0.4))
    return reverb(rng, buf, 0.9, 0.2, tail=False)


def inquilino_arm(rng):
    buf = zeros(2.2)
    n = samples(0.7)
    swoosh = sweep_filter(white(rng, n), curve(n, [(0, 200), (0.75, 2400), (1, 500)]), 1.8, "band") * curve(n, [(0, 0), (0.75, 1), (1, 0)])
    place(buf, low(squeak(rng, 0.8, 110, 0.5, 1.0), 1400), 0.02, 0.45)
    place(buf, swoosh, 0.55, 0.45)
    place(buf, thump(rng, 68, 0.6, 0.3), 1.2, 1.0)
    place(buf, modal(rng, 150, 0.7, "wood", 2.2, 0.8), 1.2, 0.7)
    return saturate(reverb(rng, buf, 1.0, 0.2, tail=False), 1.6)


def inquilino_move(rng):
    """Mudança: a porta bate e os móveis se rearranjam por cima de quem ficou dentro."""
    buf = zeros(5.4)
    place(buf, thump(rng, 70, 0.8, 0.4), 0.3, 1.0)
    place(buf, modal(rng, 110, 0.9, "wood", 2.6, 0.9), 0.3, 0.9)
    latch(rng, buf, 0.34, 0.8)
    for at, length, weight in ((0.9, 1.3, 1.0), (1.8, 1.6, 1.3), (3.0, 1.0, 0.8)):
        place(buf, furniture_drag(rng, length, weight), at, 0.55)
    for at in (1.5, 2.4, 3.3, 3.9, 4.35):
        place(buf, thump(rng, rng.uniform(55, 90), 0.5, 0.25), at, rng.uniform(0.5, 0.9))
        place(buf, modal(rng, rng.uniform(130, 300), 0.5, "wood", 1.6, 0.6), at, 0.45)
    return saturate(reverb(rng, buf, 1.5, 0.28, bright=2200, tail=False), 1.5)


def inquilino_dust(rng):
    buf = zeros(2.4)
    n = len(buf)
    buf += high(white(rng, n), 2800) * curve(n, [(0, 0), (0.2, 1), (0.6, 0.5), (1, 0)]) * 0.035
    for _ in range(240):
        place(buf, burst(rng, rng.uniform(0.002, 0.008), 2500, 9500, None, 0.001), rng.beta(1.6, 2.6) * 2.3, rng.uniform(0.02, 0.3) ** 1.3)
    place(buf, low(squeak(rng, 0.9, 80, 0.2, 0.8), 500), 0.1, 0.25)
    return buf


def inquilino_return(rng):
    buf = zeros(3.0)
    latch(rng, buf, 0.05, 0.8)
    place(buf, squeak(rng, 1.0, 230, -0.3, 0.8), 0.2, 0.3)
    place(buf, thump(rng, 110, 0.25, 0.12), 1.3, 0.7)
    place(buf, modal(rng, 260, 0.4, "wood", 1.2, 0.6), 1.3, 0.5)
    place(buf, low(breathe(rng, 1.1, False, 260), 700), 1.6, 0.45)
    return reverb(rng, buf, 1.0, 0.2, tail=False)


# ---------------------------------------------------------------- eventos do mundo
def lights_off(rng):
    buf = zeros(1.0)
    latch(rng, buf, 0.01, 1.0, 900)
    n = samples(0.6)
    place(buf, np.sin(freq_phase(np.linspace(120, 45, n))) * curve(n, [(0, 1), (1, 0)]), 0.05, 0.35)
    return reverb(rng, buf, 0.8, 0.16, tail=False)


def lights_on(rng):
    buf = zeros(1.6)
    for at in (0.02, 0.22, 0.31, 0.55):
        click(rng, buf, at, rng.uniform(1600, 2600), 0.45, "glass")
        place(buf, burst(rng, 0.06, 100, 2500, 0.04), at, 0.25)
    n = samples(0.95)
    t = times(n)
    hum = sum(np.sin(2 * np.pi * 120 * k * t) / k**0.8 for k in (1, 2, 3, 4, 6))
    place(buf, hum * curve(n, [(0, 0), (0.15, 1), (0.6, 0.5), (1, 0)]), 0.55, 0.14)
    return buf


def light_burst(rng):
    buf = zeros(1.5)
    place(buf, burst(rng, 0.12, 300, 12000, 0.07), 0.005, 1.0)
    place(buf, thump(rng, 150, 0.2, 0.09), 0.005, 0.5)
    for _ in range(55):
        place(buf, modal(rng, rng.uniform(2200, 7500), 0.2, "glass", rng.uniform(0.05, 0.2), 0.9),
              0.02 + rng.gamma(1.4, 0.14), rng.uniform(0.03, 0.3))
    return reverb(rng, buf, 0.9, 0.18, tail=False)


def power_on(rng):
    buf = zeros(3.6)
    latch(rng, buf, 0.02, 1.2, 600)
    n = samples(3.0)
    f = curve(n, [(0, 22), (0.55, 108), (1, 120)])
    ph = freq_phase(f)
    motor = sum(np.sin(ph * k) / k for k in (1, 2, 3, 5, 8))
    place(buf, motor * curve(n, [(0, 0), (0.5, 1), (0.8, 0.8), (1, 0)]), 0.2, 0.3)
    for at in (1.2, 1.7, 2.0):
        click(rng, buf, at, 1900, 0.4, "metal")
    return reverb(rng, buf, 1.4, 0.2, tail=False)


def power_off(rng):
    buf = zeros(3.6)
    place(buf, thump(rng, 65, 0.7, 0.35), 0.05, 0.9)
    latch(rng, buf, 0.05, 1.0, 500)
    n = samples(3.0)
    ph = freq_phase(curve(n, [(0, 120), (0.4, 62), (1, 14)]))
    motor = sum(np.sin(ph * k) / k for k in (1, 2, 3, 5))
    place(buf, motor * curve(n, [(0, 1), (0.6, 0.5), (1, 0)]), 0.12, 0.35)
    return reverb(rng, buf, 1.8, 0.24, tail=False)


def pa_speaker(rng):
    """Alto-falante de repartição: três notas de aviso e o chiado da linha aberta."""
    buf = zeros(3.0)
    for i, note in enumerate((72, 67, 76)):
        place(buf, modal(rng, midi_hz(note), 1.4, "bell", 1.0, 0.2, 0.001), 0.1 + i * 0.42, 0.5)
    place(buf, fade(band(white(rng, samples(2.8)), 400, 4000), 0.02, 0.4), 0.0, 0.035)
    click(rng, buf, 2.75, 900, 0.3)
    return reverb(rng, saturate(band(buf, 350, 3400), 2.4), 1.2, 0.22, tail=False)


def siren(rng):
    buf = zeros(4.0)
    n = samples(3.9)
    f = curve(n, [(0, 220), (0.35, 640), (0.55, 660), (1, 260)])
    ph = freq_phase(f)
    x = np.tanh(2.5 * np.sin(ph)) + 0.5 * np.sin(ph * 2.01) + 0.25 * np.sin(ph * 3.02)
    place(buf, x * curve(n, [(0, 0), (0.15, 1), (0.8, 0.8), (1, 0)]), 0.0, 0.4)
    return reverb(rng, low(buf, 3500), 1.8, 0.28, tail=False)


def underground_thunder(rng):
    n = samples(4.0)
    x = shaped_noise(rng, n, 22, 130, 0.5) * curve(n, [(0, 0), (0.1, 1), (0.25, 0.45), (0.38, 0.85), (1, 0)])
    x += shaped_noise(rng, n, 120, 700, 0.5) * curve(n, [(0, 0), (0.09, 0.45), (0.3, 0.08), (1, 0)])
    for _ in range(60):
        place(x, modal(rng, rng.uniform(150, 900), 0.1, "wood", 0.5, 0.6), rng.beta(1.4, 3) * 3.5, rng.uniform(0.01, 0.12))
    return reverb(rng, saturate(x, 1.7), 2.0, 0.3, bright=1200, tail=False)


def far_door(rng):
    buf = zeros(2.0)
    place(buf, thump(rng, 72, 0.5, 0.22), 0.05, 1.0)
    place(buf, modal(rng, 120, 0.6, "wood", 1.6, 0.4), 0.05, 0.6)
    return reverb(rng, low(buf, 800), 2.2, 0.6, bright=900, tail=False)


def object_fall(rng):
    buf = zeros(1.8)
    for at, g in ((0.02, 1.0), (0.3, 0.55), (0.47, 0.35), (0.57, 0.2), (0.64, 0.12)):
        place(buf, modal(rng, rng.uniform(480, 560), 0.5, "tin", 0.45, 0.85), at, g * 0.7)
        place(buf, thump(rng, 130, 0.1, 0.05), at, g * 0.5)
    return reverb(rng, buf, 1.3, 0.28, tail=False)


def structure_creak(rng):
    buf = zeros(3.2)
    place(buf, low(squeak(rng, 1.7, 74, 0.22, 1.0), 1200), 0.05, 0.8)
    place(buf, low(squeak(rng, 1.0, 131, -0.3, 1.0), 1500), 1.5, 0.45)
    place(buf, modal(rng, 190, 0.4, "wood", 0.9, 0.6), 2.55, 0.35)
    return reverb(rng, buf, 1.8, 0.34, bright=1800, tail=False)


def vacancy_rise(rng):
    """Sobe uma faixa de Vacância: o ar sai da sala e um acorde sem chão aparece."""
    buf = zeros(3.8)
    n = samples(2.2)
    suck = sweep_filter(white(rng, n), curve(n, [(0, 200), (1, 3000)]), 1.4, "band") * np.linspace(0, 1, n) ** 3
    place(buf, suck, 0.0, 0.3)
    for hz in (55.0, 58.3, 116.5, 164.8):
        place(buf, sub(1.6, hz, hz * 0.97, [(0, 0), (0.05, 1), (1, 0)]), 2.15, 0.3)
    place(buf, modal(rng, 220, 1.6, "bell", 1.5, 0.4), 2.15, 0.25)
    return reverb(rng, buf, 1.6, 0.25, tail=False)


# ---------------------------------------------------------------- corpo
def heartbeat(rng):
    seconds, beats = 10.0, 12
    buf = zeros(seconds)
    for i in range(beats):
        at = i * seconds / beats
        place(buf, thump(rng, 56, 0.22, 0.12), at, 1.0, wrap=True)
        place(buf, thump(rng, 68, 0.18, 0.08), at + 0.27, 0.62, wrap=True)
    return fft_filter(buf, 25, 260)


def breathing(rng):
    seconds, cycles = 12.0, 3
    buf = zeros(seconds)
    for i in range(cycles):
        at = i * seconds / cycles
        place(buf, breathe(rng, 1.5, True, 1100), at + 0.1, 0.45, wrap=True)
        place(buf, breathe(rng, 1.8, False, 800), at + 1.9, 0.6, wrap=True)
    buf += shaped_noise(rng, len(buf), 200, 1500, 0.5) * 0.006
    return buf


def tired_breathing(rng):
    buf = zeros(3.6)
    at = 0.02
    for i in range(3):
        place(buf, breathe(rng, 0.5, True, 1500), at, 0.55 - 0.08 * i)
        place(buf, breathe(rng, 0.62, False, 1050), at + 0.52, 0.75 - 0.12 * i)
        n = samples(0.3)
        catch = voice(rng, np.linspace(190, 160, n), "a", 1.2) * np.sin(np.linspace(0, np.pi, n)) ** 2
        place(buf, catch, at + 0.55, 0.08)
        at += 1.15
    return buf


def tinnitus(rng):
    n = samples(3.8)
    t = times(n)
    x = np.sin(2 * np.pi * 4210 * t) + 0.55 * np.sin(2 * np.pi * 4227 * t) + 0.15 * np.sin(2 * np.pi * 6650 * t)
    return x * curve(n, [(0, 0), (0.03, 1), (0.4, 0.55), (1, 0)])


def capture_hit(rng):
    buf = zeros(3.4)
    place(buf, thump(rng, 72, 1.2, 0.6, 0.6), 0.02, 1.0)
    place(buf, burst(rng, 0.25, 150, 6000, 0.12), 0.02, 0.55)
    for hz in (233.0, 247.0, 370.0):
        place(buf, modal(rng, hz, 2.8, "bell", 1.8, 0.5, 0.004), 0.03, 0.18)
    n = samples(2.6)
    place(buf, shaped_noise(rng, n, 200, 2000, 0.4) * curve(n, [(0, 0), (0.1, 1), (1, 0)]), 0.1, 0.1)
    place(buf, sub(3.2, 46, 31, [(0, 0), (0.04, 1), (1, 0)]), 0.05, 0.45)
    return saturate(reverb(rng, buf, 1.8, 0.24, tail=False), 1.7)


def shell_crack(rng):
    """Louça grossa partindo: estalo seco, lascas, e o oco respondendo por dentro."""
    buf = zeros(1.6)
    place(buf, burst(rng, 0.03, 900, 11000, 0.006), 0.01, 1.0)
    for i, hz in enumerate((612.0, 947.0, 1433.0, 2210.0)):
        place(buf, modal(rng, hz * rng.uniform(0.97, 1.03), 0.34, "bell", 0.09, 0.5, 0.001), 0.012 + 0.004 * i, 0.3 / (1 + 0.4 * i))
    place(buf, thump(rng, 150, 0.35, 0.4, 0.4), 0.015, 0.55)
    for _ in range(11):
        place(buf, burst(rng, 0.02, 2500, 12000, 0.005), rng.uniform(0.05, 0.6), rng.uniform(0.04, 0.2))
    return reverb(rng, buf, 0.9, 0.18, tail=False)


def shell_drop(rng):
    """Um membro oco no piso: bate, quica uma vez, rola um pouco."""
    buf = zeros(1.5)
    for at, level in ((0.01, 1.0), (0.24, 0.42), (0.36, 0.18)):
        place(buf, thump(rng, 210, 0.22, 0.35, 0.5), at, level * 0.7)
        for hz in (388.0, 655.0, 1010.0):
            place(buf, modal(rng, hz * rng.uniform(0.98, 1.02), 0.3, "bell", 0.07, 0.5, 0.001), at, level * 0.24)
        place(buf, burst(rng, 0.02, 800, 7000, 0.006), at, level * 0.5)
    return reverb(rng, buf, 0.9, 0.16, tail=False)


def rescue_ok(rng):
    buf = zeros(2.4)
    place(buf, breathe(rng, 0.7, True, 1200), 0.0, 0.3)
    for i, note in enumerate((69, 73, 76)):
        place(buf, modal(rng, midi_hz(note), 1.6, "bell", 1.0, 0.15, 0.001), 0.45 + i * 0.18, 0.32)
    return reverb(rng, buf, 1.3, 0.22, tail=False)


def absent(rng):
    """Ausente: o carimbo, o nome que some, um tom que não resolve."""
    buf = zeros(5.6)
    place(buf, thump(rng, 60, 1.0, 0.5), 0.1, 0.9)
    place(buf, modal(rng, 180, 0.4, "wood", 1.4, 0.7), 0.1, 0.5)
    for i, note in enumerate((64, 63, 57)):
        place(buf, modal(rng, midi_hz(note - 12), 3.4, "bell", 2.6, 0.2, 0.002), 0.9 + i * 0.75, 0.4)
    place(buf, sub(4.2, 55, 41, [(0, 0), (0.3, 1), (1, 0)]), 1.2, 0.35)
    return reverb(rng, buf, 2.4, 0.34, tail=False)


SOUNDS = {
    "surdina_abafa": surdina_smother, "surdina_inspira": surdina_inhale, "surdina_ergue": surdina_lift,
    "surdina_solta": surdina_release, "surdina_morte": surdina_death,
    "plantonista_rodinha_loop": plantonista_wheel, "plantonista_chaves": plantonista_keys,
    "plantonista_anota": plantonista_note, "plantonista_investe": plantonista_charge,
    "plantonista_lencol": plantonista_sheet, "plantonista_correia": plantonista_strap,
    "plantonista_alta": plantonista_discharge,
    "observado_zumbido_loop": observado_hum, "observado_obturador": observado_shutter,
    "observado_investida": observado_rush, "observado_revela": observado_reveal, "observado_papel": observado_paper,
    "observado_queima": observado_burn,
    "arquivista_tecla": arquivista_key, "arquivista_plim": arquivista_ding, "arquivista_gaveta": arquivista_drawer,
    "arquivista_folheia_loop": arquivista_riffle, "arquivista_batidas_loop": arquivista_knocks,
    "arquivista_arquiva": arquivista_file_away,
    "acompanhante_passo": acompanhante_step, "acompanhante_mao": acompanhante_hand,
    "acompanhante_aperta": acompanhante_grip, "acompanhante_cantiga_loop": acompanhante_lullaby,
    "acompanhante_solta": acompanhante_release, "acompanhante_leva": acompanhante_lead,
    "inquilino_arrasta": inquilino_drag, "inquilino_estalo": inquilino_crack, "inquilino_braco": inquilino_arm,
    "inquilino_muda": inquilino_move, "inquilino_po": inquilino_dust, "inquilino_devolve": inquilino_return,
    "luz_apaga": lights_off, "luz_liga": lights_on, "luz_estoura": light_burst, "energia_volta": power_on,
    "energia_cai": power_off, "alto_falante": pa_speaker, "sirene": siren, "trovao_subterraneo": underground_thunder,
    "porta_longe": far_door, "objeto_cai": object_fall, "estrutura_range": structure_creak,
    "vacancia_sobe": vacancy_rise,
    "coracao_loop": heartbeat, "respiracao_loop": breathing, "respiracao_cansada": tired_breathing,
    "zumbido_ouvido": tinnitus, "captura_golpe": capture_hit, "casca_quebra": shell_crack, "casca_cai": shell_drop, "resgate_ok": rescue_ok, "ausente": absent,
}
