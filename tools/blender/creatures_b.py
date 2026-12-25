"""Formas de Arquivista, Acompanhante e Inquilino. Uma função por criatura: nome do segmento do rig -> Seg."""
import math

import numpy as np

from sdfkit import (F, Seg, angle, blotch, edges, euler, fbm, finger, folds, grime_low, limb, noise, sheet, sleeve, smooth, stitches, wood)

DARK = (14, 11, 11)
THREAD = (48, 34, 30)


def typed(s, R, c, w, h, seed, strength=0.8):
    """Linhas datilografadas: palavras de comprimento irregular, algumas tapadas."""

    def fn(P, N):
        q = (P - c) @ R
        row = (q[:, 1] + h) / 0.11
        line = np.floor(row)
        inside = (np.abs(row - line - 0.5) < 0.17) & (np.abs(q[:, 0]) < w * 0.42) & (np.abs(q[:, 1]) < h * 0.36)
        words = noise(np.stack([q[:, 0] * 1.0, line * 3.3, np.zeros_like(line)], 1).astype(F), 7.0, seed) > -0.25
        return strength * (inside & words), (40, 34, 36)

    s.paint(fn)
    s.paint(lambda P, N: (0.6 * (np.abs(((P - c) @ R)[:, 1] - h * 0.4) < 0.018), (168, 60, 52)))
    return s


def card(name_seed, col, at, size, rot, tris=90, holes=(), warp=0.05, corner=0.16):
    s = Seg(tris, col, h=0.024, k=0.02, seed=name_seed, hd=9)
    c, R = np.array(at, F), euler(rot).astype(F)

    def bend(q):
        q = q.copy()
        q[:, 2] += warp * (np.sin(q[:, 0] * 2.1 + name_seed) + 0.7 * np.sin(q[:, 1] * 3 + name_seed * 2)) + 0.12 * smooth(0.75, 1.25, np.abs(q[:, 0]) / size[0] * 1.1 + np.abs(q[:, 1]) / size[1])
        return q

    s.box(at, size, rot, r=0.02, warp=bend)
    if corner:
        m = 1 if name_seed % 2 else -1
        s.field(lambda P: -(((P - c) @ R) @ np.array((m * 0.7, 0.7, 0), F) - (size[0] / 2 + size[1] / 2 - corner) * 0.7), None, None, mode="cut", k=0.01)
    for x, y, r in holes:
        p = c + R @ np.array((x, y, 0))
        s.path([p - R @ np.array((0, 0, 0.4)), p + R @ np.array((0, 0, 0.4))], r, mode="cut", k=0.012, col=(60, 44, 32))
    typed(s, R, c, size[0], size[1], name_seed)
    s.paint(lambda P, N: (0.7 * smooth(0.3, 0.55, np.maximum(np.abs(((P - c) @ R)[:, 0]) / size[0], np.abs(((P - c) @ R)[:, 1]) / size[1]) + 0.1 * noise(P, 5, name_seed)), (142, 108, 66)))
    return s


def arquivista():
    walnut, dark_wood, brass = (124, 84, 52), (78, 52, 34), (176, 142, 76)
    cardcol, old, cloth, skin = (230, 218, 186), (206, 186, 142), (70, 76, 92), (176, 158, 132)
    out = {}
    s = Seg(330, walnut, h=0.055, k=0.02, seed=1, rough=0.5)
    s.box((0, 1.75, 0.15), (3.7, 3.5, 1.95), r=0.05)
    for col in (-0.9, 0.9):
        for row in range(3):  # vãos escuros: gaveta aberta mostra fundo
            s.box((col, 2.95 - row * 1.08, -0.62), (1.7, 0.96, 1.5), r=0.03, mode="cut", col=(24, 16, 12), k=0.01)
    for x in (-1.86, 1.86):
        for z0, z1 in ((-0.55, 0.1), (0.3, 0.95)):
            s.box((x, 1.8, (z0 + z1) / 2), (0.1, 2.7, z1 - z0), r=0.03, mode="cut", col=dark_wood, k=0.03)
    # a lateral do móvel cedeu de tanto guardar gente
    s.disp(lambda P: -0.09 * np.exp(-(((P[:, 1] - 1.4) / 0.8) ** 2)) * smooth(1.4, 1.85, np.abs(P[:, 0])) + 0.012 * noise(P * np.array([1, 0.1, 1], F), 9, 2))
    wood(s)
    edges(s, (164, 122, 82), 0.5)
    out["movel"] = s
    s = Seg(140, dark_wood, h=0.05, k=0.03, seed=2, rough=0.45)
    s.box((0, 3.58, 0.1), (4.0, 0.16, 2.4), r=0.05).box((0, 3.72, 0.1), (4.15, 0.12, 2.55), r=0.05)
    wood(s, axis=0)
    edges(s, (150, 108, 70), 0.6)
    out["tampo"] = s
    s = Seg(130, dark_wood, h=0.05, k=0.03, seed=3, rough=0.5)
    s.box((0, 0.12, 0.1), (3.9, 0.3, 2.3), r=0.05).box((0, 0.0, 0.1), (4.02, 0.12, 2.42), r=0.05)
    wood(s, axis=0)
    out["rodape"] = s
    # corcunda: um corpo de pano grudado nas costas do móvel, com coluna e costelas marcando
    s = Seg(420, cloth, h=0.06, k=0.16, seed=4)
    s.ball((0, 2.75, 1.0), (1.6, 1.25, 0.95)).ball((0, 1.75, 1.05), (1.2, 1.0, 0.7)).ball((-1.15, 3.1, 0.85), (0.6, 0.6, 0.6)).ball((1.15, 3.1, 0.85), (0.6, 0.6, 0.6))
    for i in range(8):
        y = 3.75 - i * 0.36
        s.ball((0.05 * math.sin(i * 1.4), y, 1.78 + 0.26 * math.sin((i + 1) / 8 * math.pi) - (0.5 if i == 0 else 0.12)), (0.15, 0.15, 0.22), k=0.08)
    for i in range(4):
        for m in (-1, 1):
            s.path([(m * 0.15, 3.2 - i * 0.42, 1.98), (m * 0.8, 3.08 - i * 0.42, 1.86), (m * 1.35, 2.86 - i * 0.38, 1.4)], [0.07, 0.08, 0.05], k=0.09)
    folds(s, 0.055, 4.2, 4, 2, y0=4, y1=0.8)
    blotch(s, (52, 44, 40), 1.1, 0.6)
    out["corcunda"] = s
    s = Seg(260, cloth, h=0.05, k=0.1, seed=5)
    s.path([(0.85 * math.cos(a), 0.12 + 0.12 * math.sin(a) + 0.05 * math.sin(3 * a), 0.12 + 0.68 * math.sin(a)) for a in np.linspace(0, 2 * math.pi, 15)], [0.2 + 0.05 * math.sin(i * 2.3) for i in range(15)])
    s.ball((0, 0.0, 0.12), (0.9, 0.3, 0.75))
    folds(s, 0.05, 9, 6, 1.4, y0=0.5, y1=-0.4)
    s.box((0.0, 0.02, -0.72), (0.5, 0.34, 0.1), (12, 0, 4), r=0.03, col=(120, 36, 34), k=0.02)
    out["gola"] = s
    # pescoço comprido demais: vértebras e traqueia anelada
    for i, (r0, r1, L) in enumerate(((0.33, 0.2, 0.85), (0.21, 0.175, 0.8), (0.18, 0.2, 0.65))):
        s = Seg(150, skin, h=0.034, k=0.08, seed=10 + i)
        s.path([(0, -0.12, 0), (0, L * 0.5, 0.04 - 0.05 * i), (0, L + 0.1, 0)], [r0, (r0 + r1) / 2 * 0.9, r1])
        for m in (-1, 1):
            s.path([(m * r0 * 0.75, -0.1, -r0 * 0.55), (m * r1 * 0.3, L, -r1 * 0.9)], [0.07, 0.05], k=0.06)
        for j in range(3):
            s.ball((0, 0.05 + j * L / 3, (r0 + r1) / 2 + 0.03), (0.08, 0.075, 0.12), k=0.05)
        s.disp(lambda P: 0.016 * np.sin(P[:, 1] * 34 + fbm(P, 2, 3) * 2.5) * smooth(0.05, -0.12, P[:, 2]) + 0.015 * fbm(P, 4, 2))
        blotch(s, (128, 88, 74), 2.2, 0.5)
        out[f"pescoco{i + 1}"] = s
    s = Seg(330, skin, h=0.04, k=0.12, seed=15)
    s.ball((0, 0.52, 0.12), (0.5, 0.56, 0.5)).ball((0, 0.05, 0.05), (0.27, 0.32, 0.3)).ball((0, 0.6, 0.45), (0.3, 0.34, 0.24))
    s.path([(-0.42, 0.95, 0.0), (-0.1, 1.1, 0.2), (0.32, 1.0, 0.35)], 0.05, k=0.08)
    # fichas velhas arquivadas na nuca, como cabelo
    for i in range(6):
        s.box((-0.4 + i * 0.16, 0.62 + 0.05 * math.sin(i * 2.1), 0.55 + 0.04 * (i % 2)), (0.04, 0.72, 0.62), (-16 + i * 3, (i - 2.5) * 9, 0), r=0.012, col=old if i % 2 else cardcol, k=0.012)
    s.disp(lambda P: 0.02 * fbm(P, 5, 4))
    blotch(s, (120, 82, 70), 2, 0.5)
    out["nuca"] = s
    # rosto: fichas sobrepostas; os olhos são dois furos de arquivo
    out["ficha1"] = card(21, old, (0.03, 0.72, -0.4), (1.42, 0.86, 0.05), (-8, 4, 7), 110)
    out["ficha2"] = card(22, cardcol, (-0.05, 0.42, -0.5), (1.3, 0.88, 0.05), (3, -5, -7), 230, holes=((-0.27, 0.15, 0.115), (0.29, 0.17, 0.095)))
    s = Seg(90, (20, 15, 14), h=0.024, k=0.03, seed=23, rough=0.12)
    for x, y, r in ((-0.3, 0.6, 0.13), (0.26, 0.545, 0.11)):  # o que olha por trás dos furos
        s.ball((x, y, -0.43), (r, r, 0.045)).ball((x + 0.02, y + 0.02, -0.475), 0.028, col=(238, 232, 208), k=0.006)
    s.path([(-0.3, 0.6, -0.41), (0.26, 0.545, -0.41)], 0.03)
    out["olhos"] = s
    s = card(24, old, (0.05, -0.08, -0.16), (1.18, 0.74, 0.05), (10, 6, 5), 130, warp=0.07)
    s.path([(-0.34, 0.1, -0.22), (0.0, 0.04, -0.27), (0.38, 0.12, -0.22)], 0.05, mode="cut", k=0.015, col=(36, 24, 22))
    out["ficha3"] = s
    s = Seg(120, (52, 104, 74), h=0.035, k=0.03, seed=25, rough=0.15)

    def visor(P):
        q = P - np.array((0, 1.0, -0.2), F)
        r = np.sqrt((q[:, 0] / 0.74) ** 2 + (q[:, 2] / 0.95) ** 2)
        e = np.stack([(r - 1) * 0.74, np.abs(q[:, 1] - 0.16 * q[:, 2] * -1 * -1 + 0.14 * (q[:, 0] / 0.74) ** 2) - 0.02, q[:, 2] - 0.02], 1)
        return (np.sqrt((np.maximum(e, 0) ** 2).sum(1)) + np.minimum(e.max(1), 0) - 0.03) * 0.8

    s.field(visor, (-0.85, 0.55, -1.25), (0.85, 1.25, -0.1))
    s.path([(-0.7, 0.9, -0.15), (-0.45, 1.02, 0.1), (-0.3, 1.0, 0.55)], 0.045, col=(60, 40, 30)).path([(0.7, 0.9, -0.15), (0.45, 1.02, 0.1), (0.3, 1.0, 0.55)], 0.045, col=(60, 40, 30))
    out["viseira"] = s
    for i in range(1, 7):
        s = Seg(90, walnut if i % 3 else dark_wood, h=0.04, k=0.02, seed=30 + i, rough=0.45)
        s.box((0, 0, -0.1), (1.64, 0.92, 0.26), r=0.05).box((0, 0, -0.27), (1.36, 0.64, 0.1), r=0.03, mode="cut", k=0.02, col=dark_wood)
        wood(s, axis=0)
        edges(s, (170, 126, 84), 0.6)
        s.paint(lambda P, N, i=i: (0.7 * smooth(0.2, 0.6, noise(P * np.array([1, 4, 1], F), 2.4, i)) * (i in (2, 5)) * smooth(-0.1, -0.2, P[:, 2]), (44, 26, 24)))
        out[f"gaveta{i}"] = s
        s = Seg(110, brass, h=0.026, k=0.012, seed=40 + i, metal=0.8, rough=0.4)
        s.box((0, 0.15, -0.23), (0.66, 0.3, 0.07), r=0.02).box((0, 0.15, -0.28), (0.54, 0.19, 0.06), r=0.01, mode="cut", k=0.005, col=cardcol)
        s.path([(-0.24, -0.14, -0.2), (-0.2, -0.17, -0.38), (0.2, -0.17, -0.38), (0.24, -0.14, -0.2)], 0.04).box((0, -0.12, -0.22), (0.62, 0.16, 0.05), r=0.02)
        s.paint(lambda P, N, i=i: (0.9 * (np.abs(P[:, 1] - 0.15) < 0.035) * (np.abs(P[:, 0]) < 0.19) * (noise(P * np.array([1, 0, 0], F), 14, i) > -0.3) * (P[:, 2] < -0.24), (36, 28, 30)))
        blotch(s, (74, 88, 70), 3, 0.5)
        out[f"puxador{i}"] = s
        s = Seg(120, cardcol if i % 2 else old, h=0.034, k=0.01, seed=50 + i, hd=9)

        def files(P, i=i):
            n = 13
            u = (P[:, 2] - 0.12) / 1.42
            slot = np.clip(np.floor(u * n), 0, n - 1)
            lift = 0.09 * np.sin(slot * 2.4 + i * 1.3) + 0.07 * np.sin(slot * 5.1 + i)
            tab = (np.abs(P[:, 0] + 0.4 * np.sin(slot * 1.9 + i)) < 0.18) * 0.09
            groove = 0.05 * (np.abs(u * n - slot - 0.5) > 0.36)
            e = np.stack([np.abs(P[:, 0]) - 0.7 + groove, P[:, 1] - 0.2 - lift - tab + groove, -0.32 - P[:, 1], np.abs(P[:, 2] - 0.83) - 0.72], 1)
            return (np.sqrt((np.maximum(e, 0) ** 2).sum(1)) + np.minimum(e.max(1), 0)) * 0.6

        s.field(files, (-0.78, -0.36, 0.05), (0.78, 0.5, 1.6))
        s.paint(lambda P, N: (0.65 * smooth(0.2, 0.5, noise(P * np.array([0.1, 0.1, 1], F), 5.5, 3)), (164, 126, 78)))
        if i in (3, 4):  # alguém ainda está arquivado: pontas de dedos entre as fichas
            for j in range(4):
                s.path([(-0.24 + j * 0.13, 0.05, 0.2), (-0.24 + j * 0.13, 0.36 + 0.04 * math.sin(j * 2), 0.17), (-0.24 + j * 0.13, 0.37, 0.06)], 0.05, col=skin, k=0.02)
        out[f"miolo{i}"] = s
    for i in range(1, 7):
        m, sd = (-1 if i % 2 else 1), 60 + i * 5
        s = Seg(100, cloth, h=0.036, k=0.06, seed=sd)
        sleeve(s, 1.85, 0.215, 0.17, sd, amp=0.028, freq=9, hollow=0.3, tail=0.12)
        s.path([(0, -1.7, 0), (0, -2.15, 0)], [0.1, 0.11], col=skin, k=0.02)
        s.path([(0, -1.55, 0), (0, -1.66, 0)], [0.2, 0.2], col=(34, 32, 36), k=0.015)  # liga de escriturário
        out[f"braco{i}"] = s
        s = Seg(100, skin, h=0.027, k=0.06, seed=sd + 1)
        limb(s, 2.25, [0.125, 0.115, 0.085, 0.07, 0.08], (0.05 * m, 0.05), 3, 1.25, sd)
        grime_low(s, -1.3, -2.4, (52, 44, 52), 0.55)
        out[f"antebraco{i}"] = s
        s = Seg(100, skin, h=0.024, k=0.05, seed=sd + 2)
        s.path([(0, 0.05, 0), (0, -0.14, 0)], [0.08, 0.1]).ball((0, -0.28, 0), (0.17, 0.2, 0.07))
        for j in range(4):
            s.path([((j - 1.5) * 0.03, -0.05, 0.06), ((j - 1.5) * 0.085, -0.43, 0.05)], 0.024, k=0.03)
        finger(s, (0.13 * m * -1, -0.18, 0), (0.3 * m * -1, -0.62, -0.12), 0.042, 0.03, nail=(50, 42, 50))
        grime_low(s, -0.1, -0.5, (52, 44, 52), 0.5)
        out[f"mao{i}"] = s
        s = Seg(190, skin, h=0.02, k=0.03, seed=sd + 3)
        for j in range(4):
            x = (j - 1.5) * 0.085
            finger(s, (x, 0.03, 0), (x * 1.7, -0.86 + abs(j - 1.4) * 0.1, -0.12), 0.037, 0.075, nail=(44, 38, 48))
        grime_low(s, -0.4, -0.95, (40, 34, 44), 0.8)
        out[f"dedos{i}"] = s
    for i in range(1, 5):
        s = Seg(130, dark_wood, h=0.035, k=0.06, seed=95 + i, rough=0.45)
        s.path([(0, 0.18, 0), (0.0, -0.12, -0.08), (0, -0.42, 0.04), (0, -0.6, -0.06)], [0.23, 0.2, 0.1, 0.13])
        s.ball((0, -0.62, -0.1), (0.17, 0.13, 0.2))
        for j in range(3):
            s.ball(((j - 1) * 0.1, -0.67, -0.25), (0.055, 0.075, 0.1), k=0.03)
        s.field(lambda P: P[:, 1] + 0.735, None, None, mode="cut", k=0.01)
        wood(s)
        out[f"pe{i}"] = s
    return out


def acompanhante():
    coat, dark, collar, skin, smear = (104, 88, 74), (76, 65, 56), (128, 106, 82), (212, 198, 176), (190, 174, 152)
    hair, shoe, button, mud = (62, 51, 43), (50, 38, 33), (146, 116, 76), (52, 42, 34)
    out = {}

    def wool(s, freq=16, amp=0.012):
        s.disp(lambda P: amp * noise(P, freq, s.seed + 2))
        blotch(s, tuple(c * 0.62 for c in s.col), 1.1, 0.7)
        return s

    s = Seg(230, coat, h=0.06, k=0.18, seed=1)
    s.ball((0, 0, 0), (0.98, 0.92, 0.82)).ball((0, -0.4, 0), (0.95, 0.6, 0.85))
    folds(s, 0.06, 4.5, 1, 1.8, y0=0.9, y1=-0.9)
    out["quadril"] = wool(s)
    s = Seg(230, coat, h=0.06, k=0.18, seed=2)
    s.ball((0, 0.4, 0), (1.06, 1.04, 0.88))
    folds(s, 0.075, 4, 2, 2.2, y0=1.3, y1=-0.6)
    s.path([(0.1, 1.3, -0.86), (0.13, 0.3, -0.95), (0.1, -0.6, -0.84)], 0.045, k=0.04, col=dark)
    out["ventre"] = wool(s)
    s = Seg(280, coat, h=0.06, k=0.18, seed=3)
    s.ball((0, 0.55, 0.12), (1.12, 0.98, 0.88)).ball((0, 0.75, 0.5), (0.8, 0.72, 0.62))
    folds(s, 0.075, 3.6, 3, 2.6, y0=1.4, y1=-0.4)
    s.path([(0, 1.4, 0.85), (0.02, 0.6, 1.1), (0, -0.3, 0.92)], 0.035, mode="cut", k=0.05, col=(36, 30, 27))
    stitches(s, [(0, 1.3, 0.9), (0.02, 0.6, 1.11), (0, 0.1, 1.02)], 0.035, 0.22, 0.1, THREAD, up=(1, 0, 0))
    out["costas"] = wool(s)
    s = Seg(400, dark, h=0.055, k=0.16, seed=4)
    # ombreiras vazias: o casaco foi feito para alguém muito maior
    s.path([(-1.12, 0.08, 0.02), (-0.5, 0.38, 0.12), (0, 0.45, 0.2), (0.5, 0.38, 0.12), (1.12, 0.1, 0.0)], [0.46, 0.5, 0.52, 0.5, 0.46]).ball((0, 0, 0.1), (1.05, 0.6, 0.78))
    for m in (-1, 1):
        s.path([(m * 0.6, 0.72, 0.1), (m * 1.32, 0.42, 0.02)], [0.1, 0.13], k=0.1)
    folds(s, 0.065, 4, 5, 2.4, y0=0.8, y1=-0.6)
    out["ombros"] = wool(s)
    for name, m in (("golaL", -1), ("golaR", 1)):
        s = Seg(130, collar, h=0.04, k=0.06, seed=6 + m)
        R = euler((14, -18 * m, 25 * m)).astype(F)
        c = np.array((0.46 * m, 0.0, -0.82), F)
        at = lambda *p: tuple(c + R @ np.array(p))

        def lapel(P, R=R, c=c, m=m):
            q = (P - c) @ R
            y = np.clip((q[:, 1] + 0.95) / 1.7, 0, 1)
            half = 0.06 + 0.42 * y - 0.2 * smooth(0.55, 0.62, y) * smooth(0.0, 0.12, q[:, 0] * m)
            e = np.stack([np.abs(q[:, 0]) - half, np.abs(q[:, 1] + 0.1) - 0.85, np.abs(q[:, 2] - 0.1 * q[:, 0] ** 2 + 0.05 * np.sin(q[:, 1] * 3)) - 0.04], 1)
            return (np.sqrt((np.maximum(e, 0) ** 2).sum(1)) + np.minimum(e.max(1), 0) - 0.04) * 0.8

        reach = np.abs(R) @ np.array((0.55, 1.0, 0.25))
        s.field(lapel, c - reach, c + reach)
        out[name] = wool(s, 14, 0.01)
    s = Seg(260, collar, h=0.05, k=0.07, seed=9)

    def stand(P):
        """Gola levantada atrás: esconde a nuca."""
        a = np.arctan2(P[:, 0], P[:, 2] - 0.0)
        r = np.sqrt((P[:, 0] / 0.72) ** 2 + (P[:, 2] / 0.68) ** 2) * 0.7 - 0.7 - 0.24 * smooth(0.4, 1.0, P[:, 1])
        rise = 0.95 - 0.28 * np.abs(a / 2) ** 2 + 0.04 * np.sin(a * 5)
        e = np.stack([np.abs(r) - 0.05, np.abs(P[:, 1] - 0.55) - rise + 0.52, (np.abs(a) - 2.15) * 0.6], 1)
        return (np.sqrt((np.maximum(e, 0) ** 2).sum(1)) + np.minimum(e.max(1), 0) - 0.045) * 0.75

    s.field(stand, (-1.1, 0.0, -0.8), (1.1, 1.15, 1.1))
    s.disp(lambda P: 0.03 * fbm(P, 2.5, 4))
    out["golaTras"] = wool(s)
    for name, at in (("botao1", (0.2, 0.2, -0.88)), ("botao2", (0.22, 0.2, -0.97))):
        s = Seg(50, button, h=0.022, k=0.015, seed=11, rough=0.35)
        s.ball(at, (0.15, 0.15, 0.06), (-6, 0, 0))
        for dx, dy in ((-0.04, -0.04), (0.04, -0.04), (-0.04, 0.04), (0.04, 0.04)):
            s.ball((at[0] + dx, at[1] + dy, at[2] - 0.06), (0.02, 0.02, 0.05), mode="cut", k=0.01, col=(38, 26, 20))
        s.path([(at[0] + 0.02, at[1], at[2] + 0.02), (at[0] + 0.05, at[1] - 0.1, at[2] + 0.12)], 0.025, col=THREAD)
        out[name] = s
    s = Seg(130, smear, h=0.034, k=0.07, seed=12)
    s.path([(0, -0.25, 0), (0, 0.3, 0.05), (0, 0.72, 0)], [0.24, 0.17, 0.2])
    for a in (-0.6, 0.6, 2.7, 3.6):
        s.path([(0.2 * math.sin(a), -0.25, -0.2 * math.cos(a)), (0.15 * math.sin(a), 0.65, -0.15 * math.cos(a))], 0.045, k=0.05)
    out["pescoco"] = s
    # cabeça de criança velha: rosto apagado com borracha, a pele empurrada para um lado
    s = Seg(520, skin, h=0.034, k=0.12, seed=13, rough=0.5)
    s.ball((0, 0.52, 0.03), (0.54, 0.66, 0.6)).ball((0, 0.02, -0.16), (0.3, 0.32, 0.34)).ball((-0.33, 0.24, -0.2), (0.17, 0.2, 0.22)).ball((0.33, 0.24, -0.2), (0.17, 0.2, 0.22))
    for m in (-1, 1):
        s.ball((m * 0.55, 0.4, 0.08), (0.06, 0.2, 0.13), (0, m * 20, m * 6), k=0.05)
    rub = lambda P: P[:, 0] * 0.8 + P[:, 1] * 0.45
    s.ball((-0.23, 0.5, -0.66), (0.17, 0.12, 0.16), (0, 0, 24), mode="cut", k=0.12, col=(168, 148, 128))
    s.ball((0.21, 0.6, -0.65), (0.2, 0.1, 0.15), (0, 0, 26), mode="cut", k=0.12, col=(168, 148, 128))
    s.ball((0.05, 0.1, -0.62), (0.3, 0.06, 0.14), (0, 0, 20), mode="cut", k=0.08, col=(150, 120, 106))
    s.disp(lambda P: smooth(-0.15, -0.4, P[:, 2]) * (0.02 * np.sin((P[:, 1] * 0.9 - P[:, 0] * 0.42) * 34 + 2.2 * noise(P, 2.2, 3)) + 0.012 * fbm(P, 5, 2)))
    s.paint(lambda P, N: (smooth(-0.3, -0.5, P[:, 2]) * 0.62 * smooth(0.0, 0.5, noise(np.stack([rub(P) * 0.5, (P[:, 1] * 0.9 - P[:, 0] * 0.42) * 3.2, np.zeros(len(P), F)], 1).astype(F), 2.4, 5)), (118, 104, 96)))
    blotch(s, (170, 128, 112), 2, 0.35)
    out["cabeca"] = s
    # restos de feições: borrões de pele fora do lugar
    for name, at, size, rot, col in (("borrao1", (-0.1, 0.44, -0.5), (0.36, 0.42, 0.12), (0, 0, 24), smear), ("borrao2", (0.16, 0.66, -0.5), (0.32, 0.13, 0.12), (0, 0, 26), skin), ("borrao3", (0.02, 0.14, -0.44), (0.3, 0.11, 0.14), (0, 0, 20), skin)):
        s = Seg(90, col, h=0.03, k=0.05, seed=16 + len(out), rough=0.5)
        s.ball(at, size, rot)
        s.disp(lambda P: 0.022 * np.sin((P[:, 1] * 0.9 - P[:, 0] * 0.42) * 42 + 1.5 * noise(P, 3, 2)))
        s.paint(lambda P, N: (0.6 * smooth(0.1, 0.6, noise(np.stack([rub(P), (P[:, 1] * 0.9 - P[:, 0] * 0.42) * 5, np.zeros(len(P), F)], 1).astype(F), 2.6, 8)), (92, 80, 76)))
        out[name] = s
    s = Seg(320, hair, h=0.036, k=0.06, seed=20)
    s.ball((0, 0.66, 0.14), (0.61, 0.62, 0.62))
    s.field(lambda P: (P - np.array((0, 0.86, -0.32), F)) @ np.array((0, -0.62, -0.78), F) * -1, None, None, mode="cut", k=0.05)
    s.disp(lambda P: 0.035 * np.sin(angle(P, 0.1, 0.2) * 20 + fbm(P, 2.5, 3) * 4) + 0.02 * fbm(P, 5, 4))
    for i in range(9):  # mechas coladas na testa e na nuca
        a = -1.25 + i * 0.31
        s.path([(0.5 * math.sin(a), 0.98, -0.22 * math.cos(a)), (0.57 * math.sin(a), 0.84 - 0.05 * (i % 3), -0.56 * math.cos(a) + 0.03), (0.55 * math.sin(a * 1.05), 0.7 - 0.07 * (i % 2), -0.6 * math.cos(a) + 0.03)], [0.07, 0.05, 0.015], k=0.03)
    out["cabelo"] = s
    # braço da mão estendida
    s = Seg(230, coat, h=0.05, k=0.08, seed=22)
    sleeve(s, 2.55, 0.48, 0.38, 22, amp=0.07, freq=5, hollow=0, tail=0.1)
    s.ball((0, 0, 0), (0.52, 0.5, 0.52))
    out["mangaR"] = wool(s)
    s = Seg(220, dark, h=0.045, k=0.06, seed=23)
    sleeve(s, 1.45, 0.41, 0.36, 23, amp=0.055, freq=6.5, hollow=0.8, tail=0.05)
    s.disp(lambda P: 0.09 * smooth(-1.2, -1.6, P[:, 1]) * noise(P * np.array([1, 0.2, 1], F), 6, 3))
    out["mangaFimR"] = wool(s)
    s = Seg(180, skin, h=0.03, k=0.06, seed=24)
    s.path([(0, -0.9, 0), (0.03, -1.6, 0.05), (0, -2.65, 0)], [0.17, 0.145, 0.12])
    for i, a in enumerate((0.3, 1.9, 3.4, 5.0)):
        s.path([(0.13 * math.sin(a), -0.95, 0.13 * math.cos(a)), (0.11 * math.sin(a), -2.6, 0.11 * math.cos(a))], 0.036, k=0.04)
    s.ball((0.1, -2.5, 0.06), 0.075, k=0.05)
    s.disp(lambda P: 0.012 * fbm(P, 5, 2))
    blotch(s, (150, 112, 100), 2.4, 0.5)
    out["pulsoR"] = s
    s = Seg(230, skin, h=0.024, k=0.06, seed=25)
    s.path([(0, 0.06, 0), (0, -0.18, 0)], [0.13, 0.17]).ball((0, -0.33, 0), (0.27, 0.3, 0.1)).ball((-0.17, -0.25, -0.05), (0.11, 0.2, 0.1), k=0.07)
    s.ball((0.02, -0.34, -0.14), (0.15, 0.18, 0.08), mode="cut", k=0.07, col=(186, 148, 130))
    for i in range(4):
        s.path([((i - 1.5) * 0.05, -0.05, 0.09), ((i - 1.5) * 0.13, -0.56, 0.07)], 0.032, k=0.035)
        s.ball(((i - 1.5) * 0.13, -0.55, 0.03), 0.072, k=0.04)
    blotch(s, (160, 116, 104), 2.8, 0.4)
    out["palmaR"] = s
    for i in range(1, 5):
        s = Seg(100, skin, h=0.02, k=0.04, seed=26 + i)
        finger(s, (0, 0.04, 0), (0, -0.92 + abs(i - 2.3) * 0.07, -0.07), 0.066, 0.07, nail=(120, 98, 82))
        out[f"dedoR{i}"] = s
    s = Seg(90, skin, h=0.02, k=0.04, seed=31)
    finger(s, (0, 0.05, 0), (0, -0.62, -0.05), 0.07, 0.05, nail=(120, 98, 82))
    out["polegarR"] = s
    # manga vazia
    s = Seg(180, coat, h=0.05, k=0.08, seed=32)
    s.path([(0, 0.05, 0), (0.02, -0.7, 0.03), (0, -1.45, 0)], [0.49, 0.42, 0.38])
    folds(s, 0.075, 5, 32, 2.2, y1=-1.5)
    out["mangaL"] = wool(s)
    s = Seg(170, dark, h=0.048, k=0.08, seed=33)
    s.path([(0, 0.05, 0), (0, -0.55, 0), (0, -1.12, 0)], [0.4, 0.33, 0.35])
    s.disp(lambda P: 0.16 * smooth(-0.2, -1.0, P[:, 1]) * np.abs(P[:, 2]) / 0.35)
    folds(s, 0.08, 6, 33, 1.5, y1=-1.2)
    out["mangaFimL"] = wool(s)
    s = Seg(200, dark, h=0.042, k=0.05, seed=34)

    def empty(P):
        """Punho murcho: dois panos colados, sem braço dentro."""
        k = np.clip(-P[:, 1] / 0.9, 0, 1)
        a = np.arctan2(P[:, 0], P[:, 2])
        r = np.sqrt((P[:, 0] / (0.34 + 0.06 * k)) ** 2 + ((P[:, 2] - 0.05 * np.sin(P[:, 0] * 9)) / (0.3 - 0.17 * k)) ** 2)
        hem = P[:, 1] + 0.95 - 0.07 * np.sin(a * 6 + 1) - 0.06 * noise(P, 7, 3)
        shell = (r - 1) * 0.16
        return np.maximum(np.maximum(np.maximum(shell, -(shell + 0.065) * (P[:, 1] < -0.45) - 9 * (P[:, 1] >= -0.45)), -hem), P[:, 1] - 0.18) * 0.8

    s.field(empty, (-0.5, -1.15, -0.45), (0.5, 0.25, 0.45))
    out["mangaVaziaL"] = wool(s)
    for side, m in (("L", -1), ("R", 1)):
        sd = 40 + 6 * m
        s = Seg(100, dark, h=0.045, k=0.07, seed=sd)
        sleeve(s, 1.05, 0.3, 0.24, sd, amp=0.04, freq=8, hollow=0.2, tail=0.1)
        out["coxa" + side] = s
        s = Seg(110, smear, h=0.032, k=0.06, seed=sd + 1)
        limb(s, 1.1, [0.17, 0.17, 0.12, 0.11], (0, 0.05), 3, 1.15, sd)
        s.path([(0, -0.78, 0), (0, -1.1, 0)], [0.155, 0.17], col=(150, 142, 124), k=0.02)  # meia caída
        grime_low(s, -0.4, -1.1, mud, 0.6)
        out["canela" + side] = s
        s = Seg(150, shoe, h=0.03, k=0.08, seed=sd + 2, rough=0.4)
        s.ball((0, 0.02, 0.06), (0.21, 0.24, 0.27)).ball((0.02 * m, -0.05, -0.42), (0.25, 0.19, 0.32)).path([(0, 0.08, 0), (0, 0.0, -0.35)], 0.18)
        s.path([(-0.2, 0.08, -0.12), (0, 0.17, -0.14), (0.2, 0.08, -0.12)], 0.04, k=0.02)
        s.ball((0, 0.24, 0.05), (0.14, 0.14, 0.18), mode="cut", k=0.03, col=(26, 20, 18))
        s.box((0, -0.18, -0.2), (0.46, 0.07, 1.04), r=0.035, col=(26, 21, 19), k=0.015)
        grime_low(s, 0.05, -0.2, mud, 0.7)
        out["sapato" + side] = s
        for part, col, w0, w1, L in (("barraF", coat, 1.12, 1.5, 2.28), ("barraB", dark, 1.25, 1.65, 2.42)):
            s = Seg(230, col, h=0.045, k=0.05, seed=sd + (8 if part == "barraF" else 14))
            sheet(s, w0, w1, L, s.seed, t=0.09, amp=0.11, freq=6.5, ragged=0.16, bulge=0.2)
            grime_low(s, -0.9, -2.5, mud, 0.85)
            out[part + side] = wool(s)
    return out


def inquilino():
    hide, hide_dark, pale = (162, 142, 118), (124, 106, 88), (192, 172, 142)
    walnut, dark_wood, cloth, shade, iron = (134, 92, 58), (84, 56, 38), (140, 66, 54), (204, 182, 132), (106, 104, 100)
    sore = (124, 70, 60)
    out = {}

    def flesh(s, amp=0.05):
        s.disp(lambda P: amp * fbm(P, 1.5, s.seed, 4) + amp * 0.35 * np.sin(P[:, 1] * 9 + fbm(P, 0.9, s.seed + 4) * 7))
        blotch(s, sore, 0.9, 0.5)
        blotch(s, hide_dark, 1.7, 0.5, 9)
        return s

    s = Seg(420, hide, h=0.09, k=0.35, seed=1)
    s.ball((0, 0, 0), (2.1, 1.0, 2.1)).ball((-1.2, 0.1, -0.6), (1.0, 0.9, 1.3)).ball((1.2, 0.05, 0.5), (1.0, 0.9, 1.3))
    for i in range(5):
        for m in (-1, 1):
            z = -1.6 + i * 0.75
            s.path([(m * 0.6, 0.85, z), (m * 1.7, 0.45, z + 0.12), (m * 2.1, -0.25, z + 0.2), (m * 1.4, -0.85, z + 0.1)], [0.1, 0.15, 0.15, 0.09], k=0.16)
    out["tronco"] = flesh(s)
    s = Seg(480, hide, h=0.08, k=0.3, seed=2)
    # escápulas empurrando a pele, coluna raspando no forro
    s.ball((0, 0.0, -0.45), (2.0, 0.9, 1.45)).ball((-1.7, 0.15, -0.6), (0.8, 0.75, 0.95)).ball((1.7, 0.15, -0.6), (0.8, 0.75, 0.95)).ball((0, -0.35, -1.45), (0.85, 0.62, 0.7))
    for m in (-1, 1):
        s.path([(m * 0.55, 0.75, 0.6), (m * 1.5, 0.95, -0.35), (m * 1.9, 0.6, -1.0)], [0.12, 0.2, 0.12], k=0.2)
        s.path([(m * 0.25, -0.75, -1.5), (m * 1.2, -0.55, -1.35), (m * 1.95, -0.1, -0.85)], 0.13, k=0.14)
    for i in range(6):
        s.ball((0.05 * math.sin(i * 2), 0.92 - 0.02 * i * i, 0.7 - i * 0.42), (0.15, 0.26, 0.16), k=0.1)
    out["espadua"] = flesh(s)
    s = Seg(380, hide_dark, h=0.085, k=0.3, seed=3)
    s.ball((0, -0.05, 0.4), (1.75, 1.0, 1.6)).ball((-1.1, -0.35, 1.05), (0.85, 0.8, 0.95)).ball((1.1, -0.35, 1.05), (0.85, 0.8, 0.95))
    for i in range(6):
        s.ball((0.06 * math.sin(i * 2.4), 0.95 - 0.03 * i * i, -0.7 + i * 0.48), (0.16, 0.25, 0.17), k=0.1)
    for m in (-1, 1):
        s.path([(m * 0.4, 0.75, 0.9), (m * 1.3, 0.5, 1.2), (m * 1.6, -0.2, 1.6)], 0.17, k=0.18)
    out["anca"] = flesh(s)
    # barriga pendente, com o vinco de um corpo dobrado muitas vezes
    s = Seg(330, pale, h=0.075, k=0.25, seed=4)
    s.ball((0, -0.75, 0), (1.3, 0.85, 2.1)).ball((0.2, -1.15, 0.5), (0.9, 0.62, 1.0)).ball((-0.25, -1.05, -0.8), (0.8, 0.6, 0.8))
    s.disp(lambda P: 0.1 * np.abs(np.sin(P[:, 2] * 3.1 + fbm(P, 0.8, 4) * 2.5)) ** 0.5 - 0.06)
    s.ball((0.1, -1.72, 0.1), (0.14, 0.2, 0.22), mode="cut", k=0.14, col=(90, 50, 44))
    out["ventre"] = flesh(s, 0.04)
    for i, (r0, r1, L) in enumerate(((0.5, 0.36, 1.15), (0.37, 0.33, 1.1))):
        s = Seg(200, hide, h=0.05, k=0.12, seed=5 + i)
        s.path([(0, -0.3, 0), (0, L * 0.5, 0.08), (0, L + 0.15, 0)], [r0, (r0 + r1) / 2 * 0.88, r1])
        for a in (-0.8, 0.8, 2.4, 3.9):
            s.path([(r0 * 0.9 * math.sin(a), -0.3, -r0 * 0.9 * math.cos(a)), (r1 * 0.55 * math.sin(a + 0.7), L * 0.5, -r1 * 0.75 * math.cos(a + 0.7)), (r1 * 0.85 * math.sin(a + 1.2), L, -r1 * 0.85 * math.cos(a + 1.2))], [0.12, 0.09, 0.07], k=0.08)
        # pele torcida: o pescoço deu a volta
        s.disp(lambda P: 0.045 * np.sin(angle(P) * 3 + P[:, 1] * 7 + fbm(P, 1.4, 3) * 2))
        out[f"pescoco{i + 1}"] = flesh(s, 0.025)
    # rosto invertido: adulto, comprido, ofendido
    s = Seg(620, pale, h=0.042, k=0.13, seed=8)
    s.ball((0, 0.95, 0.08), (0.68, 0.78, 0.76)).ball((0, 0.25, -0.2), (0.44, 0.52, 0.5)).ball((0, -0.12, -0.36), (0.26, 0.2, 0.24))
    for m in (-1, 1):
        s.ball((m * 0.43, 0.52, -0.42), (0.2, 0.15, 0.2), k=0.12)
        s.ball((m * 0.47, 0.24, -0.4), (0.14, 0.3, 0.2), mode="cut", k=0.15, col=hide_dark)
        s.ball((m * 0.29, 0.74, -0.76), (0.23, 0.2, 0.3), mode="cut", k=0.09, col=(34, 18, 16))
        s.ball((m * 0.69, 0.6, 0.08), (0.08, 0.28, 0.17), (0, m * 22, 0), k=0.06)
    s.path([(0, 0.85, -0.66), (0.02, 0.55, -0.86), (0, 0.42, -0.84)], [0.08, 0.11, 0.13], k=0.08)
    s.ball((-0.06, 0.37, -0.92), (0.04, 0.05, 0.06), mode="cut", k=0.03, col=DARK).ball((0.07, 0.37, -0.92), (0.04, 0.05, 0.06), mode="cut", k=0.03, col=DARK)
    s.ball((0.02, 0.13, -0.68), (0.27, 0.13, 0.26), mode="cut", k=0.04, col=(44, 18, 18))
    s.disp(lambda P: 0.022 * np.sin(P[:, 1] * 30 + 7 * P[:, 0] ** 2 + fbm(P, 1.7, 2) * 5) * smooth(-0.1, -0.4, P[:, 2]))
    out["cranio"] = flesh(s, 0.025)
    s = Seg(150, hide, h=0.038, k=0.1, seed=9)
    s.path([(-0.55, 0.96, -0.42), (-0.28, 0.93, -0.66), (0, 1.0, -0.68), (0.28, 0.93, -0.66), (0.55, 0.96, -0.42)], [0.09, 0.14, 0.1, 0.14, 0.09])
    s.disp(lambda P: 0.02 * np.sin(P[:, 1] * 40 + P[:, 0] * 6))
    out["testa"] = flesh(s, 0.02)
    for name, m in (("olheiraL", -1), ("olheiraR", 1)):
        s = Seg(90, (206, 192, 156), h=0.024, k=0.03, seed=10 + m, rough=0.12)
        s.ball((m * 0.29, 0.73, -0.58), (0.135, 0.13, 0.12))
        s.ball((m * 0.26, 0.76, -0.695), (0.05, 0.055, 0.025), col=(8, 6, 6), k=0.008)
        s.path([(m * 0.45, 0.8, -0.62), (m * 0.29, 0.835, -0.71), (m * 0.14, 0.8, -0.64)], 0.035, col=sore, k=0.02)
        s.paint(lambda P, N, m=m: (0.7 * smooth(0.06, 0.15, np.sqrt((P[:, 0] - m * 0.26) ** 2 + (P[:, 1] - 0.76) ** 2)), (128, 72, 60)))
        out[name] = s
    s = Seg(240, (70, 34, 32), h=0.026, k=0.03, seed=12, rough=0.3)
    s.path([(-0.24, 0.13, -0.5), (0.02, 0.13, -0.58), (0.27, 0.13, -0.5)], [0.07, 0.1, 0.07])
    for i in range(7):  # dentes largos, de gente
        x = -0.19 + i * 0.068
        for y, d in ((0.2, 1), (0.06, -1)):
            s.ball((x, y, -0.62 + 0.9 * x * x), (0.034, 0.065 + 0.012 * math.sin(i * 2 + d), 0.035), col=(190, 170, 120), k=0.01)
    out["boca"] = s
    # carapaça de móveis roubados, com carne crescendo nas frestas
    def furniture(tris, col, seed, **kw):
        return Seg(tris, col, h=kw.pop("h", 0.055), k=0.02, seed=seed, rough=0.5, **kw)

    def framed(at, rot):
        R, c = euler(rot), np.array(at)
        return lambda *p: tuple(c + R @ np.array(p))

    rot, at = (6, 14, 9), (-0.75, 0.25, -1.2)
    f = framed(at, rot)
    s = furniture(330, walnut, 20)
    s.box(at, (2.6, 1.4, 1.8), rot, r=0.05).box(f(0, 0.74, 0), (2.8, 0.12, 2.0), rot, r=0.04, col=dark_wood)
    for x in (-0.64, 0.64):
        for y in (-0.33, 0.33):
            if (x, y) == (-0.64, 0.33):
                s.box(f(x, y, -0.8), (1.14, 0.54, 1.0), rot, r=0.02, mode="cut", col=(26, 17, 13), k=0.01)
                continue
            s.box(f(x, y, -0.9), (1.14, 0.54, 0.12), rot, r=0.03, col=dark_wood)
            s.ball(f(x, y, -1.0), 0.08, col=(168, 134, 70))
    wood(s, 0)
    edges(s, (178, 134, 90), 0.6)
    out["comoda"] = s
    rot, at = (18, 14, 9), (-1.1, 0.35, -2.4)
    f = framed(at, rot)
    s = furniture(150, dark_wood, 21, h=0.045)
    s.box(at, (1.12, 0.48, 1.15), rot, r=0.03).box(f(0, 0.14, 0.02), (0.96, 0.5, 0.98), rot, r=0.02, mode="cut", col=(40, 27, 20), k=0.01).box(f(0, 0.02, -0.58), (1.24, 0.6, 0.1), rot, r=0.03)
    s.ball(f(0, 0.02, -0.68), 0.075, col=(168, 134, 70)).ball(f(0.1, 0.1, 0.1), (0.36, 0.17, 0.3), rot, col=(150, 142, 122), k=0.05)
    wood(s, 0)
    edges(s, (150, 110, 74), 0.6)
    out["gavetaSolta"] = s
    rot, at = (-38, -6, 4), (0.2, 0.05, 2.7)
    f = framed(at, rot)
    s = furniture(260, dark_wood, 22)
    for x in (-1.5, 1.5):
        s.path([f(x, -0.95, 0), f(x, 0.95, 0)], 0.11).ball(f(x, 1.08, 0), 0.16)
    s.path([f(-1.5, 0.65, 0), f(-0.8, 0.95, 0), f(0, 1.05, 0), f(0.8, 0.95, 0), f(1.5, 0.65, 0)], 0.1).path([f(-1.5, -0.6, 0), f(1.5, -0.6, 0)], 0.09)
    for i in range(6):
        if i != 3:  # falta uma ripa
            x = -1.1 + i * 0.44
            s.path([f(x, -0.6, 0), f(x, 0.88, 0)], [0.055, 0.055])
    wood(s)
    edges(s, (150, 110, 74), 0.5)
    out["cabeceira"] = s
    rot, at = (168, 24, -14), (1.5, 0.3, -0.5)
    s = furniture(120, walnut, 23)
    s.box(at, (1.6, 0.16, 1.6), rot, r=0.05).box(framed(at, rot)(0, 0.12, 0), (1.35, 0.16, 1.35), rot, r=0.08, col=cloth, k=0.02)
    wood(s, 0)
    out["assento"] = s
    rot, at = (150, 24, -14), (1.95, -0.15, 0.35)
    f = framed(at, rot)
    s = furniture(190, cloth, 24)
    s.box(at, (1.2, 1.1, 0.2), rot, r=0.09)
    for x in (-0.68, 0.68):
        s.path([f(x, -0.85, 0), f(x, 0.95, 0.03)], 0.075, col=walnut)
    s.path([f(-0.68, 0.78, 0.02), f(0, 0.92, 0.02), f(0.68, 0.78, 0.02)], 0.1, col=walnut)
    for x in (-0.3, 0.3):
        for y in (-0.25, 0.25):
            s.ball(f(x, y, -0.12), 0.07, mode="cut", k=0.12, col=(70, 34, 30))
    blotch(s, (74, 48, 40), 1.4, 0.6)
    out["encosto"] = s
    for name, at, rot in (("peCadeira1", (1, 0.75, -1.2), (20, 0, 22)), ("peCadeira2", (2.3, 0.6, -1.1), (16, 0, -34))):
        f = framed(at, rot)
        s = furniture(70, dark_wood, 25 + len(out), h=0.04)
        s.path([f(0, -0.72, 0), f(0, -0.2, 0), f(0, 0.1, 0), f(0, 0.25, 0), f(0, 0.76, 0)], [0.1, 0.085, 0.11, 0.075, 0.05])
        wood(s)
        out[name] = s
    s = furniture(150, iron, 28, h=0.045, metal=0.7)
    f = framed((-1.7, 0.2, 1.1), (82, 12, 0))
    s.path([f(0, -2.05, 0), f(0, 2.05, 0)], 0.085).ball(f(0, 2.12, 0), 0.15).ball(f(0, -2.12, 0), 0.15)
    for i in range(5):
        s.path([f(0, -1.5 + i * 0.75, 0), f(0.55, -1.5 + i * 0.75, 0.1)], 0.045)
    s.path([f(0.55, -1.6, 0.1), f(0.55, 1.6, 0.1)], 0.055)
    blotch(s, (128, 72, 44), 2, 0.8, 0, -0.05)
    out["ferroCama"] = s
    rot, at = (-10, 8, 6), (-0.5, 0.05, 1.2)
    R, c = euler(rot).astype(F), np.array(at, F)
    s = Seg(260, shade, h=0.06, k=0.06, seed=29)

    def slump(q):
        q = q.copy()
        q[:, 1] += 0.16 * np.sin(q[:, 0] * 1.4 + 0.5) + 0.05 * fbm(q, 1.4, 3)
        return q

    s.box(at, (2.5, 0.5, 2.7), rot, r=0.14, warp=slump)
    s.disp(lambda P: 0.05 * np.maximum(0, np.cos(((P - c) @ R)[:, 0] * 7.5)) ** 8 * np.maximum(0, np.cos(((P - c) @ R)[:, 2] * 7.5)) ** 8 * 2)
    s.paint(lambda P, N: (0.55 * (np.abs((((P - c) @ R)[:, 0] * 2.4) % 1 - 0.5) < 0.11), (92, 104, 122)))
    s.paint(lambda P, N: (0.75 * smooth(0.7, 0.2, np.sqrt((((P - c) @ R)[:, 0] - 0.3) ** 2 + (((P - c) @ R)[:, 2] - 0.4) ** 2) + 0.3 * noise(P, 2, 4)), (104, 64, 44)))
    out["colchao"] = s
    s = Seg(200, shade, h=0.035, k=0.03, seed=30)

    def lampshade(P):
        k = np.clip((-0.1 - P[:, 1]) / 0.8, 0, 1)
        a = np.arctan2(P[:, 0], P[:, 2])
        r = np.sqrt(P[:, 0] ** 2 + P[:, 2] ** 2) - (0.24 + 0.27 * k) + 0.012 * np.abs(np.sin(a * 10)) + 0.09 * np.exp(-(((a - 1) / 0.4) ** 2) - ((k - 0.6) / 0.25) ** 2)
        e = np.stack([np.abs(r) - 0.012, np.abs(P[:, 1] + 0.5) - 0.4], 1)
        return (np.sqrt((np.maximum(e, 0) ** 2).sum(1)) + np.minimum(e.max(1), 0) - 0.03) * 0.85

    s.field(lampshade, (-0.6, -0.98, -0.6), (0.6, -0.02, 0.6))
    s.path([(0, 0.35, 0), (0.03, 0.0, 0), (0, -0.5, 0)], 0.035, col=(40, 36, 32)).ball((0, -0.58, 0), (0.12, 0.16, 0.12), col=(150, 138, 112)).path([(-0.27, -0.14, 0), (0.27, -0.14, 0)], 0.025, col=(60, 52, 44))
    blotch(s, (120, 84, 50), 1.8, 0.6)
    out["cupula"] = s
    for i in range(1, 8):
        thin, sd = (0.8 if i == 7 else 1), 100 + i * 5
        bend = 0.12 if i % 2 else -0.12
        s = Seg(170, hide, h=0.055, k=0.12, seed=sd)
        limb(s, 4.4, [0.44 * thin, 0.4 * thin, 0.27 * thin, 0.24 * thin, 0.27 * thin], (bend, 0.1), 4, 1.12, sd, tendon=0.24)
        out[f"umero{i}"] = flesh(s, 0.03)
        s = Seg(170, hide_dark, h=0.048, k=0.1, seed=sd + 1)
        limb(s, 4.6, [0.27 * thin, 0.29 * thin, 0.21 * thin, 0.16 * thin, 0.19 * thin], (-bend * 0.8, 0.14), 4, 1.2, sd + 1, tendon=0.25)
        s.ball((0, 0.12, 0.2), (0.17, 0.24, 0.16), k=0.1)
        grime_low(s, -2.2, -5.0, (74, 58, 48), 0.6)
        out[f"antebraco{i}"] = flesh(s, 0.025)
        s = Seg(150, pale, h=0.036, k=0.1, seed=sd + 2)
        s.path([(0, 0.08, 0), (0, -0.2, 0.02)], [0.19, 0.24]).ball((0, -0.42, 0), (0.44, 0.44, 0.17))
        for j in range(4):
            s.path([((j - 1.5) * 0.08, -0.05, 0.14), ((j - 1.5) * 0.22, -0.78, 0.1)], 0.055, k=0.06)
        s.ball((0, -0.48, -0.2), (0.24, 0.26, 0.1), mode="cut", k=0.1, col=sore)
        out[f"palma{i}"] = flesh(s, 0.02)
        for part, xs in (("A", (-1.5, -0.5)), ("B", (0.5, 1.5))):
            s = Seg(130, pale, h=0.03, k=0.06, seed=sd + (3 if part == "A" else 4))
            for j in xs:
                finger(s, (j * 0.22, 0.05, 0), (j * 0.33, -1.5 + abs(j) * 0.14, -0.2), 0.1, 0.17, nail=(74, 56, 42))
            if part == ("A" if i % 2 == 0 else "B"):
                m = -1 if part == "A" else 1
                finger(s, (0.36 * m, 0.28, -0.03), (0.62 * m, -0.6, -0.3), 0.1, 0.07, nail=(74, 56, 42))
            grime_low(s, -0.5, -1.6, (82, 60, 50), 0.7)
            out[f"dedos{i}{part}"] = s
    return out
