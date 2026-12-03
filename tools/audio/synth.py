"""Moteur de synthèse hors-ligne pour la bande-son de Mentchik The Story II.

Tout est fabriqué ici (aucun échantillon externe) : instruments d'orchestre par tables d'ondes
additives, percussions, bruits filtrés, réverbération de cathédrale par convolution.
Utilisé par render_audio.py, qui écrit les fichiers de res://audio/.
"""
import numpy as np
from scipy import signal

SR = 44100
TABLE_N = 2048
_rng = np.random.default_rng(1234)


def midi(n):
    return 440.0 * 2.0 ** ((n - 69.0) / 12.0)


def db(x):
    return 10.0 ** (x / 20.0)


# ----------------------------------------------------------------- tables d'ondes
_table_cache = {}


def _table(kind, f0, spec_fn, maxh=96):
    """Un cycle limité en bande dont le spectre suit spec_fn(k, fréquence)."""
    key = (kind, int(round(np.log2(f0) * 24)))          # une table par quart de ton
    if key in _table_cache:
        return _table_cache[key]
    K = max(1, min(maxh, int(SR * 0.45 / f0)))
    k = np.arange(1, K + 1)
    amps = spec_fn(k, k * f0)
    rng = np.random.default_rng(hash(kind) % 9999 + key[1])
    spec = np.zeros(TABLE_N // 2 + 1, dtype=complex)
    spec[1:K + 1] = amps * np.exp(1j * rng.uniform(0, 2 * np.pi, K))
    tab = np.fft.irfft(spec, TABLE_N)
    tab /= np.sqrt(np.mean(tab ** 2)) + 1e-12
    _table_cache[key] = tab
    return tab


def _osc(tab, freq):
    """Lit la table à la fréquence `freq` (tableau, Hz)."""
    phase = np.cumsum(freq) / SR + _rng.uniform()
    pos = (phase % 1.0) * TABLE_N
    i0 = pos.astype(np.int64)
    frac = pos - i0
    return tab[i0 % TABLE_N] * (1 - frac) + tab[(i0 + 1) % TABLE_N] * frac


def _freq(f0, n, cents=0.0, vib_rate=0.0, vib_depth=0.0, vib_delay=0.0, drift=0.0):
    t = np.arange(n) / SR
    f = np.full(n, f0 * 2 ** (cents / 1200.0))
    if vib_depth > 0:
        ramp = np.clip((t - vib_delay) / 0.25, 0, 1)
        f *= 1 + vib_depth * ramp * np.sin(2 * np.pi * vib_rate * t + _rng.uniform(0, 6.28))
    if drift > 0:
        f *= 1 + drift * np.sin(2 * np.pi * _rng.uniform(0.2, 0.7) * t + _rng.uniform(0, 6.28))
    return f


def env_asr(dur, attack, release, curve=1.0):
    """Montée, tenue, extinction. Longueur : dur + release."""
    n = int((dur + release) * SR)
    e = np.ones(n)
    a = max(1, int(attack * SR))
    r = max(1, int(release * SR))
    a = min(a, n)
    e[:a] = np.linspace(0, 1, a) ** curve
    hold = int(dur * SR)
    e[hold:] = np.linspace(1, 0, n - hold) ** 2 if n > hold else 0
    if hold < a:
        e[hold:] *= e[hold - 1] if hold > 0 else 0
    return e


def env_pluck(dur, tau, attack=0.004):
    n = int(dur * SR)
    t = np.arange(n) / SR
    e = np.exp(-t / tau)
    a = max(1, int(attack * SR))
    e[:a] *= np.linspace(0, 1, a)
    r = min(n, int(0.02 * SR))
    e[-r:] *= np.linspace(1, 0, r)
    return e


# ----------------------------------------------------------------- spectres d'instruments
def _spec_strings(cut):
    def fn(k, f):
        body = 1 + 0.6 * np.exp(-((f - 450) / 250) ** 2) + 0.4 * np.exp(-((f - 2400) / 700) ** 2)
        return body / k / np.sqrt(1 + (f / cut) ** 4)
    return fn


def _spec_brass(cut):
    def fn(k, f):
        return 1.0 / k ** 0.8 / (1 + (f / cut) ** 4)
    return fn


def _spec_formant(formants):
    def fn(k, f):
        g = 0.03
        for fc, bw, a in formants:
            g = g + a * np.exp(-((f - fc) / bw) ** 2)
        return g / k ** 0.7
    return fn


FORMANT_AH = [(700, 140, 1.0), (1150, 170, 0.6), (2750, 260, 0.25), (3400, 300, 0.1)]
FORMANT_OH = [(450, 120, 1.0), (800, 150, 0.5), (2600, 260, 0.15)]
FORMANT_OO = [(330, 100, 1.0), (760, 140, 0.25), (2400, 250, 0.08)]


# ----------------------------------------------------------------- instruments (mono)
def strings(note, dur, vel=1.0, attack=0.09, release=0.3, cut=3200, voices=5):
    """Pupitre de cordes tenu."""
    f0 = midi(note)
    e = env_asr(dur, attack, release)
    n = len(e)
    tab = _table("str%d" % cut, f0, _spec_strings(cut))
    out = np.zeros(n)
    for v in range(voices):
        cents = _rng.uniform(-11, 11)
        out += _osc(tab, _freq(f0, n, cents, _rng.uniform(5.0, 6.2), 0.0035, 0.12, 0.0012))
    return out / voices * e * vel


def spiccato(note, dur, vel=1.0, cut=4200):
    """Coup d'archet court."""
    f0 = midi(note)
    length = min(dur * 1.5, 0.32) + 0.08
    e = env_pluck(length, 0.085, 0.006)
    n = len(e)
    tab = _table("str%d" % cut, f0, _spec_strings(cut))
    out = np.zeros(n)
    for v in range(3):
        out += _osc(tab, _freq(f0, n, _rng.uniform(-8, 8)))
    scrape = signal.sosfilt(signal.butter(2, [1800, 6000], "bandpass", fs=SR, output="sos"), _rng.standard_normal(n))
    out = out / 3 + scrape * 0.25 * np.exp(-np.arange(n) / SR / 0.02)
    return out * e * vel


def pizzicato(note, dur=0.5, vel=1.0):
    f0 = midi(note)
    n = int(0.7 * SR)
    t = np.arange(n) / SR
    dark = _osc(_table("str900", f0, _spec_strings(900)), _freq(f0, n))
    bright = _osc(_table("str3600", f0, _spec_strings(3600)), _freq(f0, n))
    mix = np.exp(-t / 0.05)
    return (bright * mix + dark * (1 - mix)) * env_pluck(0.7, 0.16, 0.002) * vel


def harp(note, dur=1.5, vel=1.0):
    f0 = midi(note)
    length = 2.2
    n = int(length * SR)
    t = np.arange(n) / SR
    dark = _osc(_table("harpd", f0, lambda k, f: 1.0 / k ** 2.2), _freq(f0, n))
    bright = _osc(_table("harpb", f0, lambda k, f: 1.0 / k ** 1.1 / (1 + (f / 5000) ** 2)), _freq(f0, n))
    mix = np.exp(-t / 0.09)
    tau = float(np.clip(1.1 * (220.0 / f0) ** 0.4, 0.35, 1.6))
    return (bright * mix * 0.9 + dark) * env_pluck(length, tau, 0.002) * vel * 0.8


def brass(note, dur, vel=1.0, attack=0.055, release=0.18, dark=900, bright=2600, voices=3):
    """Cors / cuivres : le timbre s'éclaircit avec l'intensité."""
    f0 = midi(note)
    e = env_asr(dur, attack, release, 0.7)
    n = len(e)
    t = np.arange(n) / SR
    swell = e * (0.75 + 0.25 * np.exp(-t / 0.25))          # petite pointe à l'attaque
    td = _table("brd%d" % dark, f0, _spec_brass(dark))
    tb = _table("brb%d" % bright, f0, _spec_brass(bright))
    out = np.zeros(n)
    for v in range(voices):
        f = _freq(f0, n, _rng.uniform(-6, 6), 5.2, 0.002, 0.25, 0.001)
        f[: int(0.04 * SR)] *= np.linspace(0.985, 1.0, min(n, int(0.04 * SR)))[: len(f[: int(0.04 * SR)])]
        b = np.clip(swell * vel, 0, 1) ** 1.5
        out += _osc(td, f) * (1 - b) + _osc(tb, f) * b
    return out / voices * swell * vel


def choir(note, dur, vel=1.0, vowel=FORMANT_AH, attack=0.22, release=0.5, voices=6):
    f0 = midi(note)
    e = env_asr(dur, attack, release)
    n = len(e)
    tab = _table("ch%d" % int(vowel[0][0]), f0, _spec_formant(vowel))
    out = np.zeros(n)
    for v in range(voices):
        out += _osc(tab, _freq(f0, n, _rng.uniform(-16, 16), _rng.uniform(4.6, 5.8), 0.006, 0.1, 0.002))
    breath = signal.sosfilt(signal.butter(2, [900, 3500], "bandpass", fs=SR, output="sos"), _rng.standard_normal(n))
    return (out / voices + breath * 0.04) * e * vel


def flute(note, dur, vel=1.0, attack=0.05, release=0.12):
    f0 = midi(note)
    e = env_asr(dur, attack, release)
    n = len(e)
    tab = _table("fl", f0, lambda k, f: np.where(k == 1, 1.0, 0.35 / k ** 2.0))
    tone = _osc(tab, _freq(f0, n, 0, 5.0, 0.004, 0.15, 0.001))
    breath = signal.sosfilt(signal.butter(2, [f0 * 1.5, min(f0 * 6, 12000)], "bandpass", fs=SR, output="sos"),
                            _rng.standard_normal(n))
    return (tone + breath * 0.12) * e * vel


def organ(note, dur, vel=1.0, attack=0.03, release=0.35):
    f0 = midi(note)
    e = env_asr(dur, attack, release)
    n = len(e)
    draw = {1: 1.0, 2: 0.8, 3: 0.35, 4: 0.6, 6: 0.2, 8: 0.35, 12: 0.08, 16: 0.12}
    tab = _table("org", f0, lambda k, f: np.array([draw.get(int(x), 0.02) for x in k]) / (1 + (f / 6000) ** 2))
    out = _osc(tab, _freq(f0, n, -3)) + _osc(tab, _freq(f0, n, 3))
    return out / 2 * e * vel


def bell(note, dur=4.0, vel=1.0):
    """Cloche d'église : partiels inharmoniques."""
    f0 = midi(note)
    n = int(dur * SR)
    t = np.arange(n) / SR
    out = np.zeros(n)
    for ratio, amp, tau in [(0.5, 0.5, 3.2), (1.0, 1.0, 2.4), (1.19, 0.7, 1.9), (1.5, 0.45, 1.4), (2.0, 0.6, 1.1),
                            (2.51, 0.3, 0.8), (3.01, 0.25, 0.6), (4.1, 0.15, 0.4), (5.43, 0.1, 0.25)]:
        f = f0 * ratio
        if f < SR * 0.45:
            out += amp * np.sin(2 * np.pi * f * t + _rng.uniform(0, 6.28)) * np.exp(-t / (tau * dur / 4.0))
    strike = _rng.standard_normal(n) * np.exp(-t / 0.004) * 0.6
    fade = min(n, int(0.05 * SR))
    out[-fade:] *= np.linspace(1, 0, fade)
    return (out + strike) * 0.3 * vel


def _lp_noise(n, cut):
    return signal.sosfilt(signal.butter(2, cut, "lowpass", fs=SR, output="sos"), _rng.standard_normal(n))


def _bp_noise(n, lo, hi):
    return signal.sosfilt(signal.butter(2, [lo, hi], "bandpass", fs=SR, output="sos"), _rng.standard_normal(n))


def timpani(note, vel=1.0, dur=1.6):
    f0 = midi(note)
    n = int(dur * SR)
    t = np.arange(n) / SR
    bend = 1 + 0.05 * np.exp(-t / 0.03)
    out = np.zeros(n)
    for ratio, amp, tau in [(1.0, 1.0, 0.55), (1.5, 0.55, 0.35), (1.99, 0.35, 0.25), (2.44, 0.2, 0.15), (2.9, 0.12, 0.1)]:
        out += amp * np.sin(2 * np.pi * np.cumsum(f0 * ratio * bend) / SR) * np.exp(-t / tau)
    out += _lp_noise(n, 900) * np.exp(-t / 0.035) * 0.7
    return out * 0.5 * vel


def taiko(vel=1.0, pitch=62.0, dur=0.9):
    """Gros tambour grave."""
    n = int(dur * SR)
    t = np.arange(n) / SR
    f = pitch * (1 + 0.9 * np.exp(-t / 0.018))
    body = np.sin(2 * np.pi * np.cumsum(f) / SR) * np.exp(-t / 0.22)
    skin = _lp_noise(n, 500) * np.exp(-t / 0.06) * 0.9 + _bp_noise(n, 1500, 4500) * np.exp(-t / 0.008) * 0.35
    return (body + skin) * 0.7 * vel


def snare(vel=1.0):
    n = int(0.3 * SR)
    t = np.arange(n) / SR
    out = _bp_noise(n, 1200, 7000) * np.exp(-t / 0.07) + np.sin(2 * np.pi * 185 * t) * np.exp(-t / 0.04) * 0.5
    return out * 0.4 * vel


def cymbal(vel=1.0, dur=2.5, swell=False):
    n = int(dur * SR)
    t = np.arange(n) / SR
    noise = signal.sosfilt(signal.butter(2, 3500, "highpass", fs=SR, output="sos"), _rng.standard_normal(n))
    shimmer = sum(np.sin(2 * np.pi * f * t + _rng.uniform(0, 6.28)) for f in _rng.uniform(4000, 11000, 12)) / 12
    e = (t / dur) ** 2.5 if swell else np.exp(-t / (dur / 4.5))
    out = (noise * 0.7 + shimmer * 0.6) * e
    fade = int(0.03 * SR)
    out[-fade:] *= np.linspace(1, 0, fade)
    return out * 0.22 * vel


# ----------------------------------------------------------------- filtre variable (bruitages)
def svf(x, cutoff, q=1.0, mode="bp"):
    """Filtre à variables d'état, fréquence de coupure variable (tableau ou nombre)."""
    n = len(x)
    cut = np.broadcast_to(np.asarray(cutoff, dtype=float), (n,))
    g = np.tan(np.pi * np.clip(cut, 20, SR * 0.45) / SR)
    k = 1.0 / q
    out = np.empty(n)
    ic1 = ic2 = 0.0
    for i in range(n):
        gi = g[i]
        a1 = 1.0 / (1.0 + gi * (gi + k))
        a2 = gi * a1
        a3 = gi * a2
        v3 = x[i] - ic2
        v1 = a1 * ic1 + a2 * v3
        v2 = ic2 + a2 * ic1 + a3 * v3
        ic1 = 2 * v1 - ic1
        ic2 = 2 * v2 - ic2
        out[i] = v1 if mode == "bp" else (v2 if mode == "lp" else x[i] - k * v1 - v2)
    return out


def noise(n):
    return _rng.standard_normal(n)


def sweep(f0, f1, n, curve=1.0):
    return f0 * (f1 / f0) ** (np.linspace(0, 1, n) ** curve)


# ----------------------------------------------------------------- mixage
class Mix:
    """Tampon stéréo avec un départ vers la réverbération."""

    def __init__(self, seconds, tail=5.0):
        self.loop_n = int(round(seconds * SR))
        self.n = self.loop_n + int(tail * SR)
        self.dry = np.zeros((self.n, 2))
        self.send = np.zeros((self.n, 2))

    def add(self, mono, start, gain=1.0, pan=0.0, wet=0.3):
        i = int(round(start * SR))
        if i >= self.n or i < 0:
            return
        m = mono[: self.n - i] * gain
        left = np.cos((pan + 1) * np.pi / 4)
        right = np.sin((pan + 1) * np.pi / 4)
        self.dry[i:i + len(m), 0] += m * left
        self.dry[i:i + len(m), 1] += m * right
        self.send[i:i + len(m), 0] += m * left * wet
        self.send[i:i + len(m), 1] += m * right * wet

    def render(self, loop=True, rt60=2.6, wet=1.0, damp=4500, predelay=0.02):
        out = self.dry + wet * reverb(self.send, rt60, damp, predelay)[: self.n]
        if loop:                                            # la queue revient au début : boucle sans couture
            tail = out[self.loop_n:]
            out = out[: self.loop_n].copy()
            out[: len(tail)] += tail[: self.loop_n]
        return out


_ir_cache = {}


def reverb(x, rt60=2.6, damp=4500, predelay=0.02):
    key = (rt60, damp, predelay)
    if key not in _ir_cache:
        n = int(rt60 * 1.3 * SR)
        t = np.arange(n) / SR
        rng = np.random.default_rng(77)
        ir = rng.standard_normal((n, 2)) * np.exp(-6.9 * t / rt60)[:, None]
        ir = signal.sosfilt(signal.butter(1, damp, "lowpass", fs=SR, output="sos"), ir, axis=0)
        ir = signal.sosfilt(signal.butter(1, 180, "highpass", fs=SR, output="sos"), ir, axis=0)
        ir[: int(0.06 * SR)] *= np.linspace(0.2, 1, int(0.06 * SR))[:, None]
        ir = np.vstack([np.zeros((int(predelay * SR), 2)), ir])
        ir /= np.sqrt(np.sum(ir ** 2, axis=0))
        _ir_cache[key] = ir
    ir = _ir_cache[key]
    if x.ndim == 1:
        x = np.stack([x, x], axis=1)
    return np.stack([signal.fftconvolve(x[:, c], ir[:, c]) for c in range(2)], axis=1)


def rms_db(x):
    return 20 * np.log10(np.sqrt(np.mean(x ** 2)) + 1e-12)


def master(x, target_rms_db=None, peak_db=-1.0):
    """Écrêtage doux puis niveau : RMS visé (musiques) ou crête visée (bruitages)."""
    x = x - np.mean(x, axis=0)
    if target_rms_db is not None:
        x = x * db(target_rms_db - rms_db(x))
        lim = db(peak_db)
        x = np.tanh(x / lim * 0.9) * lim / np.tanh(0.9) if np.max(np.abs(x)) > lim * 0.8 else x
        x = np.clip(x, -lim, lim)
    else:
        x = x / (np.max(np.abs(x)) + 1e-12) * db(peak_db)
    return x
