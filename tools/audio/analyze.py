#!/usr/bin/env python3
"""Valida assets/audio por análise e desenha espectrogramas.

Uso: python3 tools/audio/analyze.py                 # valida tudo (sai com 1 se houver problema)
     python3 tools/audio/analyze.py --table         # imprime a medida de cada arquivo
     python3 tools/audio/analyze.py --png DIR nome... # espectrogramas
"""
from __future__ import annotations

import argparse
import re
import sys
from multiprocessing import Pool
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw
from scipy import signal

sys.path.insert(0, str(Path(__file__).parent))
from dsp import SR  # noqa: E402
from generate import OUT, ROOT, decode, is_loop, kind, loudness  # noqa: E402

MAX_TOTAL = 25 * 1024 * 1024
DEATHS = {"surdina_ergue", "surdina_morte", "plantonista_alta", "observado_revela", "observado_queima",
          "arquivista_arquiva", "acompanhante_leva", "inquilino_muda", "captura_golpe", "ausente"}


def expected_files() -> list[str]:
    """Lê os nomes direto de Sounds.luau, que é o contrato."""
    text = (ROOT / "src/shared/Config/Sounds.luau").read_text(encoding="utf-8")
    block = text[text.index("Sounds.Names = {") : text.index("-- fim dos nomes")]
    groups = re.findall(r"(\w+) = \{(.*?)\}", block[block.index("{") + 1 :], re.S)
    names = []
    for group, body in groups:
        for name in re.findall(r'"([^"]+)"', body):
            names += [f"{name}_{v}" for v in range(1, 5)] if group == "steps" else [name]
    return names


def channels_of(path: Path) -> int:
    head = path.read_bytes()[:200]
    at = head.index(b"\x01vorbis")
    return head[at + 11]


def measure(path: Path) -> dict:
    name = path.stem
    channels = channels_of(path)
    x = decode(path, channels)
    mono = x if channels == 1 else x.mean(axis=1)
    spec = np.abs(np.fft.rfft(mono))
    freqs = np.fft.rfftfreq(len(mono), 1 / SR)
    win = int(0.1 * SR)
    frames = [np.sqrt(np.mean(mono[i : i + win] ** 2)) for i in range(0, max(len(mono) - win, 1), win)]
    row = {
        "name": name, "channels": channels, "seconds": len(mono) / SR, "peak": 20 * np.log10(np.max(np.abs(x)) + 1e-12),
        "dc": float(np.max(np.abs(np.mean(x, axis=0)))), "loud": loudness(x),
        "centroid": float(np.sum(freqs * spec) / (np.sum(spec) + 1e-12)),
        "quiet": float(np.mean(np.array(frames) < 10 ** (-66 / 20))), "bytes": path.stat().st_size,
        "clipped": int(np.sum(np.abs(x) > 0.985)), "seam": None, "level_step": None,
    }
    if is_loop(name):
        both = x if channels == 2 else x[:, None]
        diffs = np.abs(np.diff(both, axis=0))
        typical = np.percentile(diffs, 99.5, axis=0) + 1e-5
        row["seam"] = float(np.max(np.abs(both[0] - both[-1]) / typical))
        edge = int(0.25 * SR)
        rms = lambda a: np.sqrt(np.mean(a**2)) + 1e-9
        row["level_step"] = float(abs(20 * np.log10(rms(mono[:edge]) / rms(mono[-edge:]))))
    return row


def problems(row: dict) -> list[str]:
    name, out = row["name"], []
    seconds = row["seconds"]
    if row["peak"] > -2.8 or row["clipped"]:
        out.append(f"pico {row['peak']:.2f} dBFS")
    if row["peak"] < -30 and name != "amb_vao":
        out.append(f"baixo demais ({row['peak']:.1f} dBFS)")
    if row["dc"] > 0.003:
        out.append(f"DC {row['dc']:.4f}")
    # relógio é silêncio entre os tiques por natureza
    if row["quiet"] > 0.6 and name != "relogio_tique_loop" and kind(name) in ("ambience", "loop", "music"):
        out.append(f"silêncio em {row['quiet']:.0%} do tempo")
    stereo = kind(name) in ("ambience", "music")
    if row["channels"] != (2 if stereo else 1):
        out.append(f"{row['channels']} canais")
    if kind(name) == "music":
        if not 20 <= seconds <= 40:
            out.append(f"música com {seconds:.1f} s")
    elif is_loop(name):
        if not 7.9 <= seconds <= 20.05:
            out.append(f"loop com {seconds:.1f} s")
    elif name in DEATHS:
        if not 3 <= seconds <= 6:
            out.append(f"captura/morte com {seconds:.2f} s")
    elif not 0.09 <= seconds <= 4.05:
        out.append(f"one-shot com {seconds:.2f} s")
    # salto na emenda comparado aos saltos normais do próprio som
    if row["seam"] is not None and row["seam"] > 2.0:
        out.append(f"emenda com salto {row['seam']:.1f}x")
    return out


def spectrogram(path: Path, out: Path) -> None:
    x = decode(path, channels_of(path))
    mono = x if x.ndim == 1 else x.mean(axis=1)
    if is_loop(path.stem):  # mostra a emenda no meio da imagem
        mono = np.roll(mono, len(mono) // 2)
    nper = 2048 if len(mono) > SR else 512
    f, _, z = signal.stft(mono, SR, nperseg=nper, noverlap=nper * 3 // 4)
    db = 20 * np.log10(np.abs(z) + 1e-7)
    width, height = 900, 300
    # eixo de frequência logarítmico, 30 Hz a 20 kHz
    rows = np.geomspace(30, 20000, height)[::-1]
    grid = np.stack([np.interp(rows, f, db[:, i]) for i in range(db.shape[1])], axis=1)
    level = np.clip((grid - (db.max() - 75)) / 75, 0, 1)
    rgb = np.stack([np.clip(level * 2, 0, 1), np.clip(level * 2 - 0.6, 0, 1), np.clip(0.5 * np.sin(level * np.pi) + level**4, 0, 1)], axis=2)
    img = Image.fromarray((rgb * 255).astype(np.uint8)).resize((width, height))
    canvas = Image.new("RGB", (width, height + 90), (20, 20, 20))
    canvas.paste(img, (0, 20))
    draw = ImageDraw.Draw(canvas)
    seam = "  (emenda no centro)" if is_loop(path.stem) else ""
    draw.text((4, 4), f"{path.stem}  {len(mono) / SR:.2f}s{seam}", fill=(255, 255, 255))
    for hz in (100, 1000, 10000):
        y = 20 + int(np.argmin(np.abs(rows - hz)))
        draw.line([(0, y), (8, y)], fill=(255, 255, 255))
        draw.text((10, y - 5), f"{hz} Hz", fill=(200, 200, 200))
    step = max(len(mono) // width, 1)
    for i in range(min(width, len(mono) // step)):
        seg = mono[i * step : (i + 1) * step]
        draw.line([(i, height + 55 - int(seg.max() * 33)), (i, height + 55 - int(seg.min() * 33))], fill=(120, 200, 140))
    canvas.save(out)


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--table", action="store_true")
    parser.add_argument("--png", metavar="DIR")
    parser.add_argument("names", nargs="*")
    args = parser.parse_args()
    if args.png:
        folder = Path(args.png)
        folder.mkdir(parents=True, exist_ok=True)
        for name in args.names:
            spectrogram(OUT / f"{name}.ogg", folder / f"{name}.png")
        return
    files = sorted(OUT.glob("*.ogg"))
    with Pool(3) as pool:
        rows = pool.map(measure, files)
    expected = set(expected_files())
    found = {r["name"] for r in rows}
    failures = [f"{n}: falta o arquivo" for n in sorted(expected - found)]
    failures += [f"{n}: arquivo sem nome no contrato" for n in sorted(found - expected)]
    for row in rows:
        failures += [f"{row['name']}: {p}" for p in problems(row)]
        if args.table:
            seam = "" if row["seam"] is None else f" emenda {row['seam']:.2f}x nível {row['level_step']:.1f} dB"
            print(f"{row['name']:28s} {row['channels']}ch {row['seconds']:6.2f}s pico {row['peak']:6.1f} "
                  f"son {row['loud']:6.1f} centro {row['centroid']:6.0f} Hz{seam}")
    total = sum(r["bytes"] for r in rows)
    if total > MAX_TOTAL:
        failures.append(f"total {total / 1e6:.1f} MB passa de 25 MB")
    loops = [r for r in rows if r["seam"] is not None]
    print(f"{len(rows)} arquivos, {total / 1e6:.2f} MB, pico máximo {max(r['peak'] for r in rows):.2f} dBFS, "
          f"DC máximo {max(r['dc'] for r in rows):.5f}, {len(loops)} loops (pior emenda {max(r['seam'] for r in loops):.2f}x)")
    for group in ("ambience", "loop", "step", "foley", "ui", "creature", "event", "body", "music"):
        values = [r["loud"] for r in rows if kind(r["name"]) == group]
        if values:
            print(f"  {group:9s} n={len(values):3d} sonoridade mediana {np.median(values):6.1f} dB "
                  f"(de {min(values):6.1f} a {max(values):6.1f})")
    for failure in failures:
        print("FALHA", failure)
    sys.exit(1 if failures else 0)


if __name__ == "__main__":
    main()
