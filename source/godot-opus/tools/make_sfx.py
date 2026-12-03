# Procedural SFX for Operation Friendship — generated from code, so free to use (no licence needed).
# Placeholders for the locked sound list: alarm, water, pipe burst, elevator ding/groan, crowbar clunk,
# door/mosaic clicks, timer, footsteps, breathing, radio crackle. NO voices.
import sys, numpy as np, wave
from scipy.signal import butter, lfilter
SR = 22050
OUT = sys.argv[1]
rng = np.random.default_rng(7)

def t(sec): return np.arange(int(SR * sec)) / SR
def noise(sec): return rng.uniform(-1, 1, int(SR * sec))
def lp(x, f, o=2): b, a = butter(o, f / (SR / 2), 'low'); return lfilter(b, a, x)
def hp(x, f, o=2): b, a = butter(o, f / (SR / 2), 'high'); return lfilter(b, a, x)
def bp(x, lo, hi, o=2): b, a = butter(o, [lo / (SR / 2), hi / (SR / 2)], 'band'); return lfilter(b, a, x)
def env(n, a=0.005, d=None, sec=None):
	e = np.ones(n); ai = max(1, int(a * SR)); e[:ai] = np.linspace(0, 1, ai)
	if d: e *= np.exp(-np.arange(n) / (d * SR))
	return e
def fade(x, s=0.01):
	k = max(1, int(s * SR)); x = x.copy(); x[:k] *= np.linspace(0, 1, k); x[-k:] *= np.linspace(1, 0, k); return x
def loopify(x, s=0.25):  # crossfade the tail into the head for a seamless loop
	k = int(s * SR); head, tail = x[:k], x[-k:]; m = np.linspace(0, 1, k)
	return np.concatenate([tail * (1 - m) + head * m, x[k:-k]])
def save(name, x, peak=0.85):
	x = np.asarray(x, dtype=np.float64); m = np.max(np.abs(x)) or 1.0; x = x / m * peak
	with wave.open(f"{OUT}/{name}.wav", 'wb') as w:
		w.setnchannels(1); w.setsampwidth(2); w.setframerate(SR); w.writeframes((x * 32767).astype(np.int16).tobytes())
def sine(f, sec): return np.sin(2 * np.pi * np.cumsum(np.full(int(SR * sec), f) if np.isscalar(f) else f) / SR)

# --- ambience loops
tt = t(2.0); f = np.where((tt % 1.0) < 0.5, 660, 520)
save("alarm_loop", lp(np.sign(np.sin(2 * np.pi * np.cumsum(f) / SR)) * 0.6 + np.sin(2 * np.pi * np.cumsum(f * 2) / SR) * 0.2, 2500), 0.6)
w = np.cumsum(noise(4.5)); w -= lp(w, 20); save("water_loop", loopify(lp(w, 900) + bp(noise(4.5), 1500, 4000) * 0.15), 0.7)
save("steam_loop", loopify(hp(noise(3.3), 2500) * (0.8 + 0.2 * np.sin(2 * np.pi * 0.7 * t(3.3)))), 0.45)
b = noise(3.4); amp = 0.35 + 0.65 * np.clip(np.sin(2 * np.pi * t(3.4) / 3.4 * 1.0) ** 2, 0, 1)
save("breath_loop", loopify(bp(b, 300, 1800) * amp), 0.5)
# --- one-shots
x = lp(noise(1.6), 1200) * env(int(SR * 1.6), 0.002, 0.35) + np.sin(2 * np.pi * 55 * t(1.6)) * env(int(SR * 1.6), 0.002, 0.25) * 1.5
save("pipe_burst", x)
save("splash", bp(noise(0.45), 400, 3000) * env(int(SR * 0.45), 0.003, 0.09))
save("surge", lp(noise(1.3), 700) * np.linspace(0.2, 1, int(SR * 1.3)) * env(int(SR * 1.3), 0.01, 0.9))
d = t(1.8); save("ding", (np.sin(2 * np.pi * 1318 * d) + 0.5 * np.sin(2 * np.pi * 2637 * d) + 0.3 * np.sin(2 * np.pi * 1975 * d)) * env(len(d), 0.002, 0.45), 0.6)
g = t(2.2); fr = np.linspace(85, 52, len(g))
x = np.sign(np.sin(2 * np.pi * np.cumsum(fr) / SR)) * (0.6 + 0.4 * np.sin(2 * np.pi * 6 * g)) + bp(noise(2.2), 200, 900) * 0.4
save("groan", lp(x, 600) * env(len(g), 0.15, 1.6))
s = t(1.3); save("shriek", bp(np.sin(2 * np.pi * np.cumsum(np.linspace(2400, 1600, len(s)) + 60 * np.sin(2 * np.pi * 30 * s)) / SR) + noise(1.3) * 0.3, 900, 5000) * env(len(s), 0.01, 0.6))
c = t(0.55); save("clunk", (np.sin(2 * np.pi * 310 * c) + 0.7 * np.sin(2 * np.pi * 745 * c) + 0.4 * np.sin(2 * np.pi * 1210 * c)) * env(len(c), 0.001, 0.09) + bp(noise(0.55), 200, 2000) * env(len(c), 0.001, 0.02))
save("click", hp(noise(0.03), 1500) * env(int(SR * 0.03), 0.0005, 0.006), 0.6)
p = t(0.25); save("plate_press", hp(noise(0.25), 1000) * env(len(p), 0.0005, 0.008) * 0.6 + np.sin(2 * np.pi * 140 * p) * env(len(p), 0.001, 0.05), 0.7)
z = t(0.55); save("buzz_wrong", lp(np.sign(np.sin(2 * np.pi * 110 * z)), 1800) * env(len(z), 0.005) * np.linspace(1, 0.6, len(z)), 0.5)
save("chime_ok", np.concatenate([np.sin(2 * np.pi * f0 * t(0.14)) * env(int(SR * 0.14), 0.002, 0.08) for f0 in (880, 1175, 1568)]), 0.5)
save("key_beep", fade(np.sin(2 * np.pi * 1050 * t(0.07))), 0.4)
save("key_ok", np.concatenate([fade(np.sin(2 * np.pi * 1050 * t(0.08))), np.zeros(800), fade(np.sin(2 * np.pi * 1570 * t(0.12)))]), 0.45)
q = t(1.4); pg = np.sin(2 * np.pi * 1400 * q) * env(len(q), 0.002, 0.18)
pg[int(SR * 0.35):] += 0.35 * pg[:len(pg) - int(SR * 0.35)]
save("ping", pg, 0.55)
r = noise(0.7); r = bp(r, 600, 3500) * 0.5; r[rng.integers(0, len(r), 40)] += rng.uniform(-1, 1, 40) * 3
save("radio_crackle", fade(r * env(len(r), 0.01)), 0.5)
for i in range(3):
	n = noise(0.18); save(f"step_{i}", lp(n, 380 + 90 * i) * env(len(n), 0.002, 0.035) + bp(n, 1500, 4000) * env(len(n), 0.001, 0.008) * 0.3, 0.7)
	save(f"step_wet_{i}", bp(noise(0.3), 300 + 60 * i, 2500) * env(int(SR * 0.3), 0.004, 0.06), 0.6)
save("tick", hp(noise(0.02), 2000) * env(int(SR * 0.02), 0.0003, 0.004) + np.sin(2 * np.pi * 2000 * t(0.02)) * env(int(SR * 0.02), 0.0003, 0.005), 0.5)
gr = t(3.2); save("door_grind", lp(noise(3.2), 260) * env(len(gr), 0.3) + np.sin(2 * np.pi * np.cumsum(np.linspace(60, 140, len(gr))) / SR) * 0.4 * np.linspace(0.2, 1, len(gr)))
sw = t(3.5); save("whiteout", sum(np.sin(2 * np.pi * f0 * sw) for f0 in (220, 277, 330, 440)) * np.linspace(0, 1, len(sw)) ** 2 + hp(noise(3.5), 4000) * np.linspace(0, 0.3, len(sw)), 0.6)
bg = np.zeros(int(SR * 1.6))
for k, st in enumerate([0.0, 0.32, 0.6, 1.05]):
	i0 = int(st * SR); n = lp(noise(0.25), 220) * env(int(SR * 0.25), 0.002, 0.05); bg[i0:i0 + len(n)] += n
grng = np.random.default_rng(31)   # own rng so the other sounds stay byte-identical
bg = np.concatenate([bg, np.zeros(int(SR * 1.4))])
for st in (1.8, 2.05, 2.6):   # three muffled gunshots behind the wall, after the fists
	i0 = int(st * SR); n = lp(grng.uniform(-1, 1, int(SR * 0.3)), 600) * env(int(SR * 0.3), 0.0005, 0.04) * 1.6; bg[i0:i0 + len(n)] += n
save("banging", bg)
save("ui_click", hp(noise(0.02), 3000) * env(int(SR * 0.02), 0.0003, 0.003), 0.35)
print("ok")
