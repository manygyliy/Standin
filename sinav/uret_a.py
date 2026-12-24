"""Motor sınavı, A bölümü: kamera ve boy. Doğru cevaplar motordan bağımsız, dönme matrisiyle hesaplanır."""
import json, random, sys
from math import radians, cos, sin, tan, hypot
import numpy as np
R = random.Random(20261224)

class Kam:
    def __init__(s):
        s.W, s.H = R.choice([(6000, 4000), (12000, 8000), (4500, 3000)])
        s.f = s.W * R.uniform(.62, 2.2); s.egim = radians(R.uniform(-8, 18)); s.yatma = radians(R.uniform(-3, 3)); s.h = R.uniform(.5, 4)
        yon = R.uniform(0, 6.283)
        # Dünya: x doğu, y kuzey, z yukarı. Kamera eksenleri tek tek kurulur (şartnamedeki u formülü kullanılmaz).
        ileri = np.array([sin(yon) * cos(s.egim), cos(yon) * cos(s.egim), -sin(s.egim)])
        sag = np.cross(ileri, [0, 0, 1.]); sag /= np.linalg.norm(sag); asagi = np.cross(ileri, sag)
        a = s.yatma; s.D = np.zeros((3, 3)); s.D[2] = ileri
        s.D[0] = cos(a) * sag - sin(a) * asagi; s.D[1] = sin(a) * sag + cos(a) * asagi
        s.C = np.array([0, 0, s.h])
    def iz(s, P):
        q = s.D @ (np.asarray(P, float) - s.C)
        return None if q[2] < .05 else (s.f * q[0] / q[2] + s.W / 2, s.f * q[1] / q[2] + s.H / 2)
    def yer(s, x, y):
        d = s.D.T @ np.array([(x - s.W / 2) / s.f, (y - s.H / 2) / s.f, 1])
        return None if d[2] > -1e-4 else s.C + d * (-s.h / d[2])
    def ufuk(s, x):  # yön vektörünün düşey bileşeni 0
        a, b, c = s.D[0][2], s.D[1][2], s.D[2][2]
        return s.H / 2 - (a * (x - s.W / 2) + c * s.f) / b
    def ic(s, p, m=.02): return p and s.W * m < p[0] < s.W * (1 - m) and s.H * m < p[1] < s.H * (1 - m)

def hedef(k, en_az, boylar, tepe_ic=False, boypx=0):
    for _ in range(4000):
        x, y = R.uniform(.05, .95) * k.W, R.uniform(.05, .97) * k.H
        if y - k.ufuk(x) < en_az: continue
        P = k.yer(x, y)
        if P is None: continue
        B = R.uniform(*boylar); t = k.iz(P + [0, 0, B])
        if t is None or (tepe_ic and not k.ic(t)): continue
        b = hypot(t[0] - x, t[1] - y)
        if b < boypx: continue
        return dict(ayak=[x, y], metre=B, tepe=list(t), boy=b, uzaklik=float(hypot(*P[:2])))

def cizgiler(k, yon, n):
    out = []
    for _ in range(6000):
        x, y = R.uniform(.03, .97) * k.W, R.uniform(.05, .97) * k.H
        P = k.yer(x, y) if yon is not None else k.yer(x, y)
        if P is None or y - k.ufuk(x) < .06 * k.H: continue
        d = np.array([cos(yon), sin(yon), 0]) * R.uniform(2, 15) if yon is not None else np.array([0, 0, R.uniform(1.5, 5)])
        q = k.iz(P + d)
        if k.ic(q) and hypot(q[0] - x, q[1] - y) > .18 * k.H: out.append([[x, y], list(q)])
        if len(out) == n: return out

def sahne(tur):
    while True:
        k = Kam(); y0, y1 = k.ufuk(0), k.ufuk(k.W)
        if not (.05 * k.H < min(y0, y1) and max(y0, y1) < .62 * k.H): continue
        ufuk = dict(tur='ufuk', p=[[k.W * .1, k.ufuk(k.W * .1)], [k.W * .9, k.ufuk(k.W * .9)]])
        odak = dict(tur='odak35mm', v=k.f * 36 / k.W); boy = hedef(k, .1 * k.H, (1, 2.3), True, .12 * k.H)
        if not boy: continue
        ref = dict(tur='bilinenBoy', p=[boy['ayak'], boy['tepe']], v=boy['metre']); yon = R.uniform(0, 3.14)
        if tur == 'yukseklik': ip = [ufuk, odak, dict(tur='kameraYuksekligi', v=k.h)]
        elif tur == 'olcu': ip = [ufuk, odak, ref]
        elif tur == 'yolkenari':
            a, b = cizgiler(k, yon, 3), cizgiler(k, yon + R.uniform(.9, 1.57), 3)
            if not a or not b: continue
            ip = [dict(tur='yerdeParalel', c=a), dict(tur='yerdeParalel', c=b), odak, ref]
        elif tur == 'dusey':
            a = cizgiler(k, None, 4)
            if not a or abs(k.egim) < radians(4): continue
            ip = [ufuk, dict(tur='dusey', c=a), ref]
        elif tur == 'yerolcusu':
            a = cizgiler(k, yon, 1)
            if not a: continue
            P, Q = k.yer(*a[0][0]), k.yer(*a[0][1]); ip = [ufuk, odak, dict(tur='yerdeUzunluk', p=a[0], v=float(np.linalg.norm(P - Q)))]
        hs = [hedef(k, .08 * k.H, (.4, 2.4)) for _ in range(5)]
        if any(h is None for h in hs): continue
        return dict(tur=tur, W=k.W, H=k.H, ipuclari=ip, hedefler=hs, dogru=dict(f=k.f, egim=k.egim, yatma=k.yatma, h=k.h))

def kaydir(ip, s):
    ip = json.loads(json.dumps(ip)); g = lambda p: [v + R.gauss(0, s) for v in p]
    for i in ip:
        if 'p' in i: i['p'] = [g(p) for p in i['p']]
        if 'c' in i: i['c'] = [[g(p) for p in c] for c in i['c']]
    return ip

out = []
for n in range(200):
    s = sahne(['yukseklik', 'olcu', 'yolkenari', 'dusey', 'yerolcusu'][n % 5]); s['kayik'] = kaydir(s['ipuclari'], 2); out.append(s)
json.dump(out, open(sys.argv[1] if len(sys.argv) > 1 else 'a.json', 'w'))
print(len(out), 'sahne')
