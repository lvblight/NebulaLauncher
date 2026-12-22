"""Paints Aster's energy pictures (halo, spark, ring) for each form: python aster_glow.py <out folder>. Original, computed."""
import sys, os, zlib, struct, math
def png(path, n, fn):
    raw = bytearray()
    for y in range(n):
        raw.append(0)
        for x in range(n):
            raw += bytes(max(0, min(255, int(c * 255 + .5))) for c in fn((x + .5) / n * 2 - 1, (y + .5) / n * 2 - 1))
    ch = lambda t, d: struct.pack('>I', len(d)) + t + d + struct.pack('>I', zlib.crc32(t + d))
    open(path, 'wb').write(b'\x89PNG\r\n\x1a\n' + ch(b'IHDR', struct.pack('>IIBBBBB', n, n, 8, 6, 0, 0, 0)) + ch(b'IDAT', zlib.compress(bytes(raw), 9)) + ch(b'IEND', b''))
FORMS = {'calm': (.15, .88, .78), 'nova': (1., .31, .69), 'eclipse': (.55, .36, 1.)}
def mix(c, w): return [a + (1 - a) * w for a in c]
for name, c in FORMS.items():
    def halo(x, y):
        r = math.hypot(x, y); e = max(0, 1 - r); return (*mix(c, min(1, e ** 3 * 2.2)), min(1, e ** 1.8 * 1.15))
    def spark(x, y):
        r = math.hypot(x, y); s = max(0, 1 - r) ** 2 * (.012 / (abs(x * y) + .012)); return (*mix(c, min(1, s * 1.5)), min(1, s * 1.6))
    def ring(x, y):
        r = math.hypot(x, y); s = math.exp(-((r - .80) / .055) ** 2) + .30 * max(0, r) ** 5 * (r < .80); return (*mix(c, min(1, s * .6)), min(1, s) * (r < 1))
    for kind, fn in (('halo', halo), ('spark', spark), ('ring', ring)): png(os.path.join(sys.argv[1], f'{kind}_{name}.png'), 128, fn)

def dark(x, y):
    r = math.hypot(x, y); e = max(0, 1 - r); rim = math.exp(-((r - .62) / .16) ** 2) * .30; return (.03 + rim * .55, .01 + rim * .25, .06 + rim * .95, min(1, e ** 1.3 * 1.5))
png(os.path.join(sys.argv[1], 'dark.png'), 128, dark)
# five invented planets: noise painted on a lit ball, with a thin glow of air at the edge
def h3(x, y, z, s):
    n = (x * 374761393 + y * 668265263 + z * 2147483647 + s * 1274126177) & 0xffffffff; n = ((n ^ (n >> 13)) * 1274126177) & 0xffffffff; return ((n ^ (n >> 16)) & 0xffff) / 65535
def noise(x, y, z, s):
    i, j, k = math.floor(x), math.floor(y), math.floor(z); f = [v * v * (3 - 2 * v) for v in (x - i, y - j, z - k)]; r = 0
    for a in (0, 1):
        for b in (0, 1):
            for c in (0, 1): r += h3(i + a, j + b, k + c, s) * (f[0] if a else 1 - f[0]) * (f[1] if b else 1 - f[1]) * (f[2] if c else 1 - f[2])
    return r
def fbm(x, y, z, s): return sum(noise(x * 2 ** o, y * 2 ** o, z * 2 ** o, s + o) / 2 ** (o + 1) for o in range(5))
def blend(a, b, w): w = max(0, min(1, w)); return [p + (q - p) * w for p, q in zip(a, b)]
WORLDS = [((.10, .05, .05), (.36, .15, .10), (1, .45, .08)), ((.30, .52, .72), (.88, .95, 1), (.55, .85, 1)), ((.05, .20, .24), (.24, .48, .20), (.45, 1, .75)), ((.55, .30, .16), (.92, .74, .50), (1, .80, .50)), ((.05, .03, .10), (.24, .10, .42), (.70, .35, 1))]
for w, (lo, hi, air) in enumerate(WORLDS):
    def ball(x, y):
        r = math.hypot(x, y) / .90
        if r >= 1: return (*air, max(0, 1 - (r - 1) / .11) ** 2 * .55)
        z = math.sqrt(1 - r * r); u, v = x / .9, y / .9
        if w == 3: n = .5 + .5 * math.sin(v * 17 + 3 * fbm(u * 2 + 9, v * 5, z * 2, 40))
        else: n = (fbm(u * 2.2 + 7, v * 2.2 + 3, z * 2.2 + 5, w * 11) - .32) * 2.8
        c = blend(lo, hi, n)
        if w == 0: c = blend(c, air, (1 - abs(fbm(u * 3 + 2, v * 3, z * 3, 77) - .5) * 26))                    # glowing cracks
        if w == 4: c = blend(c, air, (fbm(u * 6, v * 6 + 4, z * 6, 91) - .62) * 9)                              # crystal fields
        lit = max(.10, min(1.15, .15 + 1.05 * (-u * .5 - v * .45 + z * .74))); edge = (1 - z) ** 3 * .75
        return (*[min(1, q * lit + a * edge * lit) for q, a in zip(c, air)], min(1, (1 - r) * 60))
    png(os.path.join(sys.argv[1], f'world{w}.png'), 256, ball)
