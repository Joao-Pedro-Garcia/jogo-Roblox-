"""Formas de Surdina, Plantonista e Observado. Uma função por criatura: nome do segmento do rig -> Seg."""
import math

import numpy as np

from sdfkit import (F, Seg, angle, blotch, edges, euler, fbm, finger, folds, grime_low, limb, noise, sheet, sleeve, smooth, stitches)

DARK = (14, 11, 11)
BLOOD = (74, 32, 28)


def pleats(s, amp, freq, tilt=(0, 0), seed=0.0, wander=0.5):
    """Feltro em camadas: perfil dente de serra, cada volta cobre a de baixo."""

    def fn(P):
        v = (P[:, 1] + tilt[0] * P[:, 0] + tilt[1] * P[:, 2]) * freq + wander * fbm(P, 0.9, seed)
        saw = v - np.floor(v)
        lip = saw * smooth(1.0, 0.86, saw)
        return -amp * (lip * 1.35 - 0.4) + amp * 0.3 * fbm(P, 6, seed + 3)

    s.disp(fn)
    dark = tuple(c * 0.42 for c in s.col)

    def crease(P, N):
        v = (P[:, 1] + tilt[0] * P[:, 0] + tilt[1] * P[:, 2]) * freq + wander * fbm(P, 0.9, seed)
        saw = v - np.floor(v)
        return 0.75 * np.maximum(smooth(0.16, 0.0, saw), smooth(0.93, 1.0, saw)), dark

    return s.paint(crease)


def surdina():
    felt, felt_dark, pale = (116, 120, 110), (78, 83, 77), (150, 148, 132)
    skin, skin_dark = (186, 170, 148), (150, 132, 112)
    out = {}
    # cabeça: ovo comprido enrolado em feltro, afundado onde o rosto deveria estar
    s = Seg(620, pale, h=0.04, k=0.12, seed=1)
    s.ball((0, 0.66, 0.03), (0.6, 0.99, 0.68)).ball((0, 0.05, 0.12), (0.4, 0.5, 0.46)).ball((0, 1.25, 0.2), (0.46, 0.46, 0.5))
    s.ball((0, 0.6, -0.86), (0.44, 0.74, 0.42), mode="cut", k=0.1, col=felt_dark)
    pleats(s, 0.075, 4.6, (0.1, 0.3), 2)
    s.ball((-0.62, 0.62, 0.05), (0.14, 0.24, 0.2), mode="cut", col=DARK, k=0.08)
    s.ball((0.62, 0.62, 0.05), (0.14, 0.24, 0.2), mode="cut", col=DARK, k=0.08)
    blotch(s, (92, 84, 66), 1.6, 0.6)
    out["cabeca"] = s
    # rosto: pele lisa esticada; órbitas e boca só pressionadas por dentro
    s = Seg(420, skin, h=0.028, k=0.09, seed=2)
    s.ball((0, 0.6, -0.4), (0.44, 0.76, 0.27))
    s.ball((0, 0.62, -0.62), (0.1, 0.3, 0.1), k=0.14).ball((0, 0.1, -0.53), (0.17, 0.16, 0.12), k=0.12)
    for x in (-0.19, 0.19):
        s.ball((x, 0.76, -0.76), (0.15, 0.2, 0.17), mode="cut", k=0.09, col=(96, 78, 66))
        s.ball((x * 1.5, 0.45, -0.62), (0.09, 0.17, 0.07), k=0.1)
        s.ball((x * 1.7, 0.33, -0.68), (0.1, 0.22, 0.1), mode="cut", k=0.1, col=skin_dark)
    s.ball((0, 0.27, -0.79), (0.24, 0.115, 0.17), mode="cut", k=0.035, col=(40, 24, 22))
    s.path([(-0.25, 0.29, -0.62), (0, 0.38, -0.7), (0.25, 0.29, -0.62)], 0.035, k=0.05)
    s.path([(-0.24, 0.24, -0.61), (0, 0.15, -0.69), (0.24, 0.24, -0.61)], 0.035, k=0.05)
    # a boca foi estofada com feltro
    s.ball((0, 0.26, -0.6), (0.2, 0.1, 0.1), col=felt, k=0.02)
    s.disp(lambda P: 0.012 * np.sin(P[:, 0] * 60 + fbm(P, 3, 4) * 4) * smooth(-0.45, -0.6, P[:, 2]) * smooth(0.5, 0.2, P[:, 1]))
    s.disp(lambda P: 0.02 * fbm(P, 5, 3))
    blotch(s, (126, 98, 86), 2.4, 0.5)
    out["face"] = s
    for i, (y, z, rx, rz, w, d, tilt) in enumerate(((1.3, 0.05, 16, 5, 0.6, 0.66, 1), (1.02, 0.02, 12, -5, 0.65, 0.72, 2), (0.05, 0.06, -14, 5, 0.52, 0.6, 3), (-0.2, 0.08, -10, -4, 0.44, 0.5, 4))):
        # voltas soltas do feltro, em anel
        s = Seg(170, (felt, felt_dark, felt, felt_dark)[i], h=0.04, k=0.05, seed=10 + i)
        R = euler((rx, 0, rz)).astype(F)
        c = np.array((0, y, z), F)

        def ring(P, c=c, R=R, w=w, d=d, i=i):
            q = (P - c) @ R
            a = np.arctan2(q[:, 0], q[:, 2])
            radial = np.sqrt((q[:, 0] / w) ** 2 + (q[:, 2] / d) ** 2) * (w + d) / 2 - (w + d) / 2
            lift = 0.05 * np.sin(a * 2 + i * 1.7) + 0.03 * np.sin(a * 5 + i)
            fold = 0.02 * np.sin(q[:, 1] * 46 + a * 1.3)
            e = np.stack([np.abs(radial + 0.02) - 0.035, np.abs(q[:, 1] - lift) - 0.1], 1)
            return (np.sqrt((np.maximum(e, 0) ** 2).sum(1)) + np.minimum(e.max(1), 0) - 0.04 + fold) * 0.8

        s.field(ring, (-w - 0.2, y - 0.4, z - d - 0.2), (w + 0.2, y + 0.4, z + d + 0.2))
        out[f"prega{i + 1}"] = s
    # tronco: costelas empurrando o feltro, cintura de quem não come
    s = Seg(230, felt_dark, h=0.05, seed=20)
    s.ball((0, 0.05, 0), (0.56, 0.42, 0.42)).ball((-0.38, 0.2, 0.02), (0.26, 0.42, 0.3), (0, 0, 22)).ball((0.38, 0.2, 0.02), (0.26, 0.42, 0.3), (0, 0, -22)).ball((0, -0.35, 0), (0.42, 0.3, 0.34))
    pleats(s, 0.05, 4.2, (0.15, 0), 21)
    out["pelve"] = s
    s = Seg(240, felt, h=0.05, seed=22)
    s.path([(0, -0.5, 0.02), (0, 0.25, 0.08), (0, 1.15, 0.02)], [0.44, 0.33, 0.5], k=0.1)
    pleats(s, 0.055, 4.4, (-0.2, 0.15), 23)
    out["ventre"] = s
    s = Seg(480, skin_dark, h=0.045, k=0.09, seed=24)
    s.ball((0, 0.75, 0.05), (0.66, 0.98, 0.44)).ball((0, 1.25, 0.0), (0.74, 0.42, 0.42))
    for i in range(6):
        y = 0.12 + i * 0.235
        w = 0.5 + 0.2 * math.sin((i + 1) / 7 * math.pi)
        for m in (-1, 1):
            s.path([(m * 0.09, y + 0.02, -0.38), (m * w * 0.65, y - 0.1, -0.42), (m * w * 1.02, y + 0.03, -0.12), (m * w * 0.9, y + 0.2, 0.26), (m * 0.12, y + 0.28, 0.44)], [0.05, 0.062, 0.066, 0.06, 0.05], k=0.055)
    s.path([(0, 0.1, -0.38), (0, 1.35, -0.42)], [0.06, 0.09], k=0.07)
    for i in range(6):
        s.ball((0, -0.05 + i * 0.28, 0.5), (0.09, 0.09, 0.13), k=0.07)
    s.ball((0, -0.12, -0.42), (0.4, 0.42, 0.24), mode="cut", k=0.18)
    s.disp(lambda P: 0.03 * fbm(P, 3, 25))
    blotch(s, (112, 88, 78), 1.7, 0.6)
    out["costelas"] = s
    s = Seg(380, felt_dark, h=0.05, k=0.12, seed=26)
    s.path([(-1.02, 0.0, 0), (-0.5, 0.27, 0.05), (0, 0.32, 0.08), (0.5, 0.27, 0.05), (1.02, 0.0, 0)], [0.27, 0.27, 0.33, 0.27, 0.27])
    s.ball((0, 0.42, 0.05), (0.42, 0.2, 0.4)).ball((-0.45, 0.02, 0.32), (0.36, 0.42, 0.16)).ball((0.45, 0.02, 0.32), (0.36, 0.42, 0.16))
    pleats(s, 0.055, 4.3, (0, 0.5), 27)
    out["ombros"] = s
    s = Seg(150, skin_dark, h=0.035, seed=28)
    s.path([(0, -0.5, 0.02), (0, 0.15, 0.08), (0, 0.85, 0.02)], [0.24, 0.155, 0.2], k=0.08)
    for a in (-0.7, 0.7, 2.6, 3.7):
        s.path([(0.2 * math.sin(a), -0.5, -0.2 * math.cos(a)), (0.13 * math.sin(a), 0.8, -0.13 * math.cos(a))], [0.055, 0.04], k=0.05)
    s.disp(lambda P: 0.02 * np.sin(P[:, 1] * 26 + fbm(P, 2, 3) * 3))
    out["pescoco"] = s
    for side, m in (("L", -1), ("R", 1)):
        sd = 30 + m * 5
        s = Seg(150, felt, h=0.045, seed=sd)
        s.path([(0, 0.05, 0), (0, -0.7, 0.04), (0, -1.9, 0.02), (0, -2.45, 0)], [0.27, 0.225, 0.19, 0.17], k=0.06)
        pleats(s, 0.045, 3.8, (0.35 * m, 0.2), sd)
        out["braco" + side] = s
        s = Seg(170, skin_dark, h=0.035, seed=sd + 1)
        limb(s, 2.4, [0.17, 0.2, 0.16, 0.13, 0.15], (0, 0.05), 4, 1.12, sd)
        s.path([(0, 0.12, 0), (0, -0.32, 0.01)], [0.21, 0.2], col=felt, k=0.03)
        blotch(s, (112, 84, 74), 2, 0.5)
        out["antebraco" + side] = s
        # palma enorme: leque de ossos sob a pele
        s = Seg(240, skin, h=0.035, k=0.1, seed=sd + 2)
        s.path([(0, 0.05, 0), (0, -0.35, 0.02)], [0.17, 0.26], k=0.12)
        for i in range(4):
            x = (i - 1.5) * 0.36
            s.path([(x * 0.35, -0.2, 0.06), (x * 0.8, -0.75, 0.1), (x, -1.22, 0)], [0.17, 0.17, 0.175], k=0.13)
            s.path([(x * 0.35, -0.15, 0.16), (x * 0.8, -0.75, 0.25), (x, -1.2, 0.14)], 0.045, k=0.05)
        s.ball((-0.42 * m, -0.48, -0.06), (0.24, 0.42, 0.19), (0, 0, -24 * m), k=0.14)
        s.ball((0.05 * m, -0.72, -0.28), (0.42, 0.44, 0.2), mode="cut", k=0.16, col=skin_dark)
        s.disp(lambda P: 0.022 * fbm(P, 4, 5) + 0.012 * np.sin(P[:, 1] * 32 + fbm(P, 2, 1) * 4) * smooth(0, -0.15, P[:, 2]))
        blotch(s, (138, 96, 84), 2, 0.5)
        out["palma" + side] = s
        for i in range(1, 5):
            long = 1 - abs(i - 2.4) * 0.09
            s = Seg(64, skin, h=0.03, k=0.08, seed=sd + 3 + i)
            s.path([(0, 0.08, 0), (0, -0.2 * long, 0.03), (0, -0.55 * long, 0.03), (0, -0.88 * long, 0)], [0.17, 0.125, 0.115, 0.15], k=0.05)
            s.path([(0, 0, 0.13), (0, -0.85 * long, 0.12)], 0.035, k=0.05)
            s.disp(lambda P: 0.014 * np.sin(P[:, 1] * 40 + fbm(P, 3, 2) * 3))
            out[f"dedo{side}{i}"] = s
            s = Seg(60, skin, h=0.028, k=0.07, seed=sd + 8 + i)
            s.path([(0, 0.04, 0), (0, -0.4 * long, 0.02), (0, -0.72 * long, -0.02), (0, -1.0 * long, -0.1)], [0.145, 0.1, 0.105, 0.045], k=0.05)
            s.path([(0, -0.72 * long, 0.08), (0, -1.12 * long, -0.07)], [0.07, 0.02], col=(84, 70, 56), k=0.02)
            grime_low(s, -0.45, -1.0, (96, 74, 62), 0.7)
            out[f"ponta{side}{i}"] = s
        s = Seg(80, skin, h=0.03, k=0.08, seed=sd + 13)
        finger(s, (0, 0.05, 0), (0, -1.12, -0.05), 0.15, 0.08, nail=(84, 70, 56))
        out["polegar" + side] = s
        # segundo par: quase só osso, comprido como antena
        s = Seg(100, skin_dark, h=0.025, seed=sd + 14)
        limb(s, 1.9, [0.12, 0.1, 0.075, 0.08], (0.05 * m, 0.04), 2, 1.25, sd)
        out["tateioA" + side] = s
        s = Seg(100, skin, h=0.025, seed=sd + 15)
        limb(s, 2.0, [0.095, 0.08, 0.06, 0.065], (-0.04 * m, 0.03), 2, 1.3, sd + 1)
        out["tateioB" + side] = s
        s = Seg(220, skin, h=0.022, k=0.05, seed=sd + 16)
        s.ball((0, -0.14, 0), (0.12, 0.2, 0.06))
        for i in range(4):
            x = (i - 1.5) * 0.07
            finger(s, (x, -0.24, 0), (x * 3.0, -0.98 + abs(i - 1.4) * 0.1, -0.07), 0.034, 0.06, nail=(96, 80, 64))
        finger(s, (-0.08 * m, -0.1, 0), (-0.3 * m, -0.5, -0.1), 0.034, 0.03)
        out["tateioC" + side] = s
        s = Seg(130, felt_dark, h=0.045, seed=sd + 17)
        s.path([(0, 0.05, 0), (0, -1.2, 0.03), (0, -2.6, 0)], [0.28, 0.22, 0.19], k=0.06)
        pleats(s, 0.045, 3.6, (-0.3 * m, 0), sd)
        out["coxa" + side] = s
        s = Seg(140, skin_dark, h=0.035, seed=sd + 18)
        limb(s, 2.45, [0.18, 0.19, 0.13, 0.11, 0.12], (0, 0.07), 3, 1.15, sd)
        out["canela" + side] = s
        s = Seg(190, skin, h=0.03, k=0.08, seed=sd + 19)
        s.path([(0, 0.02, 0.05), (0, -0.12, -0.25), (0, -0.2, -0.62)], [0.14, 0.13, 0.12], k=0.08).ball((0, -0.16, 0.2), (0.12, 0.14, 0.2))
        for i in range(4):
            x = (i - 1.5) * 0.11
            s.path([(x * 0.7, -0.17, -0.5), (x * 1.3, -0.13, -0.82), (x * 1.6, -0.26, -1.16 + abs(i - 1) * 0.07)], [0.07, 0.068, 0.045], k=0.04)
        s.field(lambda P: P[:, 1] + 0.32, None, None, mode="cut", k=0.02, col=skin_dark)
        grime_low(s, 0.0, -0.3, (70, 58, 50), 0.8)
        out["pe" + side] = s
    for i, (name, col) in enumerate((("FL", felt), ("FR", felt), ("BL", felt_dark), ("BR", felt_dark))):
        s = Seg(260, col, h=0.045, k=0.05, seed=60 + i * 3)
        sheet(s, 0.85, 1.25, 3.7, 60 + i * 3, t=0.09, amp=0.1, freq=13, ragged=0.35, bulge=0.1)
        blotch(s, (58, 56, 46), 1.2, 0.6)
        grime_low(s, -1.8, -4.0, (48, 42, 36), 0.75)
        out["feltro" + name] = s
    return out


def plantonista():
    coat, shade, skin = (206, 200, 178), (182, 175, 153), (158, 138, 118)
    trouser, shoe, steel, sheet_col = (82, 86, 82), (44, 38, 35), (138, 146, 146), (214, 208, 190)
    stain, thread, brass = (122, 104, 74), (52, 34, 30), (168, 134, 70)
    out = {}

    def coat_seg(tris, col, seed, h=0.07):
        s = Seg(tris, col, h=h, k=0.22, seed=seed)
        return s

    s = coat_seg(230, shade, 1)
    s.ball((0, 0.1, 0), (1.15, 1.0, 0.86)).ball((0, -0.35, -0.1), (1.05, 0.7, 0.85))
    folds(s, 0.07, 4.2, 1, 1.6, y0=1, y1=-1)
    out["quadril"] = s
    s = coat_seg(230, coat, 2)
    s.ball((0, 0.7, 0.05), (1.18, 1.2, 0.95))
    folds(s, 0.085, 3.6, 2, 2.0, y0=1.7, y1=-0.4)
    s.path([(-1.1, 0.35, -0.42), (0, 0.22, -0.98), (1.1, 0.35, -0.42)], 0.07, k=0.05, col=shade)
    for y in (0.75, 1.3):
        s.ball((0.1, y, -0.93), (0.09, 0.09, 0.05), col=(90, 84, 70), k=0.02)
    blotch(s, stain, 0.8, 0.45)
    out["cintura"] = s
    # as costas rasgam a costura: vértebras aparecem no vão
    s = coat_seg(420, coat, 3)
    s.ball((0, 0.8, 0.2), (1.55, 1.4, 1.2)).ball((0, 1.3, 0.6), (1.1, 0.9, 0.85))
    s.field(lambda P: np.sqrt((P[:, 0] / 1.1) ** 2 * 16 + ((P[:, 1] - 0.9) / 1.25) ** 2 + ((P[:, 2] - 1.5) / 0.42) ** 2) * 0.27 - 0.27, None, None, mode="cut", k=0.06, col=(78, 62, 54))
    for i in range(6):
        s.ball((0, -0.05 + i * 0.4, 1.12 + 0.24 * math.sin((i + 1) / 7 * math.pi)), (0.15, 0.14, 0.2), col=skin, k=0.06)
    folds(s, 0.09, 3.1, 3, 2.4, y0=2, y1=-0.4)
    blotch(s, stain, 0.7, 0.5)
    out["costas"] = s
    s = coat_seg(460, coat, 4)
    s.ball((0, 0.45, 0.35), (1.6, 1.0, 1.2)).ball((-1.35, 0.35, 0.05), (0.75, 0.72, 0.78)).ball((1.35, 0.35, 0.05), (0.75, 0.72, 0.78)).ball((0, 0.9, 0.55), (0.9, 0.62, 0.75))
    s.path([(0, 1.5, 0.35), (0, 1.35, 1.12), (0, 0.4, 1.62), (0, -0.5, 1.5)], 0.05, mode="cut", k=0.08, col=(70, 56, 50))
    for i in range(6):
        t = i / 5
        y, z = 1.42 - 1.7 * t, 0.95 + 0.62 * math.sin(t * 2.0 + 0.55)
        s.path([(-0.2, y + 0.03, z), (0, y, z + 0.13), (0.2, y - 0.04, z)], 0.035, col=thread, k=0.015)
    folds(s, 0.1, 2.7, 4, 2.8, y0=1.4, y1=-0.8)
    blotch(s, stain, 0.7, 0.4, 3)
    out["corcova"] = s
    s = Seg(230, shade, h=0.05, k=0.08, seed=5)

    def collar(P):
        q = (P - np.array((0, 1.0, -0.4), F)) @ euler((-24, 0, 0)).astype(F)
        a = np.arctan2(q[:, 0], -q[:, 2])
        flare = 0.24 * smooth(0.25, -0.35, q[:, 1])
        r = np.sqrt((q[:, 0] / 0.78) ** 2 + (q[:, 2] / 0.68) ** 2) * 0.73 - 0.73 - flare
        open_front = 0.1 - np.abs(a) * 0.4
        e = np.stack([np.abs(r) - 0.05, np.abs(q[:, 1] + 0.05 * np.sin(a * 3)) - 0.33 + 0.3 * smooth(0.6, 0.0, np.abs(a))], 1)
        return np.maximum((np.sqrt((np.maximum(e, 0) ** 2).sum(1)) + np.minimum(e.max(1), 0) - 0.03) * 0.75, open_front)

    s.field(collar, (-1.15, 0.2, -1.6), (1.15, 1.7, 0.8))
    out["gola"] = s
    s = Seg(150, shade, h=0.04, k=0.04, seed=6)
    s.box((-0.95, -0.35, -1.02), (0.85, 0.9, 0.13), (6, 14, 4), r=0.05)
    for i, col in enumerate(((60, 70, 96), (120, 40, 34), (200, 196, 180))):
        s.path([(-1.2 + i * 0.17, -0.1, -1.1), (-1.18 + i * 0.17, 0.32 - 0.07 * i, -1.13)], 0.045, col=col, k=0.01)
    s.box((-0.86, -0.42, -1.12), (0.46, 0.3, 0.05), (6, 14, 4), r=0.02, col=(216, 206, 176))
    s.paint(lambda P, N: (0.8 * smooth(0.25, 0.75, fbm(P, 2.6, 8)) * smooth(-0.3, -0.8, P[:, 1]), (44, 40, 66)))
    out["bolso"] = s
    s = Seg(200, skin, h=0.045, k=0.12, seed=7)
    s.path([(0, -0.35, 0), (0, 0.45, 0.1), (0, 1.1, 0.02)], [0.52, 0.38, 0.42])
    for a in (-0.8, 0.8, -0.3, 0.3):
        s.path([(0.5 * math.sin(a), -0.3, -0.45 * math.cos(a)), (0.33 * math.sin(a), 1.0, -0.33 * math.cos(a))], [0.1, 0.07], k=0.08)
    for i in range(5):
        s.ball((0, -0.25 + i * 0.28, 0.42), (0.12, 0.1, 0.13), k=0.07)
    s.disp(lambda P: 0.03 * np.sin(P[:, 1] * 15 + fbm(P, 1.5, 2) * 4) + 0.03 * fbm(P, 4, 3))
    out["pescoco"] = s
    # crânio: pele gasta, órbitas fundas com um ponto úmido, orelhas repuxadas pelo elástico
    s = Seg(520, skin, h=0.036, k=0.12, seed=8)
    s.ball((0, 0.32, 0.02), (0.62, 0.74, 0.76)).ball((0, -0.28, -0.32), (0.4, 0.42, 0.42)).ball((0, 0.52, -0.6), (0.52, 0.13, 0.17), k=0.1)
    for x in (-1, 1):
        s.ball((x * 0.29, 0.3, -0.8), (0.21, 0.2, 0.26), mode="cut", k=0.08, col=(26, 14, 13))
        s.ball((x * 0.28, 0.27, -0.6), (0.1, 0.1, 0.08), col=(168, 158, 130), k=0.01)
        s.ball((x * 0.27, 0.27, -0.675), (0.035, 0.035, 0.03), col=(8, 8, 8), k=0.005)
        s.ball((x * 0.5, 0.04, -0.52), (0.16, 0.14, 0.18), k=0.12)
        s.ball((x * 0.68, 0.08, 0.05), (0.09, 0.27, 0.18), (0, x * 25, x * 8), k=0.06)
        s.ball((x * 0.73, 0.1, 0.0), (0.05, 0.15, 0.1), mode="cut", k=0.05, col=(84, 58, 50))
        for j in range(3):
            s.path([(x * 0.12, 0.13 - j * 0.07, -0.72 + j * 0.02), (x * 0.3, 0.06 - j * 0.09, -0.7 + j * 0.02), (x * 0.48, 0.12 - j * 0.07, -0.58)], 0.018, k=0.03, col=(134, 104, 94))
    s.ball((0, 0.16, -0.78), (0.1, 0.24, 0.13), k=0.1)
    s.disp(lambda P: 0.018 * np.sin(P[:, 1] * 46 + fbm(P, 2, 3) * 5) * smooth(0.45, 0.65, P[:, 1]) + 0.022 * fbm(P, 5, 4))
    blotch(s, (112, 74, 66), 2.2, 0.5)
    s.paint(lambda P, N: (0.75 * smooth(0.42, 0.2, np.sqrt((np.abs(P[:, 0]) - 0.29) ** 2 + (P[:, 1] - 0.28) ** 2)) * smooth(-0.35, -0.55, P[:, 2]) * (np.abs(P[:, 2] + 0.62) > 0.115), (84, 46, 44)))
    out["cranio"] = s
    s = Seg(220, (104, 134, 118), h=0.045, k=0.1, seed=9)
    s.ball((0, 0.7, 0.08), (0.72, 0.52, 0.8), (12, 0, 0)).ball((0.1, 0.95, 0.4), (0.45, 0.3, 0.42))
    s.path([(-0.7, 0.56, -0.05), (-0.4, 0.62, -0.62), (0, 0.66, -0.76), (0.4, 0.62, -0.62), (0.7, 0.56, -0.05)], 0.06, k=0.03, col=(84, 110, 98))
    s.field(lambda P: P[:, 1] - 0.52 + 0.12 * P[:, 2], None, None, mode="cut", k=0.05, col=(60, 74, 66))
    s.disp(lambda P: 0.03 * np.sin(angle(P) * 13 + fbm(P, 2, 4) * 2) + 0.03 * fbm(P, 3, 6))
    blotch(s, (70, 58, 44), 1.7, 0.6)
    out["touca"] = s
    # máscara: retalhos costurados que respiram para dentro da boca
    s = Seg(420, (214, 218, 206), h=0.032, k=0.05, seed=10)
    s.ball((0, -0.2, -0.45), (0.56, 0.5, 0.44), k=0.02)
    s.path([(-0.56, -0.02, -0.32), (0, 0.13, -0.88), (0.56, -0.02, -0.32)], 0.05, k=0.06)
    s.ball((0, -0.24, -1.0), (0.26, 0.17, 0.2), mode="cut", k=0.12, col=(150, 134, 116))
    s.disp(lambda P: 0.03 * np.sin((P[:, 1] + 0.08 * np.abs(P[:, 0])) * 30) * smooth(-0.55, -0.7, P[:, 2]) + 0.012 * fbm(P, 4, 2))
    for x in (-1, 1):
        s.path([(x * 0.5, 0.0, -0.35), (x * 0.72, 0.08, 0.1)], 0.03, col=(190, 184, 168), k=0.03)
        s.path([(x * 0.48, -0.4, -0.35), (x * 0.68, -0.08, 0.1)], 0.03, col=(190, 184, 168), k=0.03)
    stitches(s, [(-0.5, 0.0, -0.66), (-0.25, 0.09, -0.84), (0, 0.1, -0.91), (0.25, 0.08, -0.84), (0.5, 0.0, -0.66)], 0.034, 0.12, 0.08, thread)
    stitches(s, [(0.16, 0.05, -0.88), (0.2, -0.25, -0.87), (0.12, -0.58, -0.72)], 0.032, 0.11, 0.075, thread, up=(1, 0.2, 0))
    s.paint(lambda P, N: (0.85 * smooth(0.42, 0.1, np.sqrt(P[:, 0] ** 2 + (P[:, 1] + 0.32) ** 2) + 0.2 * noise(P, 4, 3)), (112, 66, 50)))
    out["mascara"] = s

    def ecg(P, length, axis=0):
        """Traçado: linha de base com batidas; morre no fim da tira."""
        v = P[:, 1] if axis == 0 else P[:, 0]
        u = P[:, 0] if axis == 0 else P[:, 1]
        beat = (v * 1.9) % 1.0
        wave = 0.1 * np.exp(-((beat - 0.5) / 0.045) ** 2) - 0.04 * np.exp(-((beat - 0.62) / 0.05) ** 2) + 0.025 * np.exp(-((beat - 0.25) / 0.07) ** 2)
        alive = smooth(-length * 0.92, -length * 0.55, v) if axis == 0 else 1
        return np.abs(u - wave * alive), np.minimum(np.abs(((u * 11) % 1) - 0.5), np.abs(((v * 11) % 1) - 0.5))

    paper = (232, 214, 196)
    s = Seg(120, paper, h=0.03, k=0.02, seed=11)
    R = euler((-6, 0, 9)).astype(F)
    c = np.array((0.02, -0.02, 0), F)

    def strip(P):
        q = (P - c) @ R
        shell = np.sqrt((q[:, 0] / 0.63) ** 2 + ((q[:, 2] + 0.42) / 0.55) ** 2) * 0.58 - 0.58
        e = np.stack([np.abs(shell) - 0.012, np.abs(q[:, 1] - 0.02 * np.sin(q[:, 0] * 7)) - 0.08], 1)
        return np.maximum((np.sqrt((np.maximum(e, 0) ** 2).sum(1)) + np.minimum(e.max(1), 0) - 0.02) * 0.8, q[:, 2] + 0.52)

    s.field(strip, (-0.75, -0.3, -1.05), (0.75, 0.3, -0.45))
    s.paint(lambda P, N: (0.55 * (ecg(P - c, 1, 1)[1] < 0.1), (206, 120, 110)))
    s.paint(lambda P, N: (ecg(P - c, 1, 1)[0] < 0.022, (24, 20, 28)))
    out["costura"] = s
    for name, w, length, rot, sd in (("tiraL", 0.32, 2.15, (4, 0, 3), 12), ("tiraR", 0.28, 1.4, (3, 8, -5), 13)):
        s = Seg(110, paper, h=0.03, k=0.02, seed=sd, hd=14)
        sheet(s, w, w * 0.96, length, sd, t=0.035, amp=0.05, freq=2.0, ragged=0.06, bulge=0.12)
        s.paint(lambda P, N: (0.5 * (ecg(P, 9)[1] < 0.09), (206, 120, 110)))
        s.paint(lambda P, N, length=length: (ecg(P, length)[0] < 0.02, (24, 20, 28)))
        grime_low(s, -length * 0.5, -length * 1.1, (140, 98, 66), 0.6)
        out[name] = s
    s = Seg(150, brass, h=0.025, k=0.02, seed=14, metal=0.8, rough=0.4)
    s.path([(0, -0.25 + 0.25 * math.cos(a), 0.25 * math.sin(a)) for a in np.linspace(0, 2 * math.pi, 17)], 0.035)
    out["argola"] = s
    s = Seg(260, brass, h=0.022, k=0.015, seed=15, metal=0.8, rough=0.45)
    for i, (rx, L, col) in enumerate(((-26, 0.72, brass), (-9, 0.8, (120, 120, 112)), (8, 0.7, brass), (24, 0.78, (96, 74, 56)))):
        R = euler((rx, 0, 6 - i * 4))
        at = lambda p: tuple(np.array((0.05 * (i - 1.5), -0.46, 0)) + R @ np.array(p))
        s.path([at((0, 0.1 * math.cos(a), 0.09 * math.sin(a))) for a in np.linspace(0, 2 * math.pi, 9)], 0.026, col=col)
        s.path([at((0, -0.08, 0)), at((0, -L, 0))], 0.028, col=col)
        s.box(at((0, -L + 0.07, 0.07)), (0.035, 0.14, 0.13), (rx, 0, 6 - i * 4), r=0.012, col=col)
    out["chaves"] = s
    # maca hospitalar
    rust = (112, 74, 52)

    def metal(s):
        blotch(s, rust, 1.6, 0.7, 5, 0.12)
        return s

    s = Seg(200, steel, h=0.06, k=0.03, seed=16, metal=0.7, rough=0.42)
    for x in (-1.18, 1.18):
        s.path([(x, 2.3, -2.75), (x, 2.3, 2.75)], 0.1)
    for z in (-2.75, -1.4, 0, 1.4, 2.75):
        s.path([(-1.18, 2.3, z), (1.18, 2.3, z)], 0.075)
    s.box((0, 2.33, 0), (2.2, 0.09, 5.3), r=0.03)
    out["estrado"] = metal(s)
    s = Seg(300, (112, 132, 120), h=0.06, k=0.05, seed=17, rough=0.5)

    def sag(q):
        q = q.copy()
        q[:, 1] += 0.1 * np.exp(-((q[:, 0] / 0.7) ** 2) - ((q[:, 2] + 0.2) / 1.7) ** 2) + 0.025 * fbm(q, 1.5, 6)
        return q

    s.box((0, 2.6, 0), (2.3, 0.42, 5.4), r=0.12, warp=sag)
    for z in (-1.35, 0.75):  # as duas correias do resgate
        s.path([(-1.2, 2.45, z), (-1.05, 2.86, z), (-0.25, 2.79, z + 0.05), (0.3, 2.8, z + 0.02), (1.05, 2.86, z), (1.2, 2.45, z)], 0.085, col=(86, 50, 34), k=0.02)
        s.box((0.28, 2.86, z), (0.3, 0.09, 0.3), r=0.03, col=brass, k=0.01)
    blotch(s, (74, 48, 38), 0.9, 0.6, 2, 0.1)
    out["colchao"] = s
    s = Seg(150, sheet_col, h=0.05, k=0.08, seed=18)
    s.ball((0, 2.95, 2.05), (0.82, 0.24, 0.52), (-6, 0, 0)).ball((0, 3.18, 2.05), (0.4, 0.13, 0.3), mode="cut", k=0.12)
    folds(s, 0.03, 8, 3, 1)
    blotch(s, (150, 118, 84), 1.4, 0.6)
    out["travesseiro"] = s
    s = Seg(70, steel, h=0.04, seed=19, metal=0.7, rough=0.4)
    s.path([(-1.2, 3.55, 2.95), (1.2, 3.55, 2.95)], 0.085).path([(-0.85, 3.55, 2.95), (0.85, 3.55, 2.95)], 0.11, col=(58, 54, 50), k=0.02)
    out["barraPuxador"] = metal(s)
    for name, x in (("suporteL", -1.12), ("suporteR", 1.12)):
        s = Seg(50, steel, h=0.04, seed=20 + x, metal=0.7, rough=0.4)
        s.path([(x, 2.25, 2.72), (x, 2.7, 2.92), (x, 3.55, 2.95)], 0.08)
        out[name] = metal(s)
    for name, x, m in (("travessaA", -0.75, 1), ("travessaB", 0.75, -1)):
        s = Seg(70, steel, h=0.05, seed=24 + m, metal=0.7, rough=0.4)
        s.path([(x, 0.62, -2.35 * m), (x, 2.2, 2.35 * m)], 0.08).path([(x, 0.62, -2.35 * m), (x + 0.3 * m, 0.62, -2.35 * m)], 0.07).ball((x, 1.41, 0), 0.13)
        s.path([(x * 1.4, 0.75, -2.4 * m), (-x * 1.4, 0.75, -2.4 * m)], 0.07).path([(x, 0.62, -2.35 * m), (x, 0.75, 2.4 * m)], 0.06)
        out[name] = metal(s)
    s = Seg(420, sheet_col, h=0.05, k=0.05, seed=26)

    def drape(P):
        """Lençol: cobre um volume que já não está inteiro ali embaixo."""
        x, y, z = P[:, 0], P[:, 1], P[:, 2] + 0.95
        body = 0.34 * np.exp(-((x / 0.42) ** 4) - ((z - 0.55) / 0.75) ** 4) + 0.26 * np.exp(-(((np.abs(x) - 0.22) / 0.2) ** 2)) * smooth(0.2, -0.3, z) * smooth(-1.75, -1.35, z)
        top = 0.02 + body + 0.03 * np.sin(x * 9 + fbm(P * np.array([1, 0, 1], F), 1.3, 3) * 4 + z * 2.2)
        e = np.stack([np.abs(x) - 1.24, np.abs(y - top) - 0.02, np.abs(z + 0.06 * np.sin(x * 4)) - 1.66], 1)
        return (np.sqrt((np.maximum(e, 0) ** 2).sum(1)) + np.minimum(e.max(1), 0) - 0.035) * 0.62

    s.field(drape, (-1.35, -0.15, -2.75), (1.35, 0.55, 0.85))
    s.paint(lambda P, N: (0.7 * smooth(0.75, 0.2, np.sqrt((P[:, 0] - 0.1) ** 2 + (P[:, 2] + 0.5) ** 2) + 0.35 * noise(P, 2.2, 4)), (128, 88, 62)))
    out["lencol"] = s
    s = Seg(160, sheet_col, h=0.045, k=0.05, seed=27)
    side = Seg(1, sheet_col, seed=27)
    sheet(side, 2.7, 2.6, 1.0, 27, t=0.05, amp=0.09, freq=8, ragged=0.16)
    inner = side.ops[0][1]
    s.field(lambda P: inner(np.stack([P[:, 2] + 1.05, P[:, 1], P[:, 0] - 1.27], 1)), (1.05, -1.25, -2.6), (1.55, 0.15, 0.5))
    grime_low(s, -0.5, -1.15, (132, 108, 80), 0.6)
    out["barraLencol"] = s
    for side_name, m in (("L", -1), ("R", 1)):
        sd = 30 + 7 * m
        s = coat_seg(210, coat, sd, 0.06)
        sleeve(s, 2.7, 0.56, 0.44, sd, amp=0.075, freq=4.6, hollow=0, tail=0.1)
        s.ball((0, 0, 0), (0.6, 0.62, 0.6))
        blotch(s, stain, 0.9, 0.4)
        out["braco" + side_name] = s
        s = Seg(230, shade, h=0.05, k=0.08, seed=sd + 1)
        s.path([(0, -1.9, 0), (0, -2.75, 0)], [0.2, 0.17], col=skin, k=0.02)
        t = Seg(1, shade, seed=sd + 1)
        sleeve(t, 1.95, 0.46, 0.42, sd + 1, amp=0.06, freq=6, hollow=0.5, tail=0.02)
        s.ops = t.ops + s.ops
        s._grow([t.lo, t.hi], 0)
        grime_low(s, -1.2, -2.3, stain, 0.7)
        out["antebraco" + side_name] = s
        s = Seg(170, skin, h=0.035, k=0.1, seed=sd + 2)
        s.path([(0, 0.1, 0), (0, -0.25, 0.02)], [0.18, 0.26]).ball((0, -0.45, 0), (0.4, 0.42, 0.18))
        for i in range(4):
            s.path([((i - 1.5) * 0.1, -0.1, 0.1), ((i - 1.5) * 0.2, -0.8, 0.1)], 0.045, k=0.05)
            s.ball(((i - 1.5) * 0.2, -0.78, 0.04), 0.11, k=0.05)
        s.disp(lambda P: 0.025 * fbm(P, 4, 3))
        blotch(s, (120, 78, 70), 2.2, 0.5)
        out["mao" + side_name] = s
        s = Seg(330, skin, h=0.026, k=0.05, seed=sd + 3)
        for i in range(4):
            x = (i - 1.5) * 0.2
            finger(s, (x, 0.04, 0.02), (x * 1.12, -0.92 + abs(i - 1.4) * 0.09, -0.18), 0.095, 0.1, nail=(112, 98, 76))
        finger(s, (-0.36 * m, 0.42, -0.05), (-0.58 * m, -0.24, -0.26), 0.1, 0.05, nail=(112, 98, 76))
        out["dedos" + side_name] = s
        s = Seg(150, trouser, h=0.06, k=0.08, seed=sd + 4)
        sleeve(s, 2.4, 0.55, 0.42, sd + 4, amp=0.06, freq=4.5, hollow=0)
        out["coxa" + side_name] = s
        s = Seg(170, trouser, h=0.05, k=0.08, seed=sd + 5)
        sleeve(s, 2.05, 0.41, 0.36, sd + 5, amp=0.06, freq=6.5, hollow=0.3, tail=0.1)
        s.path([(0, -1.9, 0), (0, -2.4, 0)], [0.17, 0.15], col=(40, 36, 36), k=0.02)
        grime_low(s, -1.3, -2.3, (52, 44, 36), 0.7)
        out["canela" + side_name] = s
        s = Seg(170, shoe, h=0.04, k=0.12, seed=sd + 6, rough=0.45)
        s.ball((0, 0.02, 0.05), (0.3, 0.32, 0.4)).ball((0, -0.12, -0.72), (0.38, 0.26, 0.56)).path([(0, 0.1, 0.02), (0, -0.05, -0.55)], [0.26, 0.24])
        s.field(lambda P: P[:, 1] + 0.3, None, None, mode="cut", k=0.02)
        s.box((0, -0.29, -0.42), (0.66, 0.1, 1.55), r=0.05, col=(24, 21, 20), k=0.02)
        s.disp(lambda P: 0.018 * np.sin(P[:, 2] * 22) * smooth(-0.2, -0.4, P[:, 2]) * smooth(-0.75, -0.55, P[:, 2]))
        out["sapato" + side_name] = s
        for part, col, w0, w1, L in (("abaF", coat, 1.15, 1.45, 3.35), ("abaB", shade, 1.35, 1.65, 3.55)):
            s = Seg(230, col, h=0.055, k=0.05, seed=sd + (8 if part == "abaF" else 12))
            sheet(s, w0, w1, L, s.seed, t=0.07, amp=0.1, freq=5.5, ragged=0.18, bulge=0.22)
            blotch(s, stain, 1.0, 0.5)
            grime_low(s, -1.9, -3.7, (96, 78, 56), 0.75)
            out[part + side_name] = s
    for i in range(1, 5):
        s = Seg(100, (44, 43, 42), h=0.035, k=0.02, seed=50 + i)
        s.path([(-0.05, 0.24 * math.cos(a), 0.24 * math.sin(a)) for a in np.linspace(0, 2 * math.pi, 17)], 0.085)
        s.path([(0.05, 0.24 * math.cos(a), 0.24 * math.sin(a)) for a in np.linspace(0, 2 * math.pi, 17)], 0.085)
        s.path([(-0.06, 0, 0), (0.06, 0, 0)], 0.2, col=steel).path([(-0.17, 0, 0), (0.17, 0, 0)], 0.06, col=steel)
        s.path([(-0.17, 0, 0), (-0.17, 0.36, -0.1), (0, 0.42, -0.12), (0.17, 0.36, -0.1), (0.17, 0, 0)], 0.045, col=steel)
        out[f"roda{i}"] = s
    return out


def observado():
    """Uma fotografia de gente: volume modelado cheio e depois achatado; a luz está impressa na pele, vinda do lado errado."""
    black, coat, silver, grey, border = (40, 39, 41), (62, 61, 63), (206, 204, 196), (164, 161, 154), (226, 220, 202)
    out = {}
    light = np.array([-0.62, 0.55, -0.56], F)

    def flat(tris, col, seed, h=0.05, zs=0.09, zoff=0.0, k=0.12, rim=True, contrast=1.0):
        s = Seg(tris, col, h=h, k=k, seed=seed, zs=zs, zoff=zoff, hd=5)

        def printed(P, N):
            lit = np.clip(N @ light, 0, 1)
            shade = np.clip(1 - (0.2 + 1.0 * lit) * contrast, 0, 0.85)
            return shade * (N[:, 2] < 0.2), (12, 11, 14)

        s.paint(printed)
        if rim:  # borda branca de papel recortado
            s.paint(lambda P, N: (smooth(0.3, 0.12, np.abs(N[:, 2]) + 0.12 * noise(P, 5, seed)), border))
        s.paint(lambda P, N: (0.65 * smooth(0.42, 0.7, fbm(P, 1.3, seed + 31)), (150, 118, 72)))
        s.paint(lambda P, N: (0.9 * smooth(0.25, 0.4, N[:, 2]), (176, 164, 138)))  # verso: papel amarelado
        return s

    def tear(s, amp=0.12):
        return s.disp(lambda P: amp * noise(P * np.array([1, 1, 0.1], F), 2.3, s.seed) + amp * 0.5 * noise(P * np.array([1, 1, 0.1], F), 7, s.seed))

    s = flat(150, coat, 1)
    s.ball((0, 0, 0), (0.95, 0.82, 0.55))
    out["quadril"] = tear(s, 0.05)
    s = flat(220, coat, 2, zoff=0.012)
    s.ball((0, 0.35, 0), (1.18, 1.4, 0.62))
    for i in range(5):
        s.path([(-1.1, 0.9 - i * 0.42, -0.2), (0, 0.55 - i * 0.36, -0.62), (1.1, 1.0 - i * 0.45, -0.2)], 0.09, k=0.12)
    out["tronco"] = tear(s, 0.05)
    s = flat(420, coat, 3)
    s.path([(-2.3, 0.05, 0), (-1.3, 0.42, 0), (0, 0.55, 0), (1.3, 0.42, 0), (2.3, 0.05, 0)], [0.42, 0.5, 0.45, 0.5, 0.42]).ball((-1.1, 0, 0), (1.35, 0.72, 0.6)).ball((1.1, 0, 0), (1.35, 0.72, 0.6))
    for m in (-1, 1):
        s.path([(m * 2.2, 0.35, -0.3), (m * 1.5, -0.4, -0.55), (m * 1.2, -0.9, -0.4)], 0.09, k=0.14)
        s.path([(m * 1.9, 0.42, -0.35), (m * 1.0, 0.0, -0.6), (m * 0.8, -0.6, -0.55)], 0.08, k=0.14)
    out["ombros"] = tear(s, 0.06)
    s = flat(300, black, 4, zoff=0.004, zs=0.1)
    s.ball((-0.8, -0.45, 0), (0.98, 1.15, 0.62)).ball((0.8, -0.45, 0), (0.98, 1.15, 0.62)).ball((0, -0.6, 0), (0.8, 1.05, 0.5))
    for m in (-1, 1):  # lapelas
        s.path([(m * 0.42, 0.6, -0.55), (m * 0.72, 0.05, -0.72), (m * 0.2, -1.2, -0.6)], [0.13, 0.24, 0.1], k=0.06, col=coat)
    out["peito"] = s
    s = flat(110, silver, 5, zoff=-0.052, rim=False)
    s.path([(0, 0.55, 0), (0, -0.3, 0), (0, -1.5, 0)], [0.36, 0.3, 0.08], k=0.04)
    s.disp(lambda P: 0.03 * np.sin(P[:, 0] * 26 + P[:, 1] * 3))
    out["camisa"] = s
    s = flat(80, black, 6, zoff=-0.085, rim=False)
    s.path([(0, 0.42, 0), (0, 0.3, 0)], [0.13, 0.08], k=0.02).path([(0, 0.25, 0), (0.02, -1.1, 0), (0.0, -1.45, 0)], [0.07, 0.14, 0.02], k=0.02)
    out["gravata"] = s
    s = flat(90, grey, 7, zoff=-0.01)
    s.path([(0, -0.4, 0), (0, 0.2, 0), (0, 0.7, 0)], [0.36, 0.25, 0.27])
    for x in (-0.12, 0.12):
        s.path([(x * 0.6, -0.35, -0.3), (x * 1.6, 0.55, -0.22)], 0.05, k=0.05)
    out["pescoco"] = s

    # rosto: lente côncava. Feições impressas do avesso no fundo do poço, varridas em círculo
    def dish(rx, ry, depth, thick, z, seed, col, tris, rays):
        s = Seg(tris, col, h=0.045, k=0.02, seed=seed, zs=0.16, zoff=0, hd=9)

        def fn(P):
            r = np.sqrt((P[:, 0] / rx) ** 2 + ((P[:, 1] - 0.85) / ry) ** 2)
            a = np.arctan2(P[:, 0], P[:, 1] - 0.85)
            bowl = z + depth * (1 - np.clip(r, 0, 1.2) ** 2) + rays * np.sin(a * 24 + 3 * np.sin(r * 5)) * smooth(0.25, 0.9, r)
            edge = (r - 1) * min(rx, ry) + 0.035 * noise(P * np.array([1, 1, 0], F), 3.1, seed)
            e = np.stack([edge, np.abs(P[:, 2] - bowl) - thick], 1)
            return (np.sqrt((np.maximum(e, 0) ** 2).sum(1)) + np.minimum(e.max(1), 0) - 0.05) * 0.6

        s.field(fn, (-rx - 0.1, 0.75 - ry, z - 0.35), (rx + 0.1, 0.95 + ry, z + depth + 0.35))
        return s

    def smear(P):
        r = np.sqrt((P[:, 0] / 1.0) ** 2 + ((P[:, 1] - 0.85) / 1.2) ** 2)
        a = np.arctan2(P[:, 0], P[:, 1] - 0.85)
        ring = noise(np.stack([np.cos(a) * 1.2, np.sin(a) * 1.2, r * 9], 1).astype(F), 1.0, 9)
        return r, a, ring

    def portrait(P, N):
        x, y = P[:, 0], P[:, 1] - 0.85
        eyes = np.exp(-(((np.abs(x) - 0.36) / 0.2) ** 2) - ((y - 0.18 - 0.05 * np.abs(x)) / 0.13) ** 2)
        mouth = np.exp(-((x / 0.3) ** 2) - ((y + 0.5 + 0.12 * x * x) / 0.06) ** 2)
        nose = 0.5 * np.exp(-(((x - 0.06) / 0.08) ** 2) - ((y + 0.12) / 0.22) ** 2)
        r, a, ring = smear(P)
        return np.clip(np.maximum(np.maximum(eyes, mouth), nose) * 1.1 + 0.18 * ring + 0.55 * smooth(0.75, 1.0, r), 0, 0.92), (10, 9, 12)

    s = dish(1.2, 1.4, 0.95, 0.07, -0.72, 8, (214, 211, 202), 420, 0.02)
    s.paint(portrait)
    s.paint(lambda P, N: (0.9 * smooth(0.95, 1.0, smear(P)[0]) * smooth(-0.3, 0.2, noise(P, 4, 2)), border))
    s.paint(lambda P, N: (0.92 * smooth(0.2, 0.5, N[:, 2]), (170, 158, 132)))
    out["aro"] = s

    def ringseg(rx, ry, width, z, seed, col, tris):
        s = Seg(tris, col, h=0.035, k=0.02, seed=seed, zs=0.16)

        def fn(P):
            q = np.sqrt((P[:, 0] / rx) ** 2 + ((P[:, 1] - 0.85) / ry) ** 2)
            e = np.stack([np.abs(q - 1) * min(rx, ry) - width, np.abs(P[:, 2] - z) - 0.06], 1)
            return (np.sqrt((np.maximum(e, 0) ** 2).sum(1)) + np.minimum(e.max(1), 0) - 0.045) * 0.8

        s.field(fn, (-rx - 0.2, 0.65 - ry, z - 0.2), (rx + 0.2, 1.05 + ry, z + 0.2))
        return s

    out["anel1"] = ringseg(1.14, 1.34, 0.03, -0.72, 9, (52, 50, 52), 130)
    out["anel2"] = ringseg(0.82, 0.98, 0.012, -0.3, 10, (120, 116, 110), 120)
    s = Seg(120, (22, 22, 26), h=0.035, k=0.05, seed=11, zs=0.16, zoff=0.0, rough=0.08)
    s.ball((0, 0, 0.14), (0.34, 0.4, 0.16)).ball((0, 0, -0.14), (0.3, 0.36, 0.22), mode="cut", k=0.05, col=(6, 6, 8))
    out["vidro"] = s
    s = Seg(40, (236, 240, 240), h=0.025, k=0.02, seed=12, zs=0.4, zoff=-0.01, rough=0.1)
    s.ball((0.1, 0.13, 0), (0.07, 0.085, 0.09))
    out["ponto"] = s
    for name, x, w, L, tilt, sd in (("abaL", -0.5, 1.35, 3.35, -7, 13), ("abaR", 0.55, 1.25, 3.0, 9, 14)):
        s = flat(200, coat, sd, zoff=0.022)
        R = euler((0, 0, tilt)).astype(F)
        base = np.array((x, 0.35, 0), F)
        part = Seg(1, coat, seed=sd)
        sheet(part, w * 0.85, w * 1.15, L, sd, t=0.28, amp=0.22, freq=7, ragged=0.6, bulge=0.2)
        inner = part.ops[0][1]
        s.field(lambda P, base=base, R=R, inner=inner: inner((P - base) @ R), (x - 1.3, 0.35 - L - 0.8, -0.8), (x + 1.3, 0.6, 0.9))
        out[name] = s
    for side, m in (("L", -1), ("R", 1)):
        sd = 20 + m * 4
        s = flat(170, coat, sd, zoff=0.008)
        s.path([(0, 0.05, 0), (0.05 * m, -1.1, 0), (0, -2.45, 0)], [0.46, 0.38, 0.32])
        folds(s, 0.09, 5, sd, 2, y1=-2.4)
        out["braco" + side] = tear(s, 0.04)
        s = flat(170, black, sd + 1, zoff=0.002)
        s.path([(0, 0.05, 0), (0, -1.0, 0), (0, -2.0, 0)], [0.33, 0.27, 0.25])
        folds(s, 0.07, 6, sd + 1, 2, y1=-2.2)
        s.path([(0, -1.95, 0), (0, -2.08, 0)], 0.25, col=silver, k=0.02)
        s.path([(0, -2.0, 0), (0, -2.35, 0)], 0.15, col=grey, k=0.02)
        out["antebraco" + side] = s
        s = flat(110, grey, sd + 2, zoff=-0.006, h=0.035, k=0.06)
        s.ball((0, -0.32, 0), (0.33, 0.42, 0.3))
        for i in range(4):
            s.path([((i - 1.5) * 0.08, -0.05, -0.2), ((i - 1.5) * 0.17, -0.6, -0.2)], 0.05, k=0.05)
        s.path([(-0.24 * m, -0.25, 0), (-0.52 * m, -0.6, -0.05), (-0.6 * m, -0.92, -0.05)], [0.1, 0.08, 0.05], k=0.05)
        out["mao" + side] = s
        for i in range(1, 5):
            s = flat(46, grey, sd + 3 + i, zoff=-0.004, h=0.026, zs=0.24, k=0.05)
            finger(s, (0, 0.05, 0), (0, -1.12 + abs(i - 2.4) * 0.12, 0), 0.078, 0.0, nail=silver)
            out[f"dedo{side}{i}"] = s
        s = flat(150, black, sd + 9, zoff=0.006)
        s.path([(0, 0.15, 0), (0, -1, 0), (0, -2.05, 0)], [0.42, 0.36, 0.3])
        folds(s, 0.08, 4.5, sd + 9, 2, y1=-2)
        out["coxa" + side] = s
        s = flat(130, black, sd + 10, zoff=0.002)
        s.path([(0, 0.05, 0), (0, -0.9, 0), (0, -1.72, 0)], [0.31, 0.25, 0.24])
        folds(s, 0.07, 6, sd + 10, 2, y1=-1.7)
        out["canela" + side] = s
        s = flat(90, black, sd + 11, zoff=-0.006, h=0.04)
        s.ball((0.08 * m, 0.0, 0), (0.42, 0.17, 0.3)).ball((0, 0.12, 0), (0.24, 0.18, 0.3))
        s.field(lambda P: P[:, 1] + 0.14, None, None, mode="cut", k=0.02)
        out["sapato" + side] = s
    return out
