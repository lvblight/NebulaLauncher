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
