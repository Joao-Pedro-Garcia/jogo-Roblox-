"""Escultura por campo de distância (SDF): cada segmento é uma soma de formas suaves, cortes, pregas e ruído,
convertida em malha fechada pelo OpenVDB do Blender. Coordenadas da JUNTA na convenção do Roblox:
X direita, Y para cima, -Z frente, em studs. Tudo é determinístico (sementes fixas)."""
import math

import numpy as np

F = np.float32
_LATTICE = np.random.default_rng(20261225).random((32, 32, 32)).astype(F)


def noise(P, freq, seed=0.0):
    """Ruído de valor, -1..1, período de 32 células."""
    Q = P * F(freq) + F(seed) * np.array([1.37, 2.11, 0.73], F)
    base = np.floor(Q)
    t = Q - base
    t = t * t * (3 - 2 * t)
    i = base.astype(np.int64) & 31
    j = (i + 1) & 31
    L = _LATTICE
    x0, y0, z0 = i[:, 0], i[:, 1], i[:, 2]
    x1, y1, z1 = j[:, 0], j[:, 1], j[:, 2]
    tx, ty, tz = t[:, 0], t[:, 1], t[:, 2]
    a = L[x0, y0, z0] * (1 - tx) + L[x1, y0, z0] * tx
    b = L[x0, y1, z0] * (1 - tx) + L[x1, y1, z0] * tx
    c = L[x0, y0, z1] * (1 - tx) + L[x1, y0, z1] * tx
    d = L[x0, y1, z1] * (1 - tx) + L[x1, y1, z1] * tx
    return ((a * (1 - ty) + b * ty) * (1 - tz) + (c * (1 - ty) + d * ty) * tz) * 2 - 1


def fbm(P, freq, seed=0.0, octaves=3):
    total, amp = 0, 0.55
    for n in range(octaves):
        total = total + noise(P, freq * 2.03**n, seed + 7.7 * n) * amp
        amp *= 0.5
    return total


def smooth(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def euler(rot):
    """CFrame.Angles(X, Y, Z) do Roblox em graus: Rx * Ry * Rz."""
    x, y, z = (math.radians(v) for v in rot)
    cx, sx, cy, sy, cz, sz = math.cos(x), math.sin(x), math.cos(y), math.sin(y), math.cos(z), math.sin(z)
    rx = np.array([[1, 0, 0], [0, cx, -sx], [0, sx, cx]])
    ry = np.array([[cy, 0, sy], [0, 1, 0], [-sy, 0, cy]])
    rz = np.array([[cz, -sz, 0], [sz, cz, 0], [0, 0, 1]])
    return rx @ ry @ rz


class Seg:
    """Um segmento rígido. `h` = tamanho do voxel; `tris` = triângulos na malha de jogo; `zs` = achatamento em Z."""

    def __init__(self, tris, col, h=0.05, k=0.1, seed=1.0, zs=1.0, zoff=0.0, hd=6.0, rough=0.75, metal=0.0):
        self.tris, self.col, self.h, self.k, self.seed = tris, np.array(col, F), h, k, seed
        self.zs, self.zoff, self.hd, self.rough, self.metal = zs, zoff, hd, rough, metal
        self.ops, self.paints = [], []
        self.lo, self.hi = np.full(3, 1e9), np.full(3, -1e9)
        self.gloss = []

    def _grow(self, points, r):
        points = np.atleast_2d(points)
        self.lo = np.minimum(self.lo, points.min(0) - r)
        self.hi = np.maximum(self.hi, points.max(0) + r)

    def _add(self, fn, col, k, mode):
        self.ops.append((mode, fn, np.array(self.col if col is None else col, F), self.k if k is None else k))
        return self

    def field(self, fn, lo, hi, col=None, k=None, mode="add"):
        if mode == "add":
            self._grow([lo, hi], 0)
        return self._add(fn, col, k, mode)

    def ball(self, c, r, rot=None, col=None, k=None, mode="add"):
        c, r = np.array(c, F), np.array(r if np.ndim(r) else (r, r, r), F)
        R = None if rot is None else euler(rot).astype(F)
        if mode == "add":
            reach = r if R is None else np.sqrt(((np.abs(R) * r) ** 2).sum(1))
            self._grow([c - reach, c + reach], 0)

        def fn(P):
            q = P - c
            if R is not None:
                q = q @ R
            a = np.sqrt(((q / r) ** 2).sum(1))
            b = np.sqrt(((q / (r * r)) ** 2).sum(1))
            return a * (a - 1) / np.maximum(b, 1e-6)

        return self._add(fn, col, k, mode)

    def path(self, pts, radii, col=None, k=None, mode="add"):
        """Tubo de raio variável ao longo de uma polilinha."""
        pts = np.array(pts, F)
        radii = np.full(len(pts), radii, F) if np.ndim(radii) == 0 else np.array(radii, F)
        if mode == "add":
            self._grow(pts, float(radii.max()))

        def fn(P):
            best = None
            for a, b, ra, rb in zip(pts[:-1], pts[1:], radii[:-1], radii[1:]):
                ab = b - a
                t = np.clip(((P - a) @ ab) / max(float(ab @ ab), 1e-9), 0, 1)
                d = np.sqrt(((P - a - t[:, None] * ab) ** 2).sum(1)) - (ra + (rb - ra) * t)
                best = d if best is None else np.minimum(best, d)
            return best

        return self._add(fn, col, k, mode)

    def box(self, c, size, rot=None, r=0.04, col=None, k=None, mode="add", warp=None):
        c, half = np.array(c, F), np.array(size, F) / 2 - r
        R = euler(rot or (0, 0, 0)).astype(F)
        if mode == "add":
            reach = np.abs(R) @ (half + r)
            self._grow([c - reach, c + reach], 0.02 if warp is None else 0.15)

        def fn(P):
            q = (P - c) @ R
            if warp is not None:
                q = warp(q)
            e = np.abs(q) - half
            return np.sqrt((np.maximum(e, 0) ** 2).sum(1)) + np.minimum(e.max(1), 0) - r

        return self._add(fn, col, k, mode)

    def disp(self, fn):
        """Desloca o que já foi construído: positivo cava, negativo incha."""
        return self._add(fn, None, 0, "disp")

    def paint(self, fn):
        """fn(P, N) -> (máscara 0..1, cor)"""
        self.paints.append(fn)
        return self

    def eval(self, P, color=False):
        P = np.asarray(P, F)
        d = np.full(len(P), 1e3, F)
        C = np.tile(self.col, (len(P), 1)) if color else None
        for mode, fn, col, k in self.ops:
            if mode == "disp":
                d = d + fn(P)
                continue
            n = fn(P)
            if mode == "cut":
                n = -n
                t = np.clip(0.5 - 0.5 * (d - n) / k, 0, 1) if k else (n > d).astype(F)
                d = d + (n - d) * t + k * t * (1 - t)
                w = t
            else:
                t = np.clip(0.5 + 0.5 * (d - n) / k, 0, 1) if k else (n < d).astype(F)
                gap = np.clip(0.5 + 0.5 * (d - n) / max(k * 0.45, 1e-3), 0, 1)
                d = d + (n - d) * t - k * t * (1 - t)
                w = gap
            if color:
                C += (col - C) * w[:, None]
        return (d, C) if color else d

    def gradient(self, P, eps):
        out = np.empty((len(P), 3), F)
        lap = np.zeros(len(P), F)
        for axis in range(3):
            step = np.zeros(3, F)
            step[axis] = eps
            a, b = self.eval(P + step), self.eval(P - step)
            out[:, axis] = a - b
            lap += a + b
        lap = (lap / 6 - self.eval(P)) / eps
        n = np.sqrt((out**2).sum(1, keepdims=True))
        return out / np.maximum(n, 1e-9), lap

    def mesh(self):
        """Malha densa em espaço de modelo (Z ainda não achatado): vértices, quads."""
        import openvdb

        h = self.h
        lo = self.lo - 0.12 - 2 * h
        dims = np.ceil((self.hi + 0.12 + 2 * h - lo) / h).astype(int) + 1
        axes = [lo[a] + np.arange(dims[a]) * h for a in range(3)]
        G = np.stack(np.meshgrid(*axes, indexing="ij"), -1).reshape(-1, 3).astype(F)
        d = np.concatenate([self.eval(G[i : i + 400000]) for i in range(0, len(G), 400000)])
        d = d.reshape(dims)
        # borda sempre fora: garante malha fechada mesmo se uma forma encostar no limite
        for axis in range(3):
            edge = [slice(None)] * 3
            for side in (0, -1):
                edge[axis] = side
                d[tuple(edge)] = np.maximum(d[tuple(edge)], h)
        grid = openvdb.FloatGrid(background=9.0)
        grid.copyFromArray(np.clip(d, -4 * h, 4 * h))
        points, quads = grid.convertToQuads(0.0)
        return points.astype(F) * h + lo.astype(F), quads

    def shade(self, V, low=False):
        """Cor (0..1 sRGB) e normal por vértice: cor das formas + pintura + oclusão + arestas gastas + encardido."""
        eps = max(self.h * (1.1 if low else 0.8), 0.02)
        N, lap = self.gradient(V, eps)
        _, C = self.eval(V, True)
        C = C / 255
        for fn in self.paints:
            mask, col = fn(V, N)
            C = C + (np.asarray(col, F) / 255 - C) * np.asarray(mask, F)[:, None]
        ao = np.zeros(len(V), F)
        for dist, weight in ((0.06, 0.4), (0.16, 0.34), (0.4, 0.26)):
            ao += weight * np.clip(1 - self.eval(V + N * dist) / dist, 0, 1)
        cavity = np.clip(lap * 1.6, -0.35, 0.35)
        grime = fbm(V, 1.6, self.seed + 40) * 0.16 + fbm(V, 6.5, self.seed + 60, 2) * 0.1
        tone = (1 - 0.82 * ao) * (1 + cavity) * (1 + grime) * (0.93 + 0.07 * N[:, 1])
        C = np.clip(C * tone[:, None], 0, 1)
        # a sombra puxa para o frio esverdeado, o relevo para o quente: evita cinza chapado
        warm = np.clip(ao * 0.5, 0, 0.4)[:, None]
        C = C * (1 - warm) + C * np.array([0.86, 0.98, 0.94], F) * warm
        if self.zs != 1:
            N = N / np.array([1, 1, self.zs], F)
            N /= np.maximum(np.sqrt((N**2).sum(1, keepdims=True)), 1e-9)
        return N, C

    def place(self, V):
        out = V.copy()
        out[:, 2] = out[:, 2] * self.zs + self.zoff
        return out


# ---------------------------------------------------------------- anatomia e materiais


def angle(P, cx=0.0, cz=0.0):
    return np.arctan2(P[:, 0] - cx, P[:, 2] - cz)


def limb(s, L, radii, bow=(0, 0), tendons=3, knob=1.15, seed=0.0, tendon=0.32, tail=0.1):
    """Membro de pele sobre osso, da junta (0,0,0) até (0,-L,0): saliência óssea, ventre muscular, tendões."""
    n = len(radii)
    ts = np.linspace(0, 1, n)
    arc = np.sin(ts * math.pi)
    pts = [(bow[0] * a, 0.04 - t * (L + tail), bow[1] * a) for t, a in zip(ts, arc)]
    s.path(pts, radii, k=0.12)
    s.ball((0, 0, 0), radii[0] * knob)
    s.ball((0.18 * radii[0], -0.02, radii[0] * 0.45), radii[0] * 0.72)
    s.ball((0, -L, 0.12 * radii[-1]), radii[-1] * knob)
    mid = max(radii)
    for i in range(tendons):
        a = seed + i * 2 * math.pi / tendons
        ca, sa = math.cos(a), math.sin(a)
        line = [
            (bow[0] * b + ca * r * 0.8, -t * L, bow[1] * b + sa * r * 0.8)
            for t, b, r in zip(ts, arc, radii)
        ]
        s.path(line, mid * tendon, k=0.05 + mid * 0.12)
    s.disp(lambda P: 0.07 * mid * np.sin(angle(P) * 7 + seed + P[:, 1] * 0.8) + 0.12 * mid * fbm(P, 2.2 / max(mid, 0.2), seed))
    return s


def finger(s, base, tip, r, curl=0.12, col=None, nail=(92, 78, 62), knuckle=1.25, side=0.0):
    """Dedo com nós e unha, curvado para a palma (-Z)."""
    base, tip = np.array(base, F), np.array(tip, F)
    pts, rad = [], []
    for t, w in ((0, 1.15), (0.2, 0.86), (0.4, knuckle), (0.55, 0.78), (0.72, knuckle * 0.92), (0.88, 0.72), (1, 0.5)):
        p = base + (tip - base) * t
        p = p + np.array([side * math.sin(t * math.pi), 0, curl * math.sin(t * math.pi) - 0.0 * t], F)
        pts.append(p)
        rad.append(r * w)
    s.path(pts, rad, col=col, k=r * 0.8)
    ax = (tip - base) / np.linalg.norm(tip - base)
    s.path([tip - ax * r * 0.8 + np.array([0, 0, r * 0.35], F), tip + ax * r * 1.5], [r * 0.42, r * 0.1], col=nail, k=r * 0.2)
    return s


def folds(s, amp, freq, seed=0.0, slant=1.2, top=1.0, bottom=1.0, y0=0.0, y1=-2.5):
    """Dobras de tecido puxado: cristas diagonais irregulares, mais fortes nas pontas."""

    def fn(P):
        warp = fbm(P, 0.9, seed) * 2.6
        a = angle(P)
        wave = np.sin(P[:, 1] * freq + slant * np.sin(a + seed) * 2 + warp)
        ridge = 1 - 2 * np.sqrt(np.abs(wave))
        t = np.clip((P[:, 1] - y0) / (y1 - y0), 0, 1)
        weight = 0.45 + 0.55 * (top * (1 - smooth(0, 0.4, t)) + bottom * smooth(0.55, 1, t))
        return -amp * ridge * weight + amp * 0.7 * fbm(P, 3.0, seed + 5)

    return s.disp(fn)


def sleeve(s, L, r0, r1, seed, amp=0.05, freq=7.0, ry=1.0, hollow=0.5, tail=0.15, elbow=1.0, col=None):
    """Manga ou perna de calça: tubo largo, dobrado, com a ponta aberta."""
    mid = (r0 + r1) / 2 * 0.98
    s.path([(0, 0.08, 0), (0, -L * 0.5, 0.03), (0, -L - tail, 0)], [r0, mid, r1], k=0.05, col=col)
    folds(s, amp, freq, seed, y1=-L - tail, bottom=elbow)
    if hollow:
        inner = r1 * 0.8
        dark = tuple(c * 0.25 for c in s.col)
        s.path([(0, -L - tail - r1 * 1.4, 0), (0, -L - tail - r1 + hollow * 0.2, 0)], [inner * 1.25, inner], mode="cut", col=dark, k=0.03)
        s.field(lambda P: P[:, 1] + L + tail + r1 * 0.15, None, None, mode="cut", k=0.03, col=dark)
    return s


def sheet(s, w0, w1, height, seed, t=0.05, amp=0.1, freq=6.0, ragged=0.22, top=0.05, bulge=0.12, col=None, y0=0.0):
    """Pano pendurado com pregas que abrem para baixo e barra esfiapada."""
    reach = max(w0, w1) / 2

    def fn(P):
        x, y, z = P[:, 0], P[:, 1] - y0, P[:, 2]
        k = np.clip(-y / height, 0, 1)
        half = (w0 + (w1 - w0) * k) / 2
        flat = np.stack([x, y * 0.35, np.zeros_like(x)], 1)
        wobble = fbm(flat, 1.1, seed)
        wave = np.sin(x * freq + seed * 3 + wobble * 2.2)
        zoff = (0.35 + 0.65 * k) * amp * (wave + 0.35 * np.sin(x * freq * 2.3 + seed)) + bulge * np.sin(k * math.pi) * wobble
        curl = 0.10 * (x / reach) ** 2
        jag = noise(flat * np.array([1, 0, 1], F), 3.5, seed) * ragged + noise(flat * np.array([1, 0, 1], F), 9, seed) * ragged * 0.5
        side = noise(np.stack([np.sign(x), y, np.zeros_like(x)], 1), 2.3, seed) * ragged * 0.3
        e = np.stack([np.abs(x) - half - side, np.abs(z - zoff - curl) - t * 0.4, np.maximum(y - top, -height + jag - y)], 1)
        return (np.sqrt((np.maximum(e, 0) ** 2).sum(1)) + np.minimum(e.max(1), 0) - t * 0.6) * 0.72

    return s.field(fn, (-reach - 0.15, y0 - height - ragged, -amp * 1.5 - 0.2), (reach + 0.15, y0 + top + 0.1, amp * 1.5 + 0.3), col=col, k=0.04)


def grime_low(s, y0, y1, col, strength=0.7):
    """Sujeira que sobe da barra."""
    return s.paint(lambda P, N: (strength * smooth(y0, y1, P[:, 1] + 0.35 * fbm(P, 2.2, s.seed + 9)), col))


def blotch(s, col, freq=1.8, strength=0.6, seed=0.0, cut=0.05):
    return s.paint(lambda P, N: (strength * smooth(cut, cut + 0.35, fbm(P, freq, seed + s.seed)), col))


def stitches(s, pts, size=0.05, spacing=0.16, reach=0.09, col=(48, 34, 30), up=(0, 1, 0), z=0.0):
    """Costura grosseira: travessas de linha cruzando uma linha de pontos."""
    pts = np.array(pts, F)
    lengths = np.linalg.norm(np.diff(pts, axis=0), axis=1)
    total = lengths.sum()
    for n in range(int(total / spacing) + 1):
        at, i = n * spacing, 0
        while i < len(lengths) - 1 and at > lengths[i]:
            at -= lengths[i]
            i += 1
        p = pts[i] + (pts[i + 1] - pts[i]) * min(at / lengths[i], 1)
        lean = np.array(up, F) * reach + (pts[i + 1] - pts[i]) / lengths[i] * reach * (0.5 if n % 2 else -0.35)
        s.path([p - lean, p + np.array([0, 0, z], F), p + lean], size * 0.5, col=col, k=0.015)
    return s


def wood(s, axis=1, dark=(46, 30, 20), strength=0.55, freq=9.0):
    def fn(P, N):
        Q = P.copy()
        Q[:, axis] *= 0.12
        rings = np.sin(noise(Q, 1.6, s.seed) * 9 + Q.sum(1) * freq)
        return strength * smooth(0.1, 0.95, rings) + 0.25 * smooth(0.1, 0.5, fbm(P, 1.4, s.seed + 3)), dark

    return s.paint(fn)


def edges(s, col, strength=0.6):
    """Quina gasta: onde a normal não é paralela a nenhum eixo."""
    return s.paint(lambda P, N: (strength * smooth(0.985, 0.85, np.abs(N).max(1)) * smooth(-0.35, 0.3, noise(P, 3.1, s.seed)), col))
