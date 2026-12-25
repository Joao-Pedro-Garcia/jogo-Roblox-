"""Blocos de síntese usados por todos os sons do jogo.

Regra para loops: tudo é construído de forma circular (filtros no domínio da
frequência, eventos que dão a volta no fim do buffer, reverberação circular e
moduladores com número inteiro de ciclos). Assim a emenda não existe: a última
amostra continua naturalmente na primeira.
"""
from __future__ import annotations

import numpy as np
from scipy import signal

SR = 44100
TAU = 2 * np.pi


def samples(seconds: float) -> int:
    return int(round(seconds * SR))


def times(n: int) -> np.ndarray:
    return np.arange(n) / SR


def zeros(seconds: float) -> np.ndarray:
    return np.zeros(samples(seconds))


def normalize(x: np.ndarray, peak: float = 1.0) -> np.ndarray:
    top = np.max(np.abs(x))
    return x if top < 1e-12 else x * (peak / top)


# ---------------------------------------------------------------- ruído e filtros
def white(rng: np.random.Generator, n: int) -> np.ndarray:
    return rng.standard_normal(n)


def shaped_noise(rng, n: int, lo: float, hi: float, tilt: float = 0.0, order: int = 4) -> np.ndarray:
    """Ruído periódico (circular por construção) limitado a [lo, hi]. tilt: 0 branco, 0.5 rosa, 1 marrom."""
    x = fft_filter(white(rng, n), lo, hi, order)
    if tilt:
        spec = np.fft.rfft(x)
        f = np.fft.rfftfreq(n, 1 / SR)
        spec *= np.maximum(f, 20.0) ** (-tilt)
        x = np.fft.irfft(spec, n)
    return normalize(x)


def fft_filter(x: np.ndarray, lo: float = 0.0, hi: float = SR / 2, order: int = 4) -> np.ndarray:
    """Passa-faixa de fase zero e circular (bom para loops)."""
    n = len(x)
    spec = np.fft.rfft(x)
    f = np.fft.rfftfreq(n, 1 / SR)
    gain = np.ones_like(f)
    if lo > 0:
        r = (f / lo) ** (2 * order)
        gain *= np.sqrt(r / (1 + r))
    if hi < SR / 2:
        gain *= 1 / np.sqrt(1 + (f / hi) ** (2 * order))
    return np.fft.irfft(spec * gain, n)


def band(x, lo, hi, order=2):
    """Passa-faixa causal, para one-shots (preserva o ataque)."""
    sos = signal.butter(order, [max(lo, 10), min(hi, SR / 2 - 100)], "bandpass", fs=SR, output="sos")
    return signal.sosfilt(sos, x)


def low(x, hz, order=2):
    return signal.sosfilt(signal.butter(order, min(hz, SR / 2 - 100), "lowpass", fs=SR, output="sos"), x)


def high(x, hz, order=2):
    return signal.sosfilt(signal.butter(order, max(hz, 10), "highpass", fs=SR, output="sos"), x)


def resonate(x, hz, q):
    b, a = signal.iirpeak(min(hz, SR / 2 - 200), q, fs=SR)
    return signal.lfilter(b, a, x)


def sweep_filter(x, hz_curve: np.ndarray, q: float = 2.0, mode: str = "low") -> np.ndarray:
    """Filtro de estado variável com corte que muda no tempo (a base de sopros e 'abafar')."""
    out = np.empty_like(x)
    ic1 = ic2 = 0.0
    k = 1.0 / q
    g_curve = np.tan(np.pi * np.clip(hz_curve, 20, SR * 0.45) / SR)
    pick = {"low": 0, "band": 1, "high": 2}[mode]
    for i, (v0, g) in enumerate(zip(x.tolist(), g_curve.tolist())):
        a1 = 1.0 / (1.0 + g * (g + k))
        v1 = a1 * ic1 + g * a1 * (v0 - ic2)
        v2 = ic2 + g * v1
        ic1 = 2 * v1 - ic1
        ic2 = 2 * v2 - ic2
        out[i] = v2 if pick == 0 else v1 if pick == 1 else v0 - k * v1 - v2
    return out


# ---------------------------------------------------------------- envelopes e modulação
def curve(n: int, points) -> np.ndarray:
    """Envelope por pontos [(fração 0..1, valor), ...]."""
    xs, ys = zip(*points)
    return np.interp(np.linspace(0, 1, n), xs, ys)


def decay(n: int, t60: float, attack: float = 0.001) -> np.ndarray:
    t = times(n)
    env = np.exp(-6.91 * t / max(t60, 1e-3))
    a = samples(attack)
    if a > 1:
        env[:a] *= np.linspace(0, 1, a)[: len(env[:a])]
    return env


def fade(x: np.ndarray, fade_in: float = 0.003, fade_out: float = 0.02) -> np.ndarray:
    y = x.copy()
    a, b = min(samples(fade_in), len(y)), min(samples(fade_out), len(y))
    shape = (-1,) + (1,) * (y.ndim - 1)
    if a:
        y[:a] *= (np.sin(np.linspace(0, np.pi / 2, a)) ** 2).reshape(shape)
    if b:
        y[-b:] *= (np.cos(np.linspace(0, np.pi / 2, b)) ** 2).reshape(shape)
    return y


def lfo(rng, n: int, cycles: int, harmonics: int = 3) -> np.ndarray:
    """Modulador aleatório suave em [-1, 1], periódico no comprimento do buffer."""
    phase = np.linspace(0, TAU, n, endpoint=False)
    out = np.zeros(n)
    for h in range(1, harmonics + 1):
        out += np.sin(phase * cycles * h + rng.uniform(0, TAU)) * rng.uniform(0.4, 1.0) / h
    return normalize(out)


def drift(rng, x: np.ndarray, depth: float = 0.004, cycles: int = 3) -> np.ndarray:
    """Instabilidade de fita: a leitura acelera e atrasa. Circular, então serve para loops."""
    n = len(x)
    offset = lfo(rng, n, cycles) * depth * n / (TAU * max(cycles, 1))
    idx = np.arange(n) + offset
    return np.interp(idx, np.arange(n), x, period=n)


def saturate(x: np.ndarray, drive: float = 1.6) -> np.ndarray:
    """Saturação de fita (assimetria leve), mantendo o nível de pico."""
    top = np.max(np.abs(x)) + 1e-12
    y = np.tanh(drive * x / top + 0.08) - np.tanh(0.08)
    return normalize(y, top)


def freq_phase(hz: np.ndarray) -> np.ndarray:
    return TAU * np.cumsum(hz) / SR


def loop_hz(hz: float, n: int) -> float:
    """Ajusta a frequência para caber um número inteiro de ciclos no loop."""
    return max(1, round(hz * n / SR)) * SR / n


def tone(hz: float, n: int, harmonics=(1.0,), phase: float = 0.0) -> np.ndarray:
    t = times(n)
    return sum(a * np.sin(TAU * hz * (i + 1) * t + phase * (i + 1)) for i, a in enumerate(harmonics) if hz * (i + 1) < SR / 2)


# ---------------------------------------------------------------- síntese modal
# Razões de frequência medidas/teóricas de cada material: (razões, t60 relativo do modo mais grave)
MATERIALS = {
    "metal": ([1.0, 2.76, 5.40, 8.93, 13.34, 18.64], 1.0),
    "bell": ([1.0, 2.0, 2.4, 3.0, 4.5, 5.33, 6.7], 1.6),
    "wood": ([1.0, 2.57, 4.69, 7.0, 9.8], 0.14),
    "porcelain": ([1.0, 2.32, 4.25, 6.63, 9.38], 0.55),
    "glass": ([1.0, 2.32, 4.25, 6.63, 9.38, 12.2], 0.8),
    "plastic": ([1.0, 1.9, 3.1, 4.8], 0.07),
    "tin": ([1.0, 1.47, 2.09, 2.56, 3.39, 4.08, 5.1], 0.35),
}


def modal(rng, hz: float, seconds: float, material: str = "metal", t60: float = 0.6,
          hardness: float = 0.7, detune: float = 0.012) -> np.ndarray:
    """Corpo ressonante excitado por um impacto. hardness 0..1 controla o brilho do golpe."""
    ratios, rel = MATERIALS[material]
    n = samples(seconds)
    t = times(n)
    out = np.zeros(n)
    for i, r in enumerate(ratios):
        f = hz * r * (1 + rng.uniform(-detune, detune))
        if f >= SR / 2 - 500:
            continue
        amp = (0.35 + 0.65 * hardness) ** i * rng.uniform(0.6, 1.0)
        mode_t60 = t60 * rel / (1 + 0.45 * i)
        out += amp * np.sin(TAU * f * t + rng.uniform(0, 0.6)) * np.exp(-6.91 * t / mode_t60)
    # ruído curtíssimo do contato
    click_n = min(n, samples(0.012))
    click = band(white(rng, click_n), 600 + 2000 * hardness, 4000 + 10000 * hardness) * decay(click_n, 0.008)
    out[:click_n] += click * 0.8 * hardness
    out[: samples(0.0007)] *= np.linspace(0, 1, samples(0.0007))
    return normalize(out)


def burst(rng, seconds: float, lo: float, hi: float, t60: float | None = None, attack: float = 0.002) -> np.ndarray:
    n = samples(seconds)
    return normalize(band(white(rng, n), lo, hi) * decay(n, t60 or seconds, attack))


def thump(rng, hz: float, seconds: float, t60: float, drop: float = 0.5) -> np.ndarray:
    """Impacto grave: senoide cuja frequência cai, mais um sopro de ar."""
    n = samples(seconds)
    f = hz * (1 - drop * (1 - decay(n, t60 * 0.6)))
    body = np.sin(freq_phase(f)) * decay(n, t60, 0.004)
    return normalize(body + 0.25 * burst(rng, seconds, 30, hz * 5, t60 * 0.5))


def squeak(rng, seconds: float, hz: float, glide: float = 0.15, rough: float = 0.3) -> np.ndarray:
    """Atrito 'prende e solta' (rodinha, couro, dobradiça): serra instável em ressonâncias."""
    n = samples(seconds)
    jitter = fft_filter(white(rng, n), 0, 60)
    jitter /= np.max(np.abs(jitter)) + 1e-9
    f = hz * (1 + glide * np.sin(np.linspace(0, np.pi, n)) + 0.05 * rough * jitter)
    ph = freq_phase(f)
    src = sum(np.sin(ph * k) / k for k in range(1, 7))
    src *= 1 + rough * jitter
    env = np.sin(np.linspace(0, np.pi, n)) ** 1.5
    return normalize((resonate(src, hz * 2.1, 6) * 2 + resonate(src, hz * 3.4, 8) + 0.4 * src) * env)


def scrape(rng, seconds: float, lo: float, hi: float, grain_hz: float = 45.0) -> np.ndarray:
    """Arrasto: ruído picotado por microtravamentos."""
    n = samples(seconds)
    stick = np.zeros(n)
    pos = 0
    while pos < n:
        length = max(8, int(SR / grain_hz * rng.uniform(0.4, 1.8)))
        seg = min(length, n - pos)
        stick[pos : pos + seg] = decay(seg, length / SR * rng.uniform(0.6, 1.4), 0.002) * rng.uniform(0.3, 1.0)
        pos += seg
    return normalize(band(white(rng, n), lo, hi) * stick)


# ---------------------------------------------------------------- voz sem palavras
VOWELS = {
    "a": (750, 1200, 2600), "o": (450, 800, 2500), "u": (330, 700, 2400),
    "e": (500, 1750, 2500), "i": (300, 2200, 2900), "m": (260, 1000, 2200),
}


def voice(rng, hz_curve: np.ndarray, vowels: str, breath: float = 0.15, vibrato: float = 0.012) -> np.ndarray:
    """Fonte glotal com tremor passando por formantes; troca de vogal ao longo do som."""
    n = len(hz_curve)
    t = times(n)
    jitter = fft_filter(white(rng, n), 0, 25)
    jitter /= np.max(np.abs(jitter)) + 1e-9
    f = hz_curve * (1 + vibrato * np.sin(TAU * 4.7 * t + rng.uniform(0, TAU)) + 0.008 * jitter)
    ph = freq_phase(f)
    src = sum(np.sin(ph * k) / k**1.4 for k in range(1, 18))
    src = src + breath * 4 * high(white(rng, n), 900) * (0.6 + 0.4 * np.sin(ph))
    out = np.zeros(n)
    weights = [curve(n, [(j / max(len(vowels) - 1, 1), 1.0 if j == i else 0.0) for j in range(len(vowels))])
               if len(vowels) > 1 else np.ones(n) for i in range(len(vowels))]
    for vowel, w in zip(vowels, weights):
        part = sum(resonate(src, fm, q) * g for fm, q, g in zip(VOWELS[vowel], (5, 9, 12), (1.0, 0.55, 0.22)))
        out += part * w
    return normalize(out)


def breathe(rng, seconds: float, inhale: bool, hz: float = 900) -> np.ndarray:
    n = samples(seconds)
    cut = curve(n, [(0, hz * 0.6), (1, hz * 1.7)] if inhale else [(0, hz * 1.3), (1, hz * 0.55)])
    x = sweep_filter(white(rng, n), cut, 1.6, "band")
    env = curve(n, [(0, 0), (0.55, 1), (0.92, 0.8), (1, 0)] if inhale else [(0, 0), (0.15, 1), (1, 0)])
    return normalize(x * env)


# ---------------------------------------------------------------- montagem e espaço
def place(buf: np.ndarray, snd: np.ndarray, at: float, gain: float = 1.0, wrap: bool = False, pan: float = 0.0):
    """Soma snd em buf no instante `at`. wrap=True dá a volta (loops). pan -1..1 em buffers estéreo."""
    n = len(buf)
    start = samples(at)
    if buf.ndim == 2 and snd.ndim == 1:
        angle = (np.clip(pan, -1, 1) + 1) * np.pi / 4
        snd = np.stack([snd * np.cos(angle), snd * np.sin(angle)], axis=1) * np.sqrt(2)
    if wrap:
        idx = (start + np.arange(len(snd))) % n
        np.add.at(buf, idx, snd * gain)
    elif start < n:
        m = min(len(snd), n - start)
        buf[start : start + m] += snd[:m] * gain
    return buf


def impulse(rng, t60: float, bright: float = 4000, pre: float = 0.008) -> np.ndarray:
    """Resposta de sala sintética: primeiras reflexões + cauda de ruído que escurece."""
    n = samples(t60)
    t = times(n)
    tail = white(rng, n) * np.exp(-6.91 * t / t60)
    dark = low(tail, bright * 0.35)
    mix = np.exp(-t / (t60 * 0.25))
    ir = low(tail, bright) * mix + dark * (1 - mix)
    ir[: samples(pre)] = 0
    for _ in range(9):
        k = samples(rng.uniform(pre, pre + 0.05))
        if k < n:
            ir[k] += rng.choice([-1, 1]) * rng.uniform(1.5, 4.0)
    return ir / np.sqrt(np.sum(ir**2) + 1e-12)


def reverb(rng, x: np.ndarray, t60: float, wet: float, bright: float = 4000,
           wrap: bool = False, tail: bool = True) -> np.ndarray:
    """Convolução com IR sintética. wrap=True: circular (loops). Entrada mono ou estéreo."""
    if x.ndim == 2:
        return np.stack([reverb(rng, x[:, c], t60, wet, bright, wrap, tail) for c in range(2)], axis=1)
    ir = impulse(rng, t60, bright)
    n = len(x)
    if wrap:
        folded = np.zeros(n)
        for i in range(0, len(ir), n):
            seg = ir[i : i + n]
            folded[: len(seg)] += seg
        wetsig = np.fft.irfft(np.fft.rfft(x) * np.fft.rfft(folded), n)
        dry = x
    else:
        wetsig = signal.fftconvolve(x, ir)
        if not tail:
            wetsig = wetsig[:n]
        dry = np.pad(x, (0, len(wetsig) - n))
    return dry * (1 - wet * 0.5) + wetsig * wet


def widen(rng, mono: np.ndarray, amount: float = 0.5) -> np.ndarray:
    """Estéreo a partir de mono por atraso de fase aleatória nos agudos (circular)."""
    n = len(mono)
    spec = np.fft.rfft(mono)
    f = np.fft.rfftfreq(n, 1 / SR)
    smooth = fft_filter(white(rng, len(f)), 0, 600)
    smooth /= np.std(smooth) + 1e-9
    side = np.fft.irfft(spec * np.exp(1j * smooth * np.clip(f / 800, 0, 1)), n)
    left = mono * (1 - amount / 2) + side * amount / 2
    right = mono * (1 - amount / 2) - side * amount / 2
    return np.stack([left, right], axis=1)
