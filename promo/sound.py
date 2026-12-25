"""Makes the promo's soundtrack from scratch: sound.py <out folder> writes music.wav, effects.wav and mix.wav (36 s).
sound.py app <out folder> writes the short sounds the app plays.
Times match the storyboard in main.swift. Needs numpy."""
import sys, wave
import numpy as np

SR, LEN = 48000, 36.0
N = int(SR * LEN)
rng = np.random.default_rng(7)
music, fx = np.zeros((N, 2)), np.zeros((N, 2))
T = lambda d: np.arange(int(SR * d)) / SR
hz = lambda m: 440 * 2 ** ((m - 69) / 12)

def put(bus, t, s, g=1.0, pan=0.0):
    i = int(t * SR); s = s[:max(0, N - i)]
    bus[i:i + len(s), 0] += s * g * np.sqrt((1 - pan) / 2) * 1.41
    bus[i:i + len(s), 1] += s * g * np.sqrt((1 + pan) / 2) * 1.41

def fade(s, a=0.004, r=0.03):
    s = s.copy(); n, m = max(1, int(a * SR)), min(len(s), max(1, int(r * SR)))
    s[:n] *= np.linspace(0, 1, n); s[-m:] *= np.linspace(1, 0, m); return s

def band(s, lo, hi):
    F = np.fft.rfft(s); f = np.fft.rfftfreq(len(s), 1 / SR)
    return np.fft.irfft(F / (1 + (lo / np.maximum(f, 1)) ** 4) / (1 + (f / hi) ** 4), len(s))

noise = lambda d: rng.standard_normal(int(SR * d))
glide = lambda f: 2 * np.pi * np.cumsum(f) / SR

# instruments
def pluck(m, d=0.7):
    t, f = T(d), hz(m); return fade(sum(np.sin(2 * np.pi * f * k * t) * np.exp(-t * (5 + 3.5 * k)) / k ** 1.3 for k in range(1, 7)))
def bell(m, d=1.8):
    t, f = T(d), hz(m); return fade(np.sin(2 * np.pi * f * t) * np.exp(-t * 2.6) + 0.3 * np.sin(2 * np.pi * f * 3.01 * t) * np.exp(-t * 6) + 0.12 * np.sin(2 * np.pi * f * 5.4 * t) * np.exp(-t * 11))
def bass(m, d=0.42):
    t, f = T(d), hz(m); return fade(np.tanh(1.6 * (np.sin(2 * np.pi * f * t) + 0.35 * np.sin(4 * np.pi * f * t))) * np.exp(-t * 5), 0.006)
kick = lambda: fade(np.sin(glide(48 + 90 * np.exp(-T(0.2) * 35))) * np.exp(-T(0.2) * 17))
shaker = lambda: fade(band(noise(0.06), 5000, 12000) * np.exp(-T(0.06) * 60))
snap = lambda: fade(band(noise(0.12), 1200, 5000) * np.exp(-T(0.12) * 38))

# music: 10 bars of 2.1 s land exactly on the 21 s scene change
BEAT = 0.525
CH = [(48, [60, 64, 67]), (45, [57, 60, 64]), (41, [57, 60, 65]), (43, [59, 62, 67])]
TUNE = [[76, None, 79, 76, None, 72, 74, None], [72, None, 76, 72, None, 69, 72, None], [77, None, 81, 77, None, 76, 74, 72], [74, None, 79, None, 83, None, 79, None]]
def groove(start, end, first=0, lift=0):
    b = 0
    while start + b * BEAT < end - 0.05:
        t0 = start + b * BEAT; root, ch = CH[(first + b // 4) % 4]; full = b >= 4 or first
        if b % 2 == 0: put(music, t0, bass(root - 12 + (7 if b % 4 == 2 else 0) + 12), 0.34); put(music, t0, kick(), 0.4 if full else 0.0)
        elif full: put(music, t0, snap(), 0.16)
        for h in range(2):
            t = t0 + h * BEAT / 2
            if t >= end - 0.05: break
            put(music, t, shaker(), 0.07 if h == 0 else 0.13, 0.3)
            if h == 1:
                for i, n in enumerate(ch): put(music, t + i * 0.008, pluck(n, 0.3), 0.085, -0.35)
            n = TUNE[(first + b // 4) % 4][(b % 4) * 2 + h]
            if n: put(music, t, pluck(n + lift), 0.2, 0.12)
        b += 1
groove(0.0, 13.75)
for i, n in enumerate([84, 82, 81, 79, 78, 76, 75, 73, 72, 70]): put(music, 13.9 + i * 0.13, pluck(n, 0.25), 0.15, (-1) ** i * 0.4)   # shaking
for i, n in enumerate([72, 76, 79, 84, 81, 77, 76, 72, 67, 71, 74]): put(music, 17.7 + i * 0.3, bell(n), 0.15, 0.2 * (-1) ** i)     # lullaby
for n in (48, 55, 64): put(music, 17.7, fade(np.sin(2 * np.pi * hz(n) * T(3.2)), 0.5, 0.8), 0.05)
groove(21.0, 33.2, first=4, lift=0)
for i, n in enumerate([60, 64, 67, 72, 76, 84]): put(music, 33.3 + i * 0.045, pluck(n, 2.2), 0.2, -0.3 + i * 0.12); put(music, 33.3 + i * 0.045, bell(n + 12, 2.4), 0.07)
put(music, 33.3, bass(48, 1.2), 0.4); put(music, 33.3, kick(), 0.45)

# effects
def voice(d, pitch, vowels, breath=0.03):
    """An animal voice: a buzzy tone sent through moving mouth shapes."""
    t = T(d); x = t / d
    f = np.interp(x, *zip(*pitch)) * (1 + 0.012 * np.sin(2 * np.pi * 6.5 * t))
    p, out = glide(f), np.zeros_like(t)
    F = [np.interp(x, [v[0] for v in vowels], [v[k] for v in vowels]) for k in (1, 2, 3)]
    for k in range(1, 26):
        g = sum(a / (1 + ((f * k - c) / w) ** 2) for c, w, a in zip(F, (170, 230, 330), (1, 0.75, 0.35)))
        out += np.sin(p * k + k) * g * (f * k < 15000) / k ** 0.35
    out += breath * band(noise(d), 1500, 7000)[:len(out)] * 4
    env = np.interp(x, [0, 0.1, 0.35, 0.7, 1], [0, 0.75, 1, 0.65, 0]); out *= env
    return out / np.abs(out).max()
MOUTH = [(0, 350, 2300, 3300), (0.3, 900, 1900, 3200), (0.6, 850, 1400, 3000), (1, 400, 850, 2700)]   # m-ee-aa-ow
meow = lambda d, b: voice(d, [(0, b * 0.8), (0.25, b * 1.25), (0.5, b * 1.18), (1, b * 0.72)], MOUTH)
def tap(): return fade(band(noise(0.05), 700, 4500) * np.exp(-T(0.05) * 110)) * 0.5 + fade(np.sin(glide(230 + 260 * np.exp(-T(0.05) * 90))) * np.exp(-T(0.05) * 70)) * 0.8
def step(): return fade(band(noise(0.04), 250, 1500) * np.exp(-T(0.04) * 100))
def whoosh(d, lo, hi): return fade(band(noise(d), lo, hi) * np.sin(np.pi * T(d) / d) ** 2, 0.02, 0.05)
def pop(f): return fade(np.sin(glide(f * (0.6 + 0.9 * (1 - np.exp(-T(0.11) * 40))))) * np.exp(-T(0.11) * 26))
def slide(a, b, d, wob=0): t = T(d); return fade(np.sin(glide(np.interp(t, [0, d], [a, b]) * (1 + wob * np.sin(2 * np.pi * 9 * t)))), 0.02, 0.08)

def save(path, x):
    x = np.clip(x, -1, 1)
    with wave.open(path, "wb") as o:
        o.setnchannels(x.ndim); o.setsampwidth(2); o.setframerate(SR); o.writeframes((x * 32000).astype("<i2").tobytes())

if sys.argv[1] == "app":
    def join(d, *parts):
        o = np.zeros(int(SR * d))
        for t0, s, g in parts: i = int(t0 * SR); s = s[:len(o) - i]; o[i:i + len(s)] += s * g
        return fade(o, 0.002, 0.05)
    t = T(1.9); p = band(noise(1.9), 90, 650) * (0.12 + np.maximum(0, np.sin(2 * np.pi * 25 * t)) ** 2) * (0.7 + 0.3 * np.sin(2 * np.pi * 0.8 * t))
    yip = lambda: voice(0.2, [(0, 620), (0.3, 1050), (1, 520)], [(0, 500, 2300, 3400), (0.5, 1000, 1700, 3300), (1, 600, 1300, 3000)])
    squeak = lambda: voice(0.17, [(0, 1150), (0.4, 1750), (1, 1300)], [(0, 1200, 2600, 4200), (1, 1500, 3000, 4500)], 0.01)
    woof = lambda: voice(0.2, [(0, 260), (0.2, 430), (1, 190)], [(0, 400, 900, 2400), (0.35, 800, 1300, 2600), (1, 400, 800, 2300)], 0.08)
    out = {
        "tap": (tap(), 0.45), "tap2": (np.interp(np.arange(0, 2400, 0.8), np.arange(2400), tap()), 0.4),
        "roll": (join(0.55, (0, slide(300, 640, 0.28, 0.05), 0.8), (0.24, slide(640, 340, 0.28, 0.05), 0.8)), 0.25),
        "purr": (fade(p, 0.25, 0.4), 0.7),
        "fall": (join(1.9, (0, slide(1300, 260, 0.45), 0.45), (0.45, kick(), 1.0), *[(0.7 + i * 0.17, bell(88 + [0, 4, 7, 4][i % 4], 0.35), 0.2) for i in range(6)]), 0.7),
        "voice-cat": (meow(0.7, 590), 0.7), "voice-fox": (join(0.5, (0, yip(), 1), (0.24, yip(), 1)), 0.6),
        "voice-bunny": (join(0.42, (0, squeak(), 1), (0.2, squeak(), 1)), 0.45), "voice-dog": (join(0.55, (0, woof(), 1), (0.28, woof(), 1)), 0.75),
        "voice-bear": (voice(0.9, [(0, 95), (0.3, 135), (1, 80)], [(0, 350, 800, 2200), (0.35, 750, 1150, 2400), (1, 400, 750, 2100)], 0.25), 0.8),
        "voice-picture": (join(0.35, (0, pop(480), 1), (0.12, pop(720), 1)), 0.5)}
    for n, (s, g) in out.items(): save(f"{sys.argv[2]}/{n}.wav", s / np.abs(s).max() * g)
    sys.exit()

for a, b in ((0.4, 1.2), (1.75, 2.4), (3.25, 3.8), (4.85, 5.65), (6.15, 6.6)):            # little paws
    for i, t in enumerate(np.arange(a, b, 0.095)): put(fx, t, step(), 0.3, 0.25 * (-1) ** i)
put(fx, 4.1, tap(), 0.95); put(fx, 4.75, tap(), 0.75); put(fx, 5.8, tap(), 0.6)              # click, grab, drop
put(fx, 4.85, whoosh(0.9, 300, 1400), 0.16)
for i, t in enumerate(np.arange(6.72, 7.9, 0.085)): put(fx, t, fade(band(noise(0.02), 1800, 6000)), 0.22, 0.2)  # scroll ticks
put(fx, 6.7, slide(300, 620, 0.6, 0.05), 0.1); put(fx, 7.3, slide(620, 300, 0.6, 0.05), 0.1)
put(fx, 8.9, meow(0.6, 560), 0.42); put(fx, 9.7, meow(0.85, 600), 0.8)                       # louder with the volume
t = T(3.0); rate = 25 + 2 * np.sin(2 * np.pi * 0.7 * t)                                       # purr
purr = band(noise(3.0), 90, 650) * (0.12 + np.maximum(0, np.sin(glide(rate))) ** 2) * (0.7 + 0.3 * np.sin(2 * np.pi * 0.7 * t))
put(fx, 10.65, fade(purr / np.abs(purr).max(), 0.3, 0.4), 0.75)
for i, t0 in enumerate((11.3, 12.0, 12.7)): put(fx, t0, bell(84 + 3 * i, 0.7), 0.12, 0.3 - 0.3 * i)  # hearts
for i, t in enumerate(np.arange(13.9, 15.2, 0.125)): put(fx, t, whoosh(0.12, 500, 2600), 0.3, 0.7 * (-1) ** i)
put(fx, 15.2, slide(1300, 260, 0.55), 0.24); put(fx, 15.75, kick(), 0.95); put(fx, 15.75, step(), 0.6)
for i in range(7): put(fx, 15.95 + i * 0.2, bell(88 + [0, 4, 7, 4][i % 4], 0.4), 0.09, 0.7 * np.sin(i * 1.3))   # stars
for t0 in (17.9, 19.4):                                                                        # sleepy breathing
    put(fx, t0, whoosh(0.7, 300, 1100), 0.15); put(fx, t0 + 0.75, whoosh(0.6, 200, 700), 0.11)
for i, t0 in enumerate((21.7, 22.2, 22.7, 23.2, 23.7, 24.2, 24.7, 26.0)): put(fx, t0, pop(420 + 45 * i), 0.55)
for i in range(2): put(fx, 25.36 + i * 0.2, voice(0.17, [(0, 1150), (0.4, 1750), (1, 1300)], [(0, 1200, 2600, 4200), (1, 1500, 3000, 4500)], 0.01), 0.42)   # bunny
for i in range(2): put(fx, 26.66 + i * 0.24, voice(0.2, [(0, 620), (0.3, 1050), (1, 520)], [(0, 500, 2300, 3400), (0.5, 1000, 1700, 3300), (1, 600, 1300, 3000)]), 0.6)  # fox
for i in range(12): put(fx, 27.42 + i * 0.05, pop(380 * 2 ** ([0, 2, 4, 7, 9, 12, 14, 16, 19, 21, 24, 26][i] / 12)), 0.3, -0.5 + (i % 4) / 3)
put(fx, 30.0, whoosh(0.45, 400, 3000), 0.32)
for t0 in (30.82, 31.64, 32.46): put(fx, t0, tap(), 0.5)
put(fx, 33.35, pop(500), 0.5); put(fx, 34.3, meow(0.6, 620), 0.42)

# the music dips under the animal voices so they stay clear
duck = np.ones(N)
for a, b, g in ((8.85, 9.6, 0.6), (9.65, 10.6, 0.45), (10.8, 13.5, 0.7), (25.3, 25.85, 0.5), (26.6, 27.2, 0.5), (34.25, 34.95, 0.6)): duck[int(a * SR):int(b * SR)] = g
w = int(0.08 * SR); duck = np.convolve(np.pad(duck, w, mode="edge"), np.ones(w) / w, "same")[w:-w]
music *= duck[:, None]
for b in (music, fx):                                                                          # a touch of room
    for d, g in ((0.031, 0.13), (0.047, 0.10), (0.071, 0.07)):
        k = int(d * SR); b[k:] += b[:-k, ::-1] * g
end = np.ones(N); m = int(0.35 * SR); end[-m:] = np.linspace(1, 0, m)
mix = np.tanh((music * 0.85 + fx) * end[:, None] * 1.1)
for n, x in (("music", music), ("effects", fx), ("mix", mix)): save(f"{sys.argv[1]}/{n}.wav", x)
