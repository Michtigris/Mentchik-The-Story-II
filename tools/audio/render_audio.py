"""Fabrique la bande-son du jeu dans res://audio/ (musiques .ogg, bruitages .wav).

    python tools/audio/render_audio.py            # tout
    python tools/audio/render_audio.py intro sfx  # seulement ces groupes / ces noms

Style : fantasy orchestral sombre (cordes, cuivres, chœurs, timbales, cloches) et bruitages réalistes.
Tout est synthétisé par synth.py ; aucun son repris d'ailleurs.
"""
import os
import sys

import numpy as np
import soundfile as sf

import synth as S
from synth import SR

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
OUT = os.path.join(ROOT, "audio")
rng = np.random.default_rng(42)


# ----------------------------------------------------------------- sorties
def write_music(name, x, rms_db=-21.0):
    x = S.master(x, target_rms_db=rms_db, peak_db=-1.5)
    path = os.path.join(OUT, "music", name + ".ogg")
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with sf.SoundFile(path, "w", SR, 2, format="OGG", subtype="VORBIS") as f:
        for i in range(0, len(x), SR):                      # par morceaux : libsndfile n'aime pas les gros blocs
            f.write(x[i:i + SR])
    print("musique %-10s %6.1f s  rms %6.1f dB  crête %5.1f dB" % (
        name, len(x) / SR, S.rms_db(x), 20 * np.log10(np.max(np.abs(x)))))


def write_sfx(name, x, peak_db):
    x = np.asarray(x, dtype=float)
    x = S.master(x, peak_db=peak_db)
    edge = int(0.003 * SR)
    x[:edge] *= np.linspace(0, 1, edge)
    x[-edge:] *= np.linspace(1, 0, edge)
    path = os.path.join(OUT, "sfx", name + ".wav")
    os.makedirs(os.path.dirname(path), exist_ok=True)
    sf.write(path, x, SR, subtype="PCM_16")
    print("bruitage %-14s %5.2f s  rms %6.1f dB  crête %5.1f dB" % (name, len(x) / SR, S.rms_db(x), peak_db))


# ----------------------------------------------------------------- outils
def t_of(n):
    return np.arange(n) / SR


def buf(seconds):
    return np.zeros(int(seconds * SR))


def put(dst, src, start, gain=1.0):
    i = int(start * SR)
    src = src[: max(0, len(dst) - i)]
    dst[i:i + len(src)] += src * gain


def room(x, rt60=1.2, wet=0.25, tail=None):
    """Réverbération mono pour un bruitage."""
    tail = rt60 * 0.8 if tail is None else tail
    x = np.concatenate([x, np.zeros(int(tail * SR))])
    w = S.reverb(x, rt60, 5000, 0.01).mean(axis=1)[: len(x)]
    out = x + wet * w * 6.0
    fade = int(0.15 * SR)
    out[-fade:] *= np.linspace(1, 0, fade)
    return out


def trem(x, rate=11.0, depth=0.5):
    return x * (1 - depth + depth * np.abs(np.sin(np.pi * rate * t_of(len(x)))))


def chord(m, inst, notes, start, dur, gain, pan=0.0, wet=0.35, spread=0.5, fx=None, **kw):
    for i, note in enumerate(notes):
        p = pan + (spread * (i / max(1, len(notes) - 1) - 0.5) if len(notes) > 1 else 0.0)
        x = inst(note, dur, **kw)
        m.add(fx(x) if fx else x, start, gain, float(np.clip(p, -1, 1)), wet)


def line(m, inst, notes, start, gain, pan=0.0, wet=0.35, unit=1.0, legato=1.0, **kw):
    """notes : [(note ou 0, durée)] ; durées en `unit` secondes."""
    t = start
    for note, d in notes:
        if note:
            m.add(inst(note, d * unit * legato, **kw), t, gain, pan, wet)
        t += d * unit
    return t


# ================================================================= MUSIQUES
def music_intro():
    """40,6 s calées sur les plans : ville (0), toit et démon (5,5 / 7,0), rayons (10,5), rage (15,0),
    vitrail brisé (17,6), onde de choc (19,2), gargouilles (23,4), héros (30,4 / 32,8 / 35,0 / 37,0)."""
    m = S.Mix(40.6, tail=0.0)

    # --- 1. Chartres paisible : cordes chaudes, harpe, flûte (fa majeur)
    chord(m, S.strings, [53, 57, 60, 65], 0.0, 2.9, 0.085, attack=0.6, release=0.6, cut=2200)
    chord(m, S.strings, [52, 55, 60, 64], 2.75, 2.7, 0.085, attack=0.4, release=0.25, cut=2200)
    for k, note in enumerate([53, 60, 65, 69, 72, 69, 65, 60]):
        m.add(S.harp(note), 0.1 + k * 0.33, 0.11, -0.3 + k * 0.05, 0.4)
    for k, note in enumerate([52, 60, 64, 67, 72, 67, 64, 60]):
        m.add(S.harp(note), 2.85 + k * 0.33, 0.11, -0.3 + k * 0.05, 0.4)
    line(m, S.flute, [(81, 0.8), (84, 0.6), (77, 1.3), (79, 0.65), (76, 0.6), (72, 0.55), (79, 0.9)], 0.15, 0.085, 0.25, 0.45, legato=0.95)

    # --- 2. Le toit, l'invocation : bourdon grave, triton, chœur d'hommes
    low = dict(attack=0.3, release=0.6, cut=1300)
    chord(m, S.strings, [38, 50], 5.5, 5.0, 0.16, fx=lambda x: trem(x, 9, 0.35), spread=0.2, **low)
    chord(m, S.strings, [44, 56], 7.0, 3.5, 0.10, fx=lambda x: trem(x, 12, 0.5), spread=0.3, **low)
    chord(m, S.choir, [50, 56], 6.0, 4.3, 0.10, vowel=S.FORMANT_OO, attack=1.2, release=0.5)
    m.add(S.cymbal(0.7, 1.45, swell=True), 5.55, 1.0, 0.0, 0.5)
    m.add(S.taiko(1.0, 52), 7.0, 0.55, 0.0, 0.5)
    m.add(S.timpani(38, 0.9), 7.0, 0.4, 0.2, 0.5)
    chord(m, S.brass, [38, 50, 53, 56], 7.0, 1.1, 0.16, bright=2000, vel=0.9)
    for t in [7.9, 8.25, 9.75, 10.1]:
        m.add(S.taiko(0.5, 48), t, 0.3, 0.0, 0.5)
    for t in [8.55, 8.87, 9.19]:                                       # le rire : cuivres graves en secondes mineures
        chord(m, S.brass, [50, 51], t, 0.2, 0.14, bright=2400, vel=0.9, attack=0.02, release=0.1)

    # --- 3. Les rayons du vitrail : lumière (ré majeur), une note par gemme
    chord(m, S.strings, [38], 10.5, 4.5, 0.09, **low)
    chord(m, S.choir, [62, 66, 69, 74], 10.5, 4.3, 0.085, vowel=S.FORMANT_AH, attack=1.6, release=0.3)
    chord(m, S.strings, [81, 86], 10.5, 4.4, 0.04, fx=lambda x: trem(x, 13, 0.6), attack=0.8, release=0.2, cut=5000)
    for i, note in enumerate([62, 66, 69, 74, 76, 78, 81, 86, 90]):
        t = 10.62 + i * 0.36
        m.add(S.harp(note), t, 0.13, -0.4 + i * 0.1, 0.5)
        m.add(S.bell(note + 12, 1.4), t, 0.05 + i * 0.004, -0.4 + i * 0.1, 0.6)

    # --- 4. La rage : roulement de timbales, cuivres qui montent
    for k, t in enumerate(np.arange(15.0, 17.55, 0.085)):
        m.add(S.timpani(38, 0.2 + 0.8 * (k / 30.0) ** 1.5, 0.8), float(t), 0.3, 0.2, 0.45)
    for t, notes, vel, d in [(15.0, [50, 56], 0.55, 0.8), (15.8, [51, 57], 0.75, 0.8), (16.6, [52, 58, 64], 1.0, 1.0)]:
        chord(m, S.brass, notes, t, d, 0.16, bright=2600, vel=vel, release=0.05)
    for k in range(8):
        chord(m, S.strings, [62 + k, 74 + k], 15.0 + k * 0.325, 0.34, 0.05 + k * 0.008,
              fx=lambda x: trem(x, 14, 0.6), attack=0.03, release=0.05, cut=4500)
    m.add(S.cymbal(1.0, 1.6, swell=True), 16.0, 1.0, 0.0, 0.5)

    # --- 5. Le vitrail éclate, puis l'onde de choc : tutti, glas, lamentation
    def tutti(t, bass, notes, power=1.0, dur=0.9):
        m.add(S.taiko(1.2, 50), t, 0.8 * power, -0.1, 0.5)
        m.add(S.taiko(1.0, 62), t + 0.012, 0.5 * power, 0.2, 0.5)
        m.add(S.timpani(bass, 1.0), t, 0.5 * power, 0.2, 0.5)
        m.add(S.cymbal(1.0, 2.8), t, 0.9 * power, 0.0, 0.5)
        chord(m, S.brass, [bass, bass + 12] + notes[:2], t, dur, 0.17 * power, bright=2800, vel=1.0)
        chord(m, S.choir, notes, t, dur, 0.11 * power, attack=0.04, release=0.6)
        chord(m, S.strings, [bass + 12] + notes, t, dur, 0.09 * power, attack=0.03, cut=4000)

    tutti(17.6, 38, [62, 65, 69, 74])
    m.add(S.bell(50, 4.5), 17.62, 0.5, 0.0, 0.6)
    tutti(19.2, 46, [58, 61, 65, 70], 0.9, 1.0)
    lament = [(46, [58, 61, 65], 77), (45, [57, 60, 65], 72), (43, [58, 62, 67], 70), (45, [57, 61, 64], 73)]
    for k, (bass, notes, top) in enumerate(lament):
        t = 19.2 + k * 1.05
        chord(m, S.strings, [bass, bass + 12] + notes, t, 1.05, 0.085, attack=0.12, release=0.35, cut=2600)
        chord(m, S.choir, notes, t, 1.05, 0.06, vowel=S.FORMANT_OH, attack=0.2, release=0.4)
        m.add(S.strings(top, 1.0, attack=0.12, cut=4200), t, 0.10, 0.3, 0.45)
        if k:
            m.add(S.taiko(0.6, 48), t, 0.4, 0.0, 0.5)
    m.add(S.bell(50, 4.0), 21.3, 0.35, 0.0, 0.6)

    # --- 6. Les gargouilles : marche au galop, cuivres graves (ré mineur, 137 à la noire)
    beat = 1.75 / 4
    t0 = 23.4
    bars = [(38, [50, 53, 57]), (39, [51, 55, 58]), (38, [50, 53, 57]), (33, [49, 52, 57])]
    m.add(S.cymbal(0.8, 2.5), t0, 0.7, 0.0, 0.5)
    for b, (bass, notes) in enumerate(bars):
        tb = t0 + b * 1.75
        grow = 0.8 + 0.07 * b
        m.add(S.strings(bass, 1.7, attack=0.04, cut=1500), tb, 0.15 * grow, 0.3, 0.3)
        m.add(S.timpani(bass if bass > 35 else bass + 12, 0.9), tb, 0.4 * grow, 0.2, 0.45)
        chord(m, S.choir, notes, tb, 1.6, 0.06 * grow, vowel=S.FORMANT_OH, attack=0.08, release=0.2)
        for q in range(4):
            for off, vel in [(0.0, 1.0), (0.5, 0.6), (0.75, 0.75)]:
                t = tb + (q + off) * beat
                m.add(S.spiccato(bass + 12, 0.2, vel), t, 0.20 * grow, 0.35, 0.25)
                m.add(S.spiccato(notes[2], 0.2, vel), t, 0.12 * grow, -0.35, 0.25)
            m.add(S.taiko(1.0 if q % 2 == 0 else 0.55, 55), tb + q * beat, 0.5 * grow, -0.1, 0.45)
            if q % 2 == 1:
                m.add(S.snare(0.8), tb + q * beat, 0.3 * grow, 0.15, 0.35)
        m.add(S.taiko(0.7, 62), tb + 3.5 * beat, 0.4 * grow, 0.1, 0.45)
    theme = [(50, 2), (53, 1), (57, 1), (58, 2), (55, 1), (51, 1), (50, 1), (53, 1), (57, 1), (62, 1), (61, 3), (64, 1)]
    line(m, S.brass, theme, t0, 0.22, -0.15, 0.4, unit=beat, legato=0.92, bright=2300, vel=0.95)
    line(m, S.brass, [(n - 12, d) for n, d in theme], t0, 0.12, 0.15, 0.4, unit=beat, legato=0.92, bright=1800, vel=0.9)
    m.add(S.cymbal(0.9, 1.0, swell=True), 29.4, 0.9, 0.0, 0.5)
    m.add(S.taiko(1.2, 50), 30.4, 0.7, 0.0, 0.55)

    # --- 7. Mentchik : le thème au cor, noble, jusqu'à l'accord de ré majeur
    warm = dict(attack=0.25, release=0.5, cut=2400)
    chord(m, S.strings, [46, 58, 62, 65], 30.4, 2.4, 0.085, **warm)
    chord(m, S.strings, [48, 60, 64, 67], 32.8, 2.2, 0.095, **warm)
    chord(m, S.strings, [45, 57, 62, 64], 35.0, 1.0, 0.105, **warm)
    chord(m, S.strings, [45, 57, 61, 64], 36.0, 1.0, 0.115, attack=0.1, release=0.2, cut=3000)
    horn = [(62, 1.2), (65, 0.45), (70, 0.75), (69, 0.75), (67, 0.7), (64, 0.75), (64, 0.95), (69, 0.5), (73, 0.55)]
    line(m, S.brass, horn, 30.4, 0.21, -0.1, 0.5, legato=0.97, dark=800, bright=1900, vel=0.75, attack=0.07)
    for k, t in enumerate(np.arange(36.3, 36.98, 0.08)):
        m.add(S.timpani(45, 0.3 + 0.08 * k, 0.6), float(t), 0.3, 0.2, 0.45)
    m.add(S.cymbal(0.8, 1.0, swell=True), 36.0, 0.8, 0.0, 0.5)
    t = 37.0
    m.add(S.taiko(1.1, 50), t, 0.7, -0.1, 0.5)
    m.add(S.timpani(38, 1.0, 2.4), t, 0.5, 0.2, 0.5)
    m.add(S.cymbal(1.0, 3.2), t, 0.8, 0.0, 0.5)
    m.add(S.bell(62, 3.4), t, 0.4, 0.0, 0.6)
    chord(m, S.strings, [38, 50, 57, 62, 66, 69, 74, 78], t, 2.5, 0.07, attack=0.05, release=0.9, cut=3800)
    chord(m, S.brass, [50, 57, 62, 66, 74], t, 2.4, 0.11, bright=2500, vel=0.9, release=0.7)
    chord(m, S.choir, [62, 66, 69, 74], t, 2.4, 0.085, attack=0.08, release=0.9)

    out = m.render(loop=False, rt60=3.0)
    fade = int(0.5 * SR)
    out[-fade:] *= np.linspace(1, 0, fade)[:, None]
    write_music("intro", out, -22.0)


# ----------------------------------------------------------------- arrangeur d'orchestre
PITCH = {"C": 0, "D": 2, "E": 4, "F": 5, "G": 7, "A": 9, "B": 11}
QUALITY = {"": [0, 4, 7], "m": [0, 3, 7], "dim": [0, 3, 6], "sus": [0, 5, 7], "7": [0, 4, 7, 10], "m7": [0, 3, 7, 10]}


def _pc(name):
    pc = PITCH[name[0]]
    rest = name[1:]
    while rest[:1] in ("#", "b"):
        pc += 1 if rest[0] == "#" else -1
        rest = rest[1:]
    return pc % 12, rest


def note_number(name):
    pc, octave = _pc(name)
    return 12 * (int(octave) + 1) + pc


def parse_melody(text):
    out = []
    for token in text.replace("|", " ").split():
        name, beats = token.split(":")
        out.append((0 if name == "R" else note_number(name), float(beats)))
    return out


def fit(note, lo, hi):
    while note < lo:
        note += 12
    while note > hi:
        note -= 12
    return note


VOICES = {  # instrument de mélodie -> (fonction, gain, réglages)
    "horn": (S.brass, 0.21, dict(dark=800, bright=2000, vel=0.8, attack=0.06)),
    "brass": (S.brass, 0.20, dict(bright=2600, vel=0.95)),
    "trombone": (S.brass, 0.24, dict(dark=700, bright=2100, vel=1.0, attack=0.04)),
    "violins": (S.strings, 0.14, dict(cut=4200, attack=0.07)),
    "cello": (S.strings, 0.17, dict(cut=2000, attack=0.09)),
    "flute": (S.flute, 0.11, dict()),
    "choir": (S.choir, 0.09, dict(attack=0.1, release=0.3)),
}


def arrange(name, bpm, bpb, sections, rms=-21.0, rt60=2.8):
    """Rend un morceau en boucle. Une section : accords (un par mesure), couches d'orchestre, mélodies.
    Couches : bass pad choir organ gallop eighths harp pizz taiko snare timp stab bell crash swell roll."""
    beat = 60.0 / bpm
    bar = bpb * beat
    total = sum(len(sec["chords"].split()) for sec in sections)
    m = S.Mix(total * bar, tail=6.0)
    t = 0.0
    for sec in sections:
        chords = sec["chords"].split()
        L = sec["layers"]
        vowel = sec.get("vowel", S.FORMANT_AH)

        def g(layer, base):
            return base * L[layer] * sec.get("dyn", 1.0)

        for b, chord_name in enumerate(chords):
            pc, quality = _pc(chord_name)
            iv = QUALITY[quality]
            bass = 36 + pc if pc <= 7 else 24 + pc
            low = [bass + 12 + i for i in iv]
            mid = sorted(fit(bass + i, 55, 66) for i in iv)
            tb = t + b * bar
            if "bass" in L:
                m.add(S.strings(bass, bar * 0.98, attack=0.05, cut=1400), tb, g("bass", 0.15), 0.3, 0.3)
                m.add(S.strings(bass + 12, bar * 0.98, attack=0.05, cut=1600), tb, g("bass", 0.08), 0.2, 0.3)
            if "pad" in L:
                chord(m, S.strings, mid, tb, bar, g("pad", 0.07), attack=0.15, release=0.4, cut=2600)
            if "choir" in L:
                chord(m, S.choir, mid, tb, bar * 0.97, g("choir", 0.055), vowel=vowel, attack=0.12, release=0.4)
            if "organ" in L:
                chord(m, S.organ, [bass + 12] + mid, tb, bar * 0.98, g("organ", 0.04), wet=0.5)
            if "gallop" in L:
                for q in range(bpb):
                    for off, vel in [(0.0, 1.0), (0.5, 0.6), (0.75, 0.75)]:
                        at = tb + (q + off) * beat
                        m.add(S.spiccato(bass + 12, 0.2, vel), at, g("gallop", 0.20), 0.35, 0.25)
                        m.add(S.spiccato(low[min(2, len(low) - 1)], 0.2, vel), at, g("gallop", 0.12), -0.35, 0.25)
            if "eighths" in L:
                tones = low + [low[0] + 12]
                order = [0, 2, 1, 2, 3, 2, 1, 2] if bpb == 4 else [0, 1, 2, 3, 2, 1]
                for k in range(bpb * 2):
                    vel = 1.0 if k % 2 == 0 else 0.65
                    m.add(S.spiccato(tones[order[k % len(order)] % len(tones)] + 12, 0.25, vel), tb + k * beat / 2, g("eighths", 0.16), -0.3, 0.25)
                    if k % 2 == 0:
                        m.add(S.spiccato(bass + 12, 0.25, 0.9), tb + k * beat / 2, g("eighths", 0.13), 0.35, 0.25)
            if "harp" in L:
                tones = [bass + 12] + mid + [mid[0] + 12, mid[1] + 12]
                steps = bpb * 2
                for k in range(steps):
                    idx = k if k < len(tones) else 2 * (len(tones) - 1) - k
                    m.add(S.harp(tones[max(0, idx) % len(tones)]), tb + k * beat / 2, g("harp", 0.10), -0.4 + 0.8 * k / steps, 0.45)
            if "pizz" in L:
                m.add(S.pizzicato(bass + 12), tb, g("pizz", 0.2), 0.3, 0.3)
                for q in range(1, bpb):
                    for i, note in enumerate(mid):
                        m.add(S.pizzicato(note), tb + q * beat, g("pizz", 0.07), -0.3 + 0.2 * i, 0.3)
            if "taiko" in L:
                hits = [(0, 1.0, 52), (1.5, 0.6, 60), (2, 0.9, 52), (3.5, 0.55, 62)] if bpb == 4 else [(0, 1.0, 52), (2, 0.5, 60)]
                if bpb == 4 and b % 2 == 1:
                    hits = hits + [(3, 0.7, 56)]
                for q, vel, pitch in hits:
                    m.add(S.taiko(vel, pitch), tb + q * beat, g("taiko", 0.5), -0.1, 0.45)
            if "snare" in L:
                hits = [(1, 0.8), (3, 0.9), (3.5, 0.4), (3.75, 0.5)] if bpb == 4 else [(1, 0.5), (2, 0.6)]
                for q, vel in hits:
                    m.add(S.snare(vel), tb + q * beat, g("snare", 0.28), 0.15, 0.35)
            if "timp" in L and b % 2 == 0:
                m.add(S.timpani(fit(bass, 38, 49), 0.9), tb, g("timp", 0.4), 0.2, 0.45)
            if "stab" in L:
                notes = [bass + 12] + mid
                chord(m, S.brass, notes, tb, beat * 0.9, g("stab", 0.10), bright=2600, vel=1.0, attack=0.02, release=0.12)
                if bpb == 4:
                    chord(m, S.brass, notes, tb + 2.5 * beat, beat * 0.4, g("stab", 0.08), bright=2600, vel=0.9, attack=0.02, release=0.1)
            if "bell" in L and b % 4 == 0:
                m.add(S.bell(fit(bass, 50, 61), 4.5), tb, g("bell", 0.3), 0.0, 0.6)
        end = t + len(chords) * bar
        if "crash" in L:
            m.add(S.cymbal(0.9, 2.6), t, g("crash", 0.7), 0.0, 0.5)
        if "swell" in L:
            d = min(bar, 1.8)
            m.add(S.cymbal(0.9, d, swell=True), end - d, g("swell", 0.9), 0.0, 0.5)
        if "roll" in L:
            pc, _ = _pc(chords[-1])
            note = fit(36 + pc, 38, 49)
            hits = np.arange(end - min(bar, 1.6), end - 0.03, 0.085)
            for k, at in enumerate(hits):
                m.add(S.timpani(note, 0.25 + 0.75 * (k / len(hits)) ** 1.5, 0.7), float(at), g("roll", 0.3), 0.2, 0.45)
        for voice, text, shift, gain, pan in sec.get("melody", []):
            notes = parse_melody(text)
            length = sum(d for _, d in notes)
            assert abs(length - len(chords) * bpb) < 1e-6, "%s : mélodie de %s temps pour %s" % (name, length, len(chords) * bpb)
            fn, base, kw = VOICES[voice]
            line(m, fn, [(n + shift if n else 0, d) for n, d in notes], t, base * gain * sec.get("dyn", 1.0), pan, 0.4, unit=beat, legato=0.96, **kw)
        t = end
    write_music(name, m.render(loop=True, rt60=rt60), rms)


def L(text, **levels):
    """« bass pad taiko » -> {couche: 1.0}, avec des niveaux particuliers en plus."""
    out = {k: 1.0 for k in text.split()}
    out.update(levels)
    return out


HERO = "D4:1.5 F4:.5 A4:2 | G4:1 F4:1 E4:1 D4:1 | D4:1.5 F4:.5 Bb4:2 | A4:1 G4:1 E4:2 | " \
       "D4:1.5 F4:.5 A4:1 D5:1 | C5:1 A4:1 F4:2 | Bb4:1.5 A4:.5 G4:1 F4:1 | E4:2 A4:1 C#5:1"


def music_level_1():
    """La marche des vitraux : ré mineur, le thème de Mentchik au cor."""
    b_theme = "Bb4:2 D5:1 G5:1 | F5:3 E5:.5 D5:.5 | D5:2 F5:1 Bb5:1 | A5:3 G5:.5 F5:.5 | " \
              "G5:2 Bb5:1 A5:1 | F5:2 D5:2 | E5:1 G5:1 Bb5:1 A5:1 | A5:4"
    bridge = "A3:2 C4:2 | G3:2 E4:2 | D4:2 Bb3:2 | A3:4 | D4:2 F4:2 | C4:2 A3:2 | Bb3:2 D4:2 | C#4:2 E4:2"
    a = "Dm Dm Bb C Dm Dm Bb A"
    arrange("level_1", 132, 4, [
        dict(chords=a, layers=L("gallop bass taiko timp crash", taiko=0.8), melody=[("horn", HERO, 0, 1.0, -0.15)]),
        dict(chords="Gm Dm Bb F Gm Dm A A", layers=L("eighths bass pad choir taiko swell", taiko=0.6, choir=0.8),
             melody=[("violins", b_theme, 0, 1.0, 0.25)]),
        dict(chords=a, layers=L("gallop bass choir taiko timp snare bell stab crash", stab=0.7, snare=0.7), vowel=S.FORMANT_OH,
             melody=[("horn", HERO, 0, 1.0, -0.15), ("violins", HERO, 12, 0.8, 0.3)]),
        dict(chords="F C Gm Dm Bb F Gm A", layers=L("harp pad bass pizz roll swell", pad=0.8, bass=0.7), dyn=0.9,
             melody=[("cello", bridge, 0, 1.0, 0.2)]),
    ])


def music_level_2():
    """La crypte : valse sombre en sol mineur, pizzicati, harpe, flûte."""
    a = "Gm Gm D D Gm Gm Eb D Gm Gm Cm Cm Eb D Gm Gm"
    a_theme = "G4:2 Bb4:1 | D5:3 | C5:2 A4:1 | F#4:3 | G4:2 Bb4:1 | D5:2 G5:1 | G5:2 Eb5:1 | D5:3 | " \
              "Bb4:2 D5:1 | G5:3 | Eb5:2 C5:1 | G4:3 | G4:1 Bb4:1 Eb5:1 | D5:2 C5:1 | Bb4:3 | G4:3"
    b_theme = "G5:3 | Bb5:2 G5:1 | F5:3 | D5:2 F5:1 | Eb5:3 | G5:2 Eb5:1 | D5:3 | F#5:2 A5:1 | " \
              "Bb5:3 | G5:2 Eb5:1 | A5:3 | F5:2 C5:1 | D5:3 | Bb4:2 G4:1 | A4:3 | D5:3"
    arrange("level_2", 144, 3, [
        dict(chords=a, layers=L("pizz harp bass", bass=0.6, harp=0.8), melody=[("flute", a_theme, 12, 1.0, 0.2)]),
        dict(chords="Eb Eb Bb Bb Cm Cm D D Eb Eb F F Gm Gm D D", layers=L("pad choir pizz bass timp bell swell", timp=0.6, choir=0.9),
             vowel=S.FORMANT_OO, melody=[("violins", b_theme, 0, 1.0, 0.25)]),
        dict(chords=a, layers=L("eighths pizz taiko choir bass bell crash roll", taiko=0.7, eighths=0.8, pizz=0.7), vowel=S.FORMANT_OH,
             melody=[("horn", a_theme, 0, 1.0, -0.15), ("violins", a_theme, 12, 0.75, 0.3)]),
    ], rt60=3.2)


def music_level_3():
    """L'assaut : mi mineur, rapide, cuivres et caisse claire."""
    a = "Em Em C D Em Em C B"
    a_theme = "E4:1 G4:1 B4:2 | A4:.5 G4:.5 F#4:1 E4:2 | E4:1 G4:1 C5:2 | B4:.5 A4:.5 F#4:1 D4:2 | " \
              "E4:1 G4:1 B4:1 E5:1 | D5:1 B4:1 G4:2 | C5:1.5 B4:.5 A4:1 G4:1 | F#4:2 B4:2"
    b_theme = "C5:2 E5:1 A5:1 | G5:3 E5:1 | F#5:2 A5:1 D6:1 | B5:4 | A5:2 C6:1 A5:1 | G5:2 E5:2 | E5:1 G5:1 C6:1 B5:1 | B5:4"
    bridge = "E4:2 G4:2 | D4:2 B3:2 | C4:2 E4:2 | B3:4 | E4:2 G4:2 | G4:2 D4:2 | D#4:2 F#4:2 | B4:4"
    arrange("level_3", 152, 4, [
        dict(chords=a, layers=L("eighths bass taiko snare timp crash", snare=0.7), melody=[("brass", a_theme, 0, 1.0, -0.15)]),
        dict(chords="Am Em D G Am Em C B", layers=L("gallop pad choir bass taiko swell", gallop=0.8),
             melody=[("violins", b_theme, 0, 1.0, 0.25)]),
        dict(chords=a, layers=L("eighths bass taiko snare timp choir bell stab crash", stab=0.7), vowel=S.FORMANT_OH,
             melody=[("brass", a_theme, 0, 1.0, -0.15), ("violins", a_theme, 12, 0.8, 0.3)]),
        dict(chords="C G Am Em C G B B", layers=L("harp pad pizz bass roll swell", bass=0.7), dyn=0.9,
             melody=[("horn", bridge, 0, 1.0, 0.1)]),
    ])


def music_meadow():
    """La prairie du tutoriel : fa majeur, harpe, flûte, cordes chaudes. Aucune percussion."""
    a_theme = "A5:1 C6:1 F5:2 | G5:1 E5:1 C5:2 | F5:1 A5:1 D6:2 | D6:1 Bb5:1 F5:2 | " \
              "A5:1.5 Bb5:.5 C6:2 | C6:1 G5:1 E5:2 | D5:1 F5:1 Bb5:1 A5:1 | G5:4"
    b_theme = "D5:2 F5:1 A5:1 | Bb5:2 F5:2 | A5:2 F5:1 C5:1 | E5:3 G5:1 | F5:2 A5:1 D6:1 | D6:2 Bb5:2 | C6:1 Bb5:1 G5:1 E5:1 | F5:4"
    arrange("meadow", 104, 4, [
        dict(chords="F C Dm Bb F C Bb C", layers=L("harp pizz pad bass", pad=0.7, bass=0.5, pizz=0.8), melody=[("flute", a_theme, 0, 1.0, 0.2)]),
        dict(chords="Dm Bb F C Dm Bb C F", layers=L("harp pad bass pizz choir", bass=0.6, choir=0.5, pizz=0.6), vowel=S.FORMANT_OO,
             melody=[("violins", b_theme, 0, 0.9, 0.2), ("cello", b_theme, -24, 0.5, -0.2)]),
    ], rms=-23.0, rt60=2.2)


def music_menu():
    """Le menu : la cathédrale la nuit. Orgue, chœur, cloche, et le thème de Mentchik au cor, lent."""
    a_theme = "D4:1.5 F4:.5 A4:2 | G4:1 F4:1 D4:2 | C4:1.5 F4:.5 A4:2 | G4:2 E4:2 | " \
              "D4:1.5 F4:.5 A4:1 D5:1 | D5:1 Bb4:1 F4:2 | G4:1 Bb4:1 D5:1 Bb4:1 | A4:2 C#5:2"
    b_theme = "D5:2 F5:2 | E5:2 G5:2 | A5:3 F5:1 | D5:4 | Bb4:2 D5:2 | C#5:2 E5:2 | F5:1 E5:1 D5:2 | D5:4"
    arrange("menu", 66, 4, [
        dict(chords="Dm Bb F C Dm Bb Gm A", layers=L("organ bass harp bell choir", choir=0.7, harp=0.8, bass=0.7), vowel=S.FORMANT_OO,
             melody=[("horn", a_theme, 0, 1.0, -0.1)]),
        dict(chords="Bb C Dm Dm Gm A Dm Dm", layers=L("pad choir organ bass timp harp bell", timp=0.5, organ=0.8),
             melody=[("violins", b_theme, 0, 1.0, 0.2), ("horn", b_theme, -12, 0.6, -0.2)]),
    ], rms=-22.0, rt60=3.6)


def music_boss():
    """Le colosse : ré mineur, très rapide, orgue, tambours lourds, trombones."""
    a = "Dm Dm Eb Eb Dm Dm C#dim A"
    a_theme = "D3:1 D3:.5 D3:.5 F3:1 A3:1 | Ab3:2 F3:2 | Eb3:1 Eb3:.5 Eb3:.5 G3:1 Bb3:1 | A3:2 G3:2 | " \
              "D3:1 D3:.5 D3:.5 F3:1 A3:1 | D4:2 C4:1 A3:1 | Bb3:2 G3:1 E3:1 | A3:2 C#4:2"
    b_theme = "D5:1.5 F5:.5 Bb5:2 | A5:1 G5:1 F5:2 | D5:1.5 G5:.5 Bb5:2 | A5:1 G5:1 D5:2 | " \
              "Eb5:1.5 G5:.5 Bb5:2 | C6:1 Bb5:1 G5:2 | A5:2 C#6:2 | E6:3 C#6:1"
    c_theme = "A4:2 F4:1 D4:1 | G4:2 E4:1 C4:1 | F4:2 D4:1 Bb3:1 | E4:2 C#4:2 | " \
              "A4:1 D5:1 F5:1 D5:1 | G4:1 C5:1 E5:1 C5:1 | F4:1 Bb4:1 D5:1 Bb4:1 | A4:1 C#5:1 E5:1 A5:1"
    arrange("boss", 168, 4, [
        dict(chords=a, layers=L("gallop bass taiko timp organ stab crash", taiko=1.2, organ=0.8, stab=0.8),
             melody=[("trombone", a_theme, 0, 1.0, -0.15)]),
        dict(chords="Bb Bb Gm Gm Eb Eb A A", layers=L("eighths choir pad bass taiko snare swell", choir=1.1),
             melody=[("violins", b_theme, 0, 1.0, 0.25)]),
        dict(chords=a, layers=L("gallop bass taiko timp organ stab choir snare bell crash", taiko=1.2), vowel=S.FORMANT_OH,
             melody=[("trombone", a_theme, 0, 1.0, -0.15), ("brass", a_theme, 12, 0.8, 0.2)]),
        dict(chords="Dm C Bb A Dm C Bb A", layers=L("gallop organ choir bass taiko timp snare roll swell", taiko=1.1),
             melody=[("violins", c_theme, 12, 0.9, 0.25), ("brass", c_theme, 0, 0.9, -0.2)]),
    ], rms=-20.0)


MUSIC = {"intro": music_intro, "menu": music_menu, "meadow": music_meadow, "level_1": music_level_1,
         "level_2": music_level_2, "level_3": music_level_3, "boss": music_boss}


# ================================================================= BRUITAGES
def env_ad(n, attack, tau):
    t = t_of(n)
    a = max(1, int(attack * SR))
    e = np.exp(-np.maximum(t - attack, 0) / tau)
    e[:a] *= np.linspace(0, 1, a) ** 1.5
    return e


def whoosh(dur, f_start, f_peak, f_end, q=2.0, peak_at=0.35, sharp=2.0):
    """Souffle d'air : bruit dans un filtre passe-bande dont la fréquence monte puis retombe."""
    n = int(dur * SR)
    x = np.linspace(0, 1, n)
    up = x < peak_at
    cut = np.where(up, f_start * (f_peak / f_start) ** (x / peak_at),
                   f_peak * (f_end / f_peak) ** ((x - peak_at) / (1 - peak_at)))
    e = np.where(up, (x / peak_at) ** sharp, ((1 - x) / (1 - peak_at)) ** (sharp * 1.3))
    return S.svf(S.noise(n), cut, q, "bp") * e


def thud(dur, f0, f1, tau, drop=0.02):
    n = int(dur * SR)
    t = t_of(n)
    f = f1 + (f0 - f1) * np.exp(-t / drop)
    return np.sin(2 * np.pi * np.cumsum(f) / SR) * np.exp(-t / tau)


def ring(dur, partials):
    """Partiels métalliques ou cristallins : [(fréquence, amplitude, tau)]."""
    n = int(dur * SR)
    t = t_of(n)
    out = np.zeros(n)
    for f, a, tau in partials:
        out += a * np.sin(2 * np.pi * f * t + rng.uniform(0, 6.28)) * np.exp(-t / tau)
    return out


def sfx_ui_open():
    x = buf(0.22)
    put(x, S._bp_noise(int(0.03 * SR), 1500, 5000) * env_ad(int(0.03 * SR), 0.001, 0.006), 0.0, 0.5)
    put(x, thud(0.06, 420, 300, 0.015), 0.0, 0.5)
    put(x, S.harp(81)[: int(0.2 * SR)] * np.exp(-t_of(int(0.2 * SR)) / 0.06), 0.004, 0.5)
    write_sfx("ui_open", x, -8.0)


def sfx_ui_close():
    x = buf(0.22)
    put(x, S._bp_noise(int(0.03 * SR), 900, 3500) * env_ad(int(0.03 * SR), 0.001, 0.007), 0.0, 0.5)
    put(x, thud(0.07, 300, 200, 0.02), 0.0, 0.6)
    put(x, S.harp(74)[: int(0.2 * SR)] * np.exp(-t_of(int(0.2 * SR)) / 0.05), 0.004, 0.4)
    write_sfx("ui_close", x, -8.0)


def sfx_attack():
    x = buf(0.28)
    put(x, whoosh(0.22, 500, 3800, 900, 2.2, 0.3), 0.0, 1.0)
    put(x, ring(0.2, [(3150, 1, 0.05), (4720, 0.7, 0.04), (6480, 0.5, 0.03)]), 0.05, 0.05)
    write_sfx("attack", x, -3.0)


def sfx_dash():
    x = buf(0.36)
    put(x, whoosh(0.34, 250, 2000, 400, 1.3, 0.25, 1.5), 0.0, 1.0)
    put(x, S._lp_noise(int(0.3 * SR), 300) * env_ad(int(0.3 * SR), 0.03, 0.08), 0.0, 0.6)
    write_sfx("dash", x, -4.0)


def sfx_jump():
    x = buf(0.2)
    put(x, whoosh(0.16, 500, 1700, 900, 1.2, 0.3), 0.0, 0.8)
    n = int(0.1 * SR)
    put(x, np.sin(2 * np.pi * np.cumsum(S.sweep(120, 210, n)) / SR) * env_ad(n, 0.008, 0.03), 0.0, 0.5)
    put(x, S._bp_noise(int(0.03 * SR), 1500, 4500) * env_ad(int(0.03 * SR), 0.001, 0.008), 0.0, 0.25)
    write_sfx("jump", x, -6.0)


def sfx_land():
    x = buf(0.2)
    put(x, thud(0.18, 130, 55, 0.05), 0.0, 1.0)
    put(x, S._lp_noise(int(0.08 * SR), 700) * env_ad(int(0.08 * SR), 0.001, 0.02), 0.0, 0.7)
    put(x, S._bp_noise(int(0.1 * SR), 2000, 6000) * env_ad(int(0.1 * SR), 0.002, 0.025), 0.004, 0.12)
    write_sfx("land", x, -5.0)


def sfx_hurt():
    x = buf(0.34)
    put(x, thud(0.25, 210, 70, 0.05, 0.015), 0.0, 1.0)
    put(x, S._bp_noise(int(0.15 * SR), 600, 2600) * env_ad(int(0.15 * SR), 0.001, 0.03), 0.0, 0.8)
    put(x, ring(0.25, [(1240, 1, 0.05), (2130, 0.6, 0.04), (3390, 0.4, 0.03), (5100, 0.2, 0.02)]), 0.004, 0.2)
    write_sfx("hurt", room(x, 0.5, 0.08, 0.15), -2.0)


def sfx_sword_throw():
    x = buf(0.5)
    put(x, whoosh(0.4, 400, 5200, 1500, 4.0, 0.45, 1.6), 0.0, 1.0)
    put(x, whoosh(0.3, 200, 900, 300, 1.0, 0.3), 0.0, 0.8)
    put(x, ring(0.4, [(2637, 1, 0.12), (3951, 0.6, 0.1), (5274, 0.4, 0.07)]), 0.1, 0.035)
    write_sfx("sword_throw", room(x, 0.7, 0.1, 0.2), -3.0)


def sfx_grenade_throw():
    x = buf(0.26)
    put(x, whoosh(0.22, 200, 1100, 350, 1.2, 0.3), 0.02, 1.0)
    put(x, ring(0.08, [(2900, 1, 0.012), (4300, 0.6, 0.01)]), 0.0, 0.25)
    put(x, S._bp_noise(int(0.02 * SR), 2000, 6000) * env_ad(int(0.02 * SR), 0.001, 0.004), 0.0, 0.3)
    write_sfx("grenade_throw", x, -5.0)


def sfx_explosion():
    dur = 1.3
    n = int(dur * SR)
    t = t_of(n)
    x = np.zeros(n)
    x += thud(dur, 110, 34, 0.32, 0.06) * 1.2
    x += S.svf(S.noise(n), S.sweep(2500, 120, n, 0.5), 0.7, "lp") * np.exp(-t / 0.28) * 0.5
    x += S._bp_noise(n, 1500, 7000) * np.exp(-t / 0.012) * 0.9                           # le claquement
    crackle = S._bp_noise(n, 800, 5000) * (rng.uniform(0, 1, n) > 0.9993).astype(float) * 30
    x += np.convolve(crackle, np.exp(-t_of(400) / 0.002))[:n] * np.exp(-t / 0.35) * 0.04   # débris
    x = np.tanh(x * 1.6)
    write_sfx("explosion", room(x, 1.4, 0.12, 0.5), -3.0)


def sfx_enemy_death():
    x = buf(0.6)
    put(x, thud(0.3, 170, 60, 0.06), 0.0, 1.0)
    put(x, S._bp_noise(int(0.1 * SR), 500, 2500) * env_ad(int(0.1 * SR), 0.001, 0.025), 0.0, 0.7)
    for k in range(14):                                                                 # la pierre qui s'effrite
        d = rng.uniform(0.02, 0.06)
        g = S._bp_noise(int(d * SR), rng.uniform(300, 900), rng.uniform(2000, 5000)) * env_ad(int(d * SR), 0.001, d / 4)
        put(x, g, 0.05 + 0.45 * (k / 14.0) ** 1.4 + rng.uniform(0, 0.02), 0.35 * (1 - k / 18.0))
    put(x, whoosh(0.35, 900, 500, 150, 1.0, 0.1), 0.05, 0.5)
    write_sfx("enemy_death", room(x, 0.6, 0.08, 0.15), -3.0)


def sfx_lightning():
    dur = 0.85
    n = int(dur * SR)
    t = t_of(n)
    x = np.zeros(n)
    hp = S.svf(S.noise(n), 2500, 0.7, "hp")
    x += hp * np.exp(-t / 0.018) * 1.0
    for at in [0.035, 0.07, 0.12]:                                                      # ramifications
        seg = np.exp(-np.maximum(t - at, 0) / 0.01) * (t >= at)
        x += hp * seg * 0.5
    buzz = np.sign(np.sin(2 * np.pi * 96 * t)) * S._bp_noise(n, 1500, 6000) * np.exp(-t / 0.09) * 0.35
    x += buzz
    rumble = S._lp_noise(n, 260) * (0.6 + 0.4 * np.sin(2 * np.pi * 7 * t + 1)) * np.exp(-t / 0.3) * (1 - np.exp(-t / 0.03))
    x += rumble * 1.3
    write_sfx("lightning", room(np.tanh(x * 1.3), 1.0, 0.1, 0.3), -3.0)


def sfx_vitrail_reward():
    m = S.Mix(2.6, tail=0.0)
    for k, note in enumerate([74, 78, 81, 86, 90]):
        m.add(S.bell(note, 1.8, 0.9), k * 0.09, 0.3, 0.0, 0.5)
        m.add(S.harp(note), k * 0.09, 0.25, 0.0, 0.5)
    for note in [62, 66, 69, 74]:
        m.add(S.choir(note, 1.2, attack=0.45, release=0.8), 0.15, 0.07, 0.0, 0.5)
    x = m.render(loop=False, rt60=1.8).mean(axis=1)
    fade = int(0.4 * SR)
    x[-fade:] *= np.linspace(1, 0, fade)
    write_sfx("vitrail_reward", x, -4.0)


def sfx_bell():
    x = S.bell(55, 3.6, 1.0) + 0.4 * S.bell(43, 3.6, 1.0)
    write_sfx("bell", room(x, 2.4, 0.12, 0.6), -6.0)


def sfx_chirp():
    x = buf(0.42)
    for at, f0, f1, f2, d in [(0.0, 3300, 4600, 3700, 0.07), (0.1, 4200, 3300, 4500, 0.06), (0.2, 3600, 5000, 4100, 0.09)]:
        n = int(d * SR)
        u = np.linspace(0, 1, n)
        f = np.where(u < 0.5, f0 + (f1 - f0) * u * 2, f1 + (f2 - f1) * (u - 0.5) * 2) * (1 + 0.03 * np.sin(2 * np.pi * 45 * u * d))
        ph = 2 * np.pi * np.cumsum(f) / SR
        put(x, (np.sin(ph) + 0.25 * np.sin(2 * ph)) * np.sin(np.pi * u) ** 1.5, at, 1.0)
    write_sfx("chirp", room(x, 0.9, 0.1, 0.3), -12.0)


def sfx_portal():
    dur = 1.5
    n = int(dur * SR)
    t = t_of(n)
    u = t / dur
    x = np.sin(2 * np.pi * np.cumsum(S.sweep(38, 95, n)) / SR) * (0.6 + 0.4 * np.sin(2 * np.pi * (6 + 14 * u) * t)) * u ** 1.2 * 0.9
    x += S.svf(S.noise(n), S.sweep(180, 4200, n, 1.4), 3.5, "bp") * u ** 2 * 0.9
    x += S.svf(S.noise(n), S.sweep(90, 700, n), 1.0, "lp") * u ** 1.5 * 0.5
    stop = int(0.03 * SR)
    x[-stop:] *= np.linspace(1, 0, stop)
    x = np.concatenate([x, np.zeros(int(0.4 * SR))])
    put(x, thud(0.35, 140, 42, 0.1), dur - 0.01, 1.3)
    write_sfx("portal", room(x, 1.6, 0.12, 0.5), -4.0)


def _voice(dur, f_curve, formants, rough=28.0, breath=0.3):
    """Gorge de monstre : source riche et rauque passée dans des formants."""
    n = int(dur * SR)
    t = t_of(n)
    f = f_curve * (1 + 0.04 * np.sin(2 * np.pi * rough * t) + 0.02 * S._lp_noise(n, 40))
    ph = np.cumsum(f) / SR
    src = 2 * (ph % 1.0) - 1 + 0.6 * (2 * ((ph * 0.5) % 1.0) - 1)                        # dent de scie + sous-octave
    src = src * (0.55 + 0.45 * np.sin(2 * np.pi * rough * t)) + S.noise(n) * breath
    out = np.zeros(n)
    for fc, q, a in formants:
        out += S.svf(src, fc, q, "bp") * a
    return out


def debris(dur, count, lo=300, hi=4000):
    """Gravats qui retombent : petits chocs de plus en plus espacés."""
    x = buf(dur)
    for k in range(count):
        d = rng.uniform(0.02, 0.07)
        g = S._bp_noise(int(d * SR), rng.uniform(lo, lo * 3), rng.uniform(hi * 0.5, hi)) * env_ad(int(d * SR), 0.001, d / 4)
        put(x, g, (dur - 0.1) * (k / float(count)) ** 1.5 + rng.uniform(0, 0.03), rng.uniform(0.3, 1.0) * (1 - k / (count * 1.3)))
    return x


def sfx_laugh():
    """Rire du démon : caverneux, chaque « ha » cogne dans le sol."""
    x = buf(1.6)
    for i in range(7):
        d = 0.17
        n = int(d * SR)
        f0 = 80.0 * 0.95 ** i
        v = _voice(d, S.sweep(f0 * 1.15, f0 * 0.8, n), [(420, 4, 1.0), (760, 5, 0.8), (1250, 5, 0.5), (2500, 6, 0.2)], 27, 0.35)
        put(x, v * np.sin(np.pi * np.linspace(0, 1, n)) ** 0.6, 0.02 + i * 0.2, 1.0 - i * 0.05)
        put(x, thud(0.25, 75, 36, 0.08), 0.02 + i * 0.2, 2.5 - i * 0.15)
    x = np.tanh(x / np.max(np.abs(x)) * 3.0)
    write_sfx("laugh", room(x, 2.2, 0.16, 0.8), -2.0)


def sfx_roar():
    """Rugissement : deux gorges superposées, souffle rauque, coup dans le grave."""
    dur = 2.1
    n = int(dur * SR)
    t = t_of(n)
    u = t / dur
    f = 60 + 75 * np.sin(np.pi * np.minimum(u * 4, 1) * 0.5) * (1 - u) ** 1.3
    low = _voice(dur, f, [(380, 3, 1.0), (760, 4, 0.8), (1500, 4, 0.45), (2700, 5, 0.2)], 31, 0.5)
    high = _voice(dur, f * 1.5, [(600, 3, 0.8), (1150, 4, 0.7), (2300, 4, 0.4)], 43, 0.5)
    scream = S._bp_noise(n, 1100, 3600) * (0.5 + 0.5 * np.sin(2 * np.pi * 38 * t)) * 2.0
    e = np.minimum(t / 0.06, 1) * (1 - u) ** 0.9
    x = (low + 0.6 * high + scream * (1 - u)) * e
    x = np.tanh(x / np.max(np.abs(x)) * 4.0)
    x += thud(dur, 85, 34, 0.5, 0.08)[:n] * 0.8 * e + S._lp_noise(n, 150) * e * 0.5
    write_sfx("roar", room(np.tanh(x), 2.4, 0.16, 0.9), -1.0)


def sfx_growl():
    """Grognement long et grave, qui enfle."""
    dur = 1.7
    n = int(dur * SR)
    t = t_of(n)
    u = t / dur
    f = 50 * (1 + 0.12 * np.sin(2 * np.pi * 1.3 * t)) * (1 + 0.25 * u * (1 - u) * 4)
    v = _voice(dur, f, [(320, 3, 1.0), (640, 4, 0.8), (1200, 4, 0.4), (2300, 5, 0.15)], 23, 0.5)
    e = np.minimum(t / 0.3, 1) ** 1.5 * np.minimum((dur - t) / 0.45, 1)
    x = np.tanh(v / np.max(np.abs(v)) * 3.5) * e
    x += np.sin(2 * np.pi * np.cumsum(f) / SR) * e * 0.6 + S._lp_noise(n, 140) * e * 0.5
    write_sfx("growl", room(np.tanh(x), 2.0, 0.14, 0.7), -2.0)


def sfx_screech():
    """Cri de gargouille : strident et éraillé."""
    dur = 0.75
    n = int(dur * SR)
    t = t_of(n)
    u = t / dur
    f = 430 * (1 + 0.75 * np.sin(np.pi * np.minimum(u * 2.2, 1)) - 0.35 * u)
    v = _voice(dur, f, [(1300, 4, 1.0), (2500, 5, 0.9), (3700, 5, 0.5), (700, 3, 0.5)], 57, 0.6)
    e = np.minimum(t / 0.03, 1) * (1 - u) ** 0.7
    x = np.tanh(v / np.max(np.abs(v)) * 3.0) * e
    write_sfx("screech", room(x, 1.6, 0.14, 0.6), -5.0)


def sfx_snarl():
    """Petite gargouille : grognement de gorge, court et hargneux."""
    dur = 0.6
    n = int(dur * SR)
    t = t_of(n)
    u = t / dur
    f = 150 * (1 + 0.25 * np.sin(np.pi * u)) * (1 - 0.25 * u)
    v = _voice(dur, f, [(650, 4, 1.0), (1350, 5, 0.9), (2500, 5, 0.5), (3600, 6, 0.2)], 41, 0.6)
    e = np.minimum(t / 0.04, 1) * (1 - u) ** 0.6 * (0.65 + 0.35 * np.sin(2 * np.pi * 19 * t))
    x = np.tanh(v / np.max(np.abs(v)) * 3.5) * e
    write_sfx("snarl", room(x, 1.0, 0.1, 0.3), -5.0)


def _rip(dur, lo, hi, rate):
    """Chair ou étoffe qu'on déchire : bruit haché en grains irréguliers, qui s'assombrit."""
    n = int(dur * SR)
    t = t_of(n)
    grains = np.zeros(n)
    at = 0.0
    while at < dur:
        d = rng.uniform(0.004, 0.014)
        i = int(at * SR)
        seg = min(n - i, int(d * SR))
        if seg > 4:
            grains[i:i + seg] = rng.uniform(0.4, 1.0) * np.exp(-np.arange(seg) / (seg / 3.0))
        at += rng.uniform(0.5, 1.6) / rate
    return S.svf(S.noise(n) * grains, S.sweep(hi, lo, n, 0.7), 1.2, "bp") * (1 - t / dur) ** 0.5


def _fang(strength=1.0):
    """Claquement de mâchoire."""
    x = ring(0.06, [(1900, 1, 0.006), (2900, 0.8, 0.005), (4300, 0.6, 0.004), (6100, 0.3, 0.003)])
    n = len(x)
    return (x + S._bp_noise(n, 1200, 6000) * env_ad(n, 0.0005, 0.004) * 1.5 + thud(0.06, 260, 140, 0.012)[:n] * 0.8) * strength


def sfx_bite():
    """Morsure : les crocs claquent, puis ça arrache."""
    x = buf(0.5)
    put(x, _fang(1.0), 0.0)
    put(x, _fang(0.7), 0.045)
    put(x, _rip(0.3, 500, 3200, 70), 0.06, 0.9)
    n = int(0.3 * SR)
    growl = _voice(0.3, S.sweep(170, 120, n), [(700, 4, 1.0), (1500, 5, 0.7), (2600, 5, 0.3)], 43, 0.4)
    put(x, np.tanh(growl / np.max(np.abs(growl)) * 3) * np.sin(np.pi * np.linspace(0, 1, n)), 0.05, 0.35)
    write_sfx("bite", room(np.tanh(x / np.max(np.abs(x)) * 2.5), 0.6, 0.08, 0.15), -3.0)


def sfx_tear():
    """Déchiquètement : coups de crocs répétés, lambeaux arrachés, chocs mous."""
    x = buf(0.95)
    for at, g in [(0.0, 1.0), (0.19, 0.8), (0.41, 0.9), (0.6, 0.7)]:
        put(x, _fang(g), at)
        put(x, _rip(0.22, 350, 2800, 85), at + 0.02, g)
        put(x, thud(0.12, 150, 70, 0.03), at + 0.03, 0.5 * g)
    n = int(0.85 * SR)
    f = 130 * (1 + 0.15 * np.sin(2 * np.pi * 5 * t_of(n)))
    growl = _voice(0.85, f, [(600, 4, 1.0), (1250, 5, 0.8), (2400, 5, 0.4)], 37, 0.5)
    put(x, np.tanh(growl / np.max(np.abs(growl)) * 3.5) * np.minimum(t_of(n) / 0.05, 1) * (1 - np.linspace(0, 1, n)) ** 0.4, 0.0, 0.4)
    write_sfx("tear", room(np.tanh(x / np.max(np.abs(x)) * 2.5), 0.8, 0.1, 0.25), -3.0)


def sfx_terror():
    """Le gros : aspiration rauque, puis un hurlement à deux gorges dissonantes sur un grondement d'outre-tombe."""
    dur = 2.7
    n = int(dur * SR)
    t = t_of(n)
    x = np.zeros(n)
    ni = int(0.4 * SR)                                                                    # il aspire
    x[:ni] += S.svf(S.noise(ni), S.sweep(500, 2600, ni), 2.5, "bp") * np.linspace(0, 1, ni) ** 2 * 0.5
    d = dur - 0.38
    m = int(d * SR)
    u = np.linspace(0, 1, m)
    tm = t_of(m)
    shape = 1 + 0.75 * np.sin(np.pi * np.minimum(u * 3.5, 1) * 0.5) - 0.55 * u ** 1.5
    wobble = 1 + 0.035 * np.sin(2 * np.pi * 7.5 * tm) * u
    high = _voice(d, 300 * shape * wobble, [(1100, 4, 1.0), (2100, 5, 0.9), (3300, 5, 0.6), (4600, 6, 0.25)], 53, 0.5)
    high2 = _voice(d, 300 * 1.414 * shape * wobble, [(1500, 4, 0.8), (2700, 5, 0.7), (3900, 6, 0.4)], 61, 0.4)
    low = _voice(d, 58 * (1 + 0.3 * (1 - u)), [(330, 3, 1.0), (680, 4, 0.8), (1300, 4, 0.4)], 27, 0.5)
    rasp = S._bp_noise(m, 1500, 5000) * (0.5 + 0.5 * np.sin(2 * np.pi * 44 * tm))
    e = np.minimum(tm / 0.05, 1) * (1 - u) ** 0.7

    def norm(v):
        return v / np.max(np.abs(v))

    scream = (norm(high) * 0.9 + norm(high2) * 0.55 + norm(low) * 1.0 + rasp * 0.25 * (1 - u)) * e
    scream = np.tanh(scream * 3.0)
    scream += (thud(d, 80, 30, 0.6, 0.1)[:m] * 0.8 + S._lp_noise(m, 140) * 0.5) * e
    put(x, scream, 0.38)
    write_sfx("terror", room(np.tanh(x), 3.0, 0.2, 1.2), -1.0)


def sfx_stomp():
    """Pas lourd : le sol tremble."""
    dur = 0.8
    n = int(dur * SR)
    t = t_of(n)
    x = thud(dur, 105, 36, 0.2, 0.05) * 1.5
    x += S._lp_noise(n, 380) * np.exp(-t / 0.09) * 1.0
    x += S._bp_noise(n, 300, 2400) * np.exp(-t / 0.025) * 0.5
    x += debris(dur, 9) * 0.12
    write_sfx("stomp", room(np.tanh(x * 1.8), 1.2, 0.12, 0.4), -2.0)


def sfx_quake():
    """Masse qui s'abat : choc sourd, grondement, pierres qui retombent."""
    dur = 1.9
    n = int(dur * SR)
    t = t_of(n)
    x = thud(dur, 90, 27, 0.5, 0.09) * 1.6
    put(x, thud(1.0, 70, 30, 0.3, 0.06), 0.11, 0.8)                                       # le rebond
    x += S._lp_noise(n, 190) * (0.6 + 0.4 * np.sin(2 * np.pi * 9 * t)) * np.exp(-t / 0.55) * 1.4
    x += S._bp_noise(n, 250, 2600) * np.exp(-t / 0.035) * 0.9
    x += S.svf(S.noise(n), S.sweep(1800, 150, n, 0.5), 0.7, "lp") * np.exp(-t / 0.25) * 0.4
    x += debris(dur, 26) * 0.16
    write_sfx("quake", room(np.tanh(x * 1.9), 1.8, 0.14, 0.7), -1.0)


def sfx_ray():
    dur = 0.55
    n = int(dur * SR)
    t = t_of(n)
    e = np.minimum(t / 0.03, 1) * np.exp(-t / 0.16)
    x = sum(a * np.sin(2 * np.pi * f * t * (1 + 0.004 * np.sin(2 * np.pi * 6 * t)))
            for f, a in [(1760, 1.0), (2640, 0.5), (3520, 0.35), (5280, 0.15), (1765, 0.6)]) * e
    x = x + S.svf(S.noise(n), S.sweep(2500, 9000, n), 1.5, "bp") * np.minimum(t / 0.05, 1) * np.exp(-t / 0.1) * 0.5
    write_sfx("ray", room(x, 1.2, 0.12, 0.3), -9.0)


def sfx_glass():
    dur = 1.1
    n = int(dur * SR)
    t = t_of(n)
    x = S.svf(S.noise(n), 3000, 0.7, "hp") * (np.exp(-t / 0.012) + 0.25 * np.exp(-t / 0.12))
    x += thud(dur, 300, 120, 0.03)[:n] * 0.5
    for _ in range(60):                                                                  # les éclats qui tintent
        at = rng.uniform(0, 0.6) ** 1.5 * 1.3
        if at > dur - 0.1:
            continue
        d = rng.uniform(0.04, 0.2)
        put(x, ring(d, [(rng.uniform(2200, 9500), 1, d / 4)]) * (1 - at / dur), at, rng.uniform(0.08, 0.3))
    write_sfx("glass", room(x, 1.0, 0.1, 0.3), -4.0)


def sfx_wing():
    """Grandes ailes de cuir : deux battements épais."""
    x = buf(0.5)
    for at, g, d in [(0.0, 1.0, 0.28), (0.16, 0.6, 0.28)]:
        n = int(d * SR)
        u = np.linspace(0, 1, n)
        flap = S.svf(S.noise(n), S.sweep(950, 110, n), 1.0, "lp") * np.sin(np.pi * u) ** 1.1 * np.exp(-u * 1.5)
        put(x, flap, at, g)
        put(x, thud(0.2, 85, 42, 0.06), at + 0.02, 0.7 * g)
    put(x, whoosh(0.4, 300, 1200, 250, 1.0, 0.25), 0.0, 0.25)
    write_sfx("wing", np.tanh(x / np.max(np.abs(x)) * 1.6), -4.0)


SFX = {f.__name__[4:]: f for f in [
    sfx_ui_open, sfx_ui_close, sfx_attack, sfx_dash, sfx_jump, sfx_land, sfx_hurt, sfx_sword_throw, sfx_grenade_throw,
    sfx_explosion, sfx_enemy_death, sfx_lightning, sfx_vitrail_reward, sfx_bell, sfx_chirp, sfx_portal, sfx_laugh,
    sfx_roar, sfx_growl, sfx_screech, sfx_snarl, sfx_bite, sfx_tear, sfx_terror, sfx_stomp, sfx_quake, sfx_ray, sfx_glass, sfx_wing]}


if __name__ == "__main__":
    wanted = sys.argv[1:]
    for name, fn in MUSIC.items():
        if not wanted or name in wanted or "music" in wanted:
            fn()
    for name, fn in SFX.items():
        if not wanted or name in wanted or "sfx" in wanted:
            fn()
