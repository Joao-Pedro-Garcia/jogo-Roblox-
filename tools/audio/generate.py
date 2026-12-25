#!/usr/bin/env python3
"""Gera assets/audio/*.ogg.  Uso: python3 tools/audio/generate.py [filtro ...] [--jobs N]

Cada som tem uma semente derivada do próprio nome: gerar de novo dá o mesmo resultado.
"""
from __future__ import annotations

import argparse
import subprocess
import sys
import zlib
from multiprocessing import Pool
from pathlib import Path

import numpy as np
from scipy import signal

sys.path.insert(0, str(Path(__file__).parent))
import ambience  # noqa: E402
import creatures  # noqa: E402
import foley  # noqa: E402
from dsp import SR, fade, fft_filter  # noqa: E402

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / "assets" / "audio"
SOUNDS = {**foley.SOUNDS, **creatures.SOUNDS, **ambience.SOUNDS}
PEAK_DB = -3.0
MUSIC_LOOPS = {"mus_menu_loop", "mus_tensao_loop", "mus_extracao_loop"}
# Sonoridade alvo (dB, ponderação K) por grupo. O pico nunca passa de PEAK_DB.
TARGETS = {"ambience": -27.0, "loop": -23.0, "step": -24.0, "foley": -19.0, "ui": -22.0,
           "creature": -18.0, "event": -18.0, "body": -20.0, "music": -21.0}
# Exceções propositais: estes precisam ser discretos.
TRIM = {"amb_vao": -11.0, "zumbido_ouvido": -6.0, "arquivista_folheia_loop": -3.0, "acompanhante_passo": -5.0,
        "inquilino_po": -6.0, "ui_toque": -4.0, "vacuometro_tique": -3.0, "acompanhante_cantiga_loop": -3.0}
UI = {"ui_toque", "ui_confirma", "ui_nega", "ui_papel", "ui_carimbo", "ui_tecla", "ui_aviso"}


def is_loop(name: str) -> bool:
    return name.startswith("amb_") or name.endswith("_loop") or name in MUSIC_LOOPS or name in (
        "lampada_zumbido", "radio_chiado")


def kind(name: str) -> str:
    if name.startswith("amb_"):
        return "ambience"
    if name.startswith("mus_"):
        return "music"
    if name.startswith("passo_"):
        return "step"
    if name in UI:
        return "ui"
    if name in ambience.SOUNDS:
        return "loop"
    if name in foley.SOUNDS:
        return "foley"
    if name in ("coracao_loop", "respiracao_loop", "respiracao_cansada", "zumbido_ouvido", "resgate_ok"):
        return "body"
    if name.split("_")[0] in ("surdina", "plantonista", "observado", "arquivista", "acompanhante", "inquilino",
                             "captura", "ausente"):
        return "creature"
    return "event"


def k_weight(x: np.ndarray) -> np.ndarray:
    """Filtro de ponderação K (ITU-R BS.1770): aproxima a sensação de volume."""
    shelf_b, shelf_a = [1.53512485958697, -2.69169618940638, 1.19839281085285], [1.0, -1.69065929318241, 0.73248077421585]
    y = signal.lfilter(shelf_b, shelf_a, x, axis=0)
    return signal.lfilter([1.0, -2.0, 1.0], [1.0, -1.99004745483398, 0.99007225036621], y, axis=0)


def loudness(x: np.ndarray) -> float:
    """Trecho mais alto de 400 ms: serve tanto para um clique quanto para uma cama contínua."""
    power = k_weight(x) ** 2
    if power.ndim == 2:
        power = power.mean(axis=1)
    win = int(0.4 * SR)
    if len(power) <= win:
        value = power.sum() / win
    else:
        total = np.concatenate([[0.0], np.cumsum(power)])
        value = np.max(total[win:] - total[:-win]) / win
    return 10 * np.log10(value + 1e-15)


def soft_limit(x: np.ndarray, ceiling: float) -> np.ndarray:
    knee = ceiling * 0.7
    mag = np.abs(x)
    over = mag > knee
    y = x.copy()
    y[over] = np.sign(x[over]) * (knee + (ceiling - knee) * np.tanh((mag[over] - knee) / (ceiling - knee)))
    return y


def remove_dc(x: np.ndarray, loop: bool) -> np.ndarray:
    if x.ndim == 2:
        return np.stack([remove_dc(x[:, c], loop) for c in range(2)], axis=1)
    if loop:
        return fft_filter(x, 18.0, SR / 2, 3)
    y = signal.sosfilt(signal.butter(2, 18, "highpass", fs=SR, output="sos"), x)
    return y - y.mean()


def trim_tail(x: np.ndarray) -> np.ndarray:
    """Corta o rabo inaudível (abaixo de -55 dB do pico) para não gastar espaço nem voz de reprodução."""
    mag = np.abs(x).max(axis=1) if x.ndim == 2 else np.abs(x)
    above = np.nonzero(mag > mag.max() * 10 ** (-55 / 20))[0]
    end = min(len(x), above[-1] + int(0.03 * SR)) if len(above) else len(x)
    return x[: max(end, int(0.1 * SR))]


def master(name: str, x: np.ndarray) -> np.ndarray:
    loop = is_loop(name)
    x = remove_dc(x, loop)
    x = x / (np.max(np.abs(x)) + 1e-12)
    if not loop:
        x = trim_tail(x)
        x = fade(x, 0.001, min(0.04, len(x) / SR * 0.15))
    target = TARGETS[kind(name)] + TRIM.get(name, 0.0)
    ceiling = 10 ** (PEAK_DB / 20)
    gain = 10 ** ((target - loudness(x)) / 20)
    # o limitador absorve no máximo 6 dB de pico; além disso o som fica abaixo do alvo
    gain = min(gain, ceiling * 2.0 / (np.max(np.abs(x)) + 1e-12))
    return soft_limit(x * gain, ceiling)


def encode(x: np.ndarray, path: Path) -> None:
    channels = 1 if x.ndim == 1 else 2
    subprocess.run(
        ["ffmpeg", "-v", "error", "-y", "-f", "f32le", "-ar", str(SR), "-ac", str(channels), "-i", "pipe:0",
         "-c:a", "libvorbis", "-q:a", "3", "-map_metadata", "-1", "-fflags", "+bitexact", "-flags:a", "+bitexact",
         str(path)], input=np.ascontiguousarray(x, dtype=np.float32).tobytes(), check=True)


def decode(path: Path, channels: int) -> np.ndarray:
    raw = subprocess.run(["ffmpeg", "-v", "error", "-i", str(path), "-f", "f32le", "-ar", str(SR), "-ac",
                          str(channels), "pipe:1"], capture_output=True, check=True).stdout
    data = np.frombuffer(raw, dtype=np.float32)
    return data if channels == 1 else data.reshape(-1, channels)


def render(name: str) -> str:
    rng = np.random.default_rng(zlib.crc32(name.encode()))
    x = master(name, SOUNDS[name](rng))
    path = OUT / f"{name}.ogg"
    ceiling = 10 ** (PEAK_DB / 20)
    # o codec pode passar do pico original: confere o arquivo decodificado e compensa
    for _ in range(3):
        encode(x, path)
        peak = np.max(np.abs(decode(path, 1 if x.ndim == 1 else 2)))
        if peak <= ceiling * 1.012:
            break
        x = x * (ceiling / peak)
    return name


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("filters", nargs="*", help="gera só os nomes que contêm algum destes trechos")
    parser.add_argument("--jobs", type=int, default=2)
    args = parser.parse_args()
    OUT.mkdir(parents=True, exist_ok=True)
    names = [n for n in SOUNDS if not args.filters or any(f in n for f in args.filters)]
    with Pool(args.jobs) as pool:
        for _ in pool.imap_unordered(render, names):
            pass
    print(f"{len(names)} sons gerados em {OUT}")


if __name__ == "__main__":
    main()
