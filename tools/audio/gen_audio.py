#!/usr/bin/env python3
"""THUNDERDRIVE 500 - offline procedural audio generator.

Synthesizes ALL music, jingles, sound effects and announcer voice lines from
code (no samples) and writes OGG Vorbis files into assets/audio/.

Requirements: python3, numpy, scipy, ffmpeg (libvorbis), espeak-ng.
Usage:  python3 tools/audio/gen_audio.py [name_filter ...]
Deterministic: every generator uses fixed random seeds.

Loop files are rendered "circularly": events that ring past the loop end are
folded back onto the beginning and all linear filters / reverbs on loop
material are applied as circular (FFT) operations, so the end of the file
flows sample-continuously into the start (no fades, no clicks).
"""
import os
import re
import sys
import json
import shutil
import subprocess
from concurrent.futures import ProcessPoolExecutor

import numpy as np
from scipy import signal
from scipy.io import wavfile

SR = 44100
HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, '..', '..'))
OUT = os.path.join(ROOT, 'assets', 'audio')
TMP = os.path.join(HERE, '.build')

# ---------------------------------------------------------------------------
# DSP helpers
# ---------------------------------------------------------------------------

def db(x):
    return 10.0 ** (x / 20.0)


def butter(kind, fc, order=2):
    return signal.butter(order, fc, btype=kind, fs=SR, output='sos')


def peaking(fc, gain_db, q=1.0):
    A = 10 ** (gain_db / 40.0)
    w0 = 2 * np.pi * fc / SR
    al = np.sin(w0) / (2 * q)
    b = np.array([1 + al * A, -2 * np.cos(w0), 1 - al * A])
    a = np.array([1 + al / A, -2 * np.cos(w0), 1 - al / A])
    return signal.tf2sos(b / a[0], a / a[0])


def lfilt(x, *soss):
    for s in soss:
        x = signal.sosfilt(s, x, axis=-1)
    return x


def cfilt(x, *soss):
    """Exactly circular filtering (frequency-domain application of IIR response)."""
    n = x.shape[-1]
    X = np.fft.rfft(x, axis=-1)
    f = np.fft.rfftfreq(n, 1.0 / SR)
    for s in soss:
        _, h = signal.sosfreqz(s, worN=f, fs=SR)
        X = X * h
    return np.fft.irfft(X, n, axis=-1)


def fold(buf, n):
    out = buf[..., :n].copy()
    i = n
    L = buf.shape[-1]
    while i < L:
        k = min(n, L - i)
        out[..., :k] += buf[..., i:i + k]
        i += k
    return out


def place(buf, sig, start):
    L = buf.shape[-1]
    if start >= L:
        return
    if start < 0:
        sig = sig[..., -start:]
        start = 0
    n = min(sig.shape[-1], L - start)
    if n > 0:
        buf[..., start:start + n] += sig[..., :n]


def circ_add(buf, sig, start):
    idx = (start + np.arange(len(sig))) % len(buf)
    np.add.at(buf, idx, sig)


def circ_conv(x, ir):
    n = x.shape[-1]
    if ir.shape[-1] > n:
        ir = fold(ir, n)
    return np.fft.irfft(np.fft.rfft(x, axis=-1) * np.fft.rfft(ir, n, axis=-1), n, axis=-1)


def tvec(n):
    return np.arange(n) / SR


def midi_hz(m):
    return 440.0 * 2.0 ** ((np.asarray(m, float) - 69.0) / 12.0)


def blep_saw(ph, dt):
    p = ph - np.floor(ph)
    y = 2.0 * p - 1.0
    dt = np.broadcast_to(np.asarray(dt, float), p.shape)
    m = p < dt
    t = p[m] / dt[m]
    y[m] -= t + t - t * t - 1.0
    m = p > 1.0 - dt
    t = (p[m] - 1.0) / dt[m]
    y[m] -= t * t + t + t + 1.0
    return y


def phase_of(freq, n, ph0=0.0):
    freq = np.broadcast_to(np.asarray(freq, float), (n,))
    dt = freq / SR
    ph = ph0 + np.concatenate([[0.0], np.cumsum(dt[:-1])])
    return ph, dt


def osc_saw(freq, n, ph0=0.0):
    ph, dt = phase_of(freq, n, ph0)
    return blep_saw(ph, dt)


def osc_square(freq, n, ph0=0.0, duty=0.5):
    ph, dt = phase_of(freq, n, ph0)
    return blep_saw(ph, dt) - blep_saw(ph + duty, dt) + (2 * duty - 1)


def pan(x, p):
    th = (p + 1) * np.pi / 4
    return np.stack([x * np.cos(th), x * np.sin(th)])


def active_rms(x):
    e = x ** 2 if x.ndim == 1 else np.mean(x ** 2, axis=0)
    w = int(0.05 * SR)
    k = len(e) // w
    if k == 0:
        return np.sqrt(np.mean(e)) + 1e-12
    we = e[:k * w].reshape(k, w).mean(1)
    sel = we[we > we.max() * 0.01]
    return np.sqrt(sel.mean()) + 1e-12 if len(sel) else 1e-12


def set_rms(x, dbfs):
    if np.max(np.abs(x)) < 1e-9:
        return x
    return x * db(dbfs) / active_rms(x)


def os2(fn, x, loop):
    """Apply a memoryless nonlinearity at 2x oversampling."""
    n = x.shape[-1]
    pad = 512
    if loop:
        xx = np.concatenate([x[-pad:], x, x[:pad]])
    else:
        xx = np.concatenate([np.zeros(pad), x, np.zeros(pad)])
    u = signal.resample_poly(xx, 2, 1)
    d = signal.resample_poly(fn(u), 1, 2)
    return d[pad:pad + n]


def fft_noise(n, lo, hi, rng, tilt=0.0):
    """Periodic (perfectly loopable) band-limited noise, unit std."""
    X = np.fft.rfft(rng.standard_normal(n))
    f = np.fft.rfftfreq(n, 1.0 / SR)
    f[0] = 1e-3
    H = 1.0 / (1.0 + (f / hi) ** 4)
    if lo > 0:
        H *= 1.0 / (1.0 + (lo / f) ** 4)
    if tilt:
        H *= (f / 1000.0) ** (-tilt / 2.0)
    H[0] = 0
    y = np.fft.irfft(X * H, n)
    return y / (np.std(y) + 1e-12)


def smooth_noise(n, fc, rng):
    return fft_noise(n, 0, fc, rng)


def make_ir(seconds, rt60, rng, lp=7000, predelay=0.015, stereo=True):
    n = int(seconds * SR)
    t = tvec(n)
    ch = 2 if stereo else 1
    ir = rng.standard_normal((ch, n)) * (10 ** (-3 * t / rt60))
    ir = lfilt(ir, butter('lowpass', lp), butter('highpass', 200))
    pd = int(predelay * SR)
    ir = np.concatenate([np.zeros((ch, pd)), ir], axis=1)
    # a few early reflections
    for k, (d, g) in enumerate([(0.011, .5), (0.019, .4), (0.027, .35), (0.041, .3)]):
        ir[k % ch, int(d * SR)] += g * 3
    ir /= np.sqrt(np.sum(ir ** 2, axis=1, keepdims=True))
    return ir if stereo else ir[0]


def modes(n, freqs, taus, amps, rng):
    t = tvec(n)
    y = np.zeros(n)
    for f, ta, a in zip(freqs, taus, amps):
        y += a * np.exp(-t / ta) * np.sin(2 * np.pi * f * t + rng.random() * 6.283)
    return y


# ---------------------------------------------------------------------------
# Music engine
# ---------------------------------------------------------------------------
PC = {'C': 0, 'C#': 1, 'Db': 1, 'D': 2, 'D#': 3, 'Eb': 3, 'E': 4, 'F': 5, 'F#': 6, 'Gb': 6,
      'G': 7, 'G#': 8, 'Ab': 8, 'A': 9, 'A#': 10, 'Bb': 10, 'B': 11}


def note(s):
    m = re.match(r'^([A-G][#b]?)(-?\d)$', s)
    return 12 * (int(m.group(2)) + 1) + PC[m.group(1)]


def mel(s):
    out = []
    for tok in s.replace('|', ' ').split():
        bend = tok.startswith('^')
        tok = tok.lstrip('^')
        name, steps = tok.split(':')
        out.append((None if name == 'r' else note(name), int(steps), bend))
    return out


def tr(m, k):
    return [(None if n is None else n + k, s, b) for n, s, b in m]


def chord_parse(s):
    m = re.match(r'^([A-G][#b]?)(.*)$', s)
    return PC[m.group(1)], m.group(2)


DRUMS = {
    'rock':   dict(k="X.......X.X.....", s="....X.......X...", h="X.x.X.x.X.x.X.x."),
    'rock2':  dict(k="X.....X.X.X.....", s="....X.......X..x", h="X.x.X.x.X.x.X.x."),
    'double': dict(k="X.X.X.X.X.X.X.X.", s="....X.......X...", h="X.x.X.x.X.x.X.x."),
    'punk':   dict(k="X...X...X...X...", s="..X...X...X...X.", h="X.X.X.X.X.X.X.X."),
    'chorus': dict(k="X.X...X.X.X...X.", s="....X.......X...", h="o.x.o.x.o.x.o.x."),
    'gallop': dict(k="X.XXX.X.X.XXX.X.", s="....X.......X...", h="X...X...X...X..."),
    'half':   dict(k="X.........X.....", s="........X.......", h="X.x.X.x.X.x.X.x."),
    'hits':   dict(k="X.......X...X...", c="X..............."),
    'build':  dict(k="X...X...X...X...", s="....X.......X...", h="X.X.X.X.X.X.X.X."),
    'four':   dict(k="X...X...X...X...", s="....X.......X...", h="xxoxxxoxxxoxxxox"),
    'kick4':  dict(k="X...X...X...X...", h="..x...x...x...x."),
    'quarters': dict(k="X...X...X...X...", s="X...X...X...X..."),
    'rec':    dict(k="X...X...X.......", c="X...X...X......."),
    'none':   dict(),
    # 12-step (shuffle / triplet grid)
    'shuffle':  dict(k="X.....X.X...", s="...X.....X..", h="X.xX.xX.xX.x"),
    'shuffle2': dict(k="X..X..X.XX..", s="...X.....X..", h="o.xo.xo.xo.x"),
    'hits12':   dict(k="X.....X..X..", c="X..........."),
}

GTR_NOTES = {'O': (0, 7, 12), 'P': (0, 7, 12, 19), 'M': (0, 7), 'm': (0,), 'S': (0, 9), 'T': (0, 10)}
BASS_OFF = {'O': 0, 'P': 0, 'M': 0, 'm': 0, 'S': 9, 'T': 10}

SCALES = {'major': [0, 2, 4, 5, 7, 9, 11], 'mixo': [0, 2, 4, 5, 7, 9, 10],
          'minor': [0, 2, 3, 5, 7, 8, 10], 'hminor': [0, 2, 3, 5, 7, 8, 11],
          'blues': [0, 2, 3, 4, 7, 9, 10]}


class Ctx:
    def __init__(self, N, loop, tail_s=4.0):
        self.N = N
        self.loop = loop
        self.L = N + int(tail_s * SR) if loop else N

    def done(self, buf):
        return fold(buf, self.N) if self.loop else buf[..., :self.N]

    def filt(self, x, *soss):
        return cfilt(x, *soss) if self.loop else lfilt(x, *soss)

    def conv(self, x, ir):
        if self.loop:
            return circ_conv(x, ir)
        return signal.fftconvolve(x, ir, axes=-1)[..., :x.shape[-1]]

    def shift(self, x, d):
        if self.loop:
            return np.roll(x, d, axis=-1)
        y = np.zeros_like(x)
        if d < x.shape[-1]:
            y[..., d:] = x[..., :x.shape[-1] - d]
        return y

    def pingpong(self, x, d, fb, taps=5, lp=3500):
        out = np.zeros((2, x.shape[-1]))
        src = self.filt(x, butter('lowpass', lp))
        for k in range(1, taps + 1):
            out[k % 2] += self.shift(src, k * d) * fb ** (k - 1)
        return out


def chord_tones(ch, scale_pcs):
    pc, q = ch
    if q.startswith('m'):
        third = 3
    else:
        third = 4 if (pc + 4) % 12 in scale_pcs else 3
    return {pc % 12, (pc + third) % 12, (pc + 7) % 12}


def make_solo(chord_at, step0, nsteps, spb, scale_pcs, rng, lo=64, hi=88):
    spbar = 4 * spb
    pool = [m for m in range(lo, hi + 1) if m % 12 in scale_pcs]
    cur = int(rng.integers(len(pool) // 3, 2 * len(pool) // 3))
    rh = ([[1, 1, 1, 1], [2, 2], [1, 1, 2], [2, 1, 1], [4], [3, 1], [2, 2], [1, 1, 1, 1]]
          if spb == 4 else [[1, 1, 1], [2, 1], [3], [1, 2], [2, 1], [1, 1, 1]])
    phrase = 2 * spbar
    out = []
    i = 0

    def snap(cur, i):
        tones = chord_tones(chord_at[step0 + i], scale_pcs)
        cands = [j for j, m in enumerate(pool) if m % 12 in tones]
        return min(cands, key=lambda j: abs(j - cur))

    while i < nsteps:
        pos = i % phrase
        if pos >= phrase - 2 * spb:
            L = min(phrase - pos, nsteps - i)
            cur = snap(cur, i)
            out.append((pool[cur], L, True))
            i += L
            continue
        if pos == 0 and rng.random() < 0.4:
            out.append((None, spb, False))
            i += spb
            continue
        for d in rh[int(rng.integers(len(rh)))]:
            if i >= nsteps:
                break
            d = min(d, nsteps - i)
            cur = int(np.clip(cur + rng.choice([-2, -1, -1, 1, 1, 2, 3, -3]), 0, len(pool) - 1))
            if i % spb == 0:
                cur = snap(cur, i)
            out.append((pool[cur], d, d >= 3 and rng.random() < 0.6))
            i += d
    return out


def mk_kick(f_end=48, punch=1.0):
    n = int(0.45 * SR)
    t = tvec(n)
    rng = np.random.default_rng(11)
    f = f_end + 130 * punch * np.exp(-t / 0.035)
    body = np.sin(2 * np.pi * np.cumsum(f) / SR) * np.exp(-t / 0.28)
    click = lfilt(rng.standard_normal(n), butter('highpass', 1500)) * np.exp(-t / 0.003) * 0.5
    click += np.sin(2 * np.pi * 3000 * t) * np.exp(-t / 0.004) * 0.3
    x = np.tanh(1.8 * (body + click))
    return x / np.max(np.abs(x))


def mk_snare(tune=185):
    n = int(0.4 * SR)
    t = tvec(n)
    rng = np.random.default_rng(12)
    tone = 0.6 * np.sin(2 * np.pi * np.cumsum(tune * (1 + 0.3 * np.exp(-t / 0.01))) / SR) * np.exp(-t / 0.06)
    tone += 0.35 * np.sin(2 * np.pi * tune * 1.78 * t) * np.exp(-t / 0.04)
    nz = lfilt(rng.standard_normal(n), butter('bandpass', [1500, 9000])) * np.exp(-t / 0.16)
    nz += lfilt(rng.standard_normal(n), butter('highpass', 5000)) * np.exp(-t / 0.05) * 0.5
    x = np.tanh(1.5 * (tone + 0.9 * nz))
    return x / np.max(np.abs(x))


def metal_noise(n, rng, base=1.6):
    t = tvec(n)
    fr = np.array([205.3, 304.4, 369.6, 522.7, 540.0, 800.0]) * base
    return sum(np.sign(np.sin(2 * np.pi * f * t + rng.random() * 6.283)) for f in fr) / 6


def mk_hat(decay, seed=13):
    n = int(max(0.12, decay * 6) * SR)
    t = tvec(n)
    rng = np.random.default_rng(seed)
    x = 0.6 * metal_noise(n, rng) + 0.6 * rng.standard_normal(n)
    x = lfilt(x, butter('highpass', 7000, 4)) * np.exp(-t / decay) * (1 - np.exp(-t / 0.0005))
    return x / np.max(np.abs(x))


def mk_crash(seed=14):
    n = int(2.5 * SR)
    t = tvec(n)
    rng = np.random.default_rng(seed)
    chs = []
    for c in range(2):
        x = 0.7 * rng.standard_normal(n) + 0.5 * metal_noise(n, rng, 2.3 + 0.1 * c)
        x = lfilt(x, butter('highpass', 3500), butter('lowpass', 14000))
        x *= (0.7 * np.exp(-t / 0.9) + 0.3 * np.exp(-t / 0.08)) * (1 - np.exp(-t / 0.001))
        chs.append(x)
    x = np.stack(chs)
    return x / np.max(np.abs(x))


def mk_tom(f0):
    n = int(0.5 * SR)
    t = tvec(n)
    rng = np.random.default_rng(int(f0))
    f = f0 * (1 + 0.5 * np.exp(-t / 0.02)) * (1 - 0.15 * t)
    body = np.sin(2 * np.pi * np.cumsum(f) / SR) * np.exp(-t / 0.22)
    body += 0.2 * lfilt(rng.standard_normal(n), butter('lowpass', 3000)) * np.exp(-t / 0.02)
    x = np.tanh(1.5 * body)
    return x / np.max(np.abs(x))


def patt_events(pat, step0, nsteps, chord_at, out):
    """Convert a per-step pattern string into (global_step, char) events."""
    if not pat:
        out.append((step0, '_'))
        return
    pat = pat.replace(' ', '')
    last = None
    for i in range(nsteps):
        gi = step0 + i
        c = pat[i % len(pat)]
        if c in GTR_NOTES or c == '_':
            out.append((gi, c))
            last = c
        elif c == '.' and last in ('O', 'P') and i > 0 and chord_at[gi] != chord_at[gi - 1]:
            out.append((gi, last))  # retrigger ringing chord on chord change


def render_song(T):
    loop = T.get('loop', True)
    bpm, spb = T['bpm'], T.get('spb', 4)
    spbar = 4 * spb
    sd = 60.0 / bpm / spb
    secs = T['sections']
    total = sum(s['bars'] for s in secs) * spbar
    tail = T.get('tail', 0.0)
    N = int(round(total * sd * SR)) if loop else int(round((total * sd + tail) * SR))
    ext = 0 if loop else int(tail / sd)  # steps the last notes may ring into the tail
    ctx = Ctx(N, loop)
    rng = np.random.default_rng(T['seed'])
    scale = [(PC[T['key']] + i) % 12 for i in SCALES[T['scale']]]

    chord_at = [None] * total
    gev, bev, drums, lead = [], [], [], []
    pad_on = np.zeros(total, bool)
    arp_on = np.zeros(total, bool)
    step0 = 0
    for sec in secs:
        nb = sec['bars']
        ns = nb * spbar
        for b in range(nb):
            toks = sec['chords'][b % len(sec['chords'])].split()
            per = spbar // len(toks)
            prev = None
            for j, tk in enumerate(toks):
                if tk == '.':
                    tk = prev
                prev = tk
                for s in range(per):
                    chord_at[step0 + b * spbar + j * per + s] = chord_parse(tk)
        patt_events(sec.get('gtr'), step0, ns, chord_at, gev)
        if sec.get('bass', True):
            patt_events(sec.get('bpat', sec.get('gtr')), step0, ns, chord_at, bev)
        else:
            bev.append((step0, '_'))
        pad_on[step0:step0 + ns] = sec.get('pad', False)
        arp_on[step0:step0 + ns] = sec.get('arp', False)
        # drums
        feel = DRUMS[sec.get('drums', 'rock')]
        fill = sec.get('fill', True) and feel
        flen = 2 * spb if sec.get('bigfill') else spb
        for i in range(ns):
            gi = step0 + i
            inbar = i % spbar
            in_fill = fill and i >= ns - flen
            if in_fill:
                j = i - (ns - flen)
                if flen == 2 * spb:
                    kinds = (['s'] * spb + ['t1'] * (spb // 2) + ['t2'] * (spb - spb // 2))
                else:
                    kinds = (['s', 's', 't1', 't2'] if spb == 4 else ['s', 't1', 't2'])
                drums.append((gi, kinds[j], 0.6 + 0.4 * j / flen))
                if j == 0:
                    drums.append((gi, 'k', 0.9))
                continue
            for kind, p in feel.items():
                c = p[inbar % len(p)]
                if c == '.':
                    continue
                if kind == 'c' and i == 0:
                    continue
                if kind == 'h' and c == 'o':
                    drums.append((gi, 'o', 0.8))
                else:
                    drums.append((gi, kind, 1.0 if c in 'XO' else 0.6))
        if sec.get('crash', True) and feel:
            drums.append((step0, 'c', 1.0))
            drums.append((step0, 'k', 1.0))
        # lead
        Ld = sec.get('lead')
        if isinstance(Ld, str) and Ld == 'solo':
            lo, hi = T.get('solo_range', (64, 88))
            Ld = make_solo(chord_at, step0, ns, spb, scale, rng, lo, hi)
        elif Ld:
            tot = sum(x[1] for x in Ld)
            if ns % tot != 0:
                print(f"  [warn] {T['name']}/{sec.get('name')}: melody {tot} steps vs section {ns}")
        if Ld:
            i = 0
            k = 0
            while i < ns:
                n_, s_, b_ = Ld[k % len(Ld)]
                k += 1
                s_ = min(s_, ns - i)
                if n_ is not None:
                    lead.append([step0 + i, s_, n_ + sec.get('lead_tr', 0), b_])
                i += s_
        step0 += ns

    # ---------------- rhythm guitars ----------------
    def gtr_events(evs, bass=False):
        out = []
        for idx, (gi, c) in enumerate(evs):
            if c == '_':
                continue
            nxt = evs[idx + 1][0] if idx + 1 < len(evs) else total + ext
            pc, q = chord_at[gi]
            r = 40 + ((pc - 4) % 12)
            vel = (1.0 if gi % spb == 0 else 0.88) * (1 + rng.normal(0, 0.03))
            if bass:
                notes = [r - 12 + BASS_OFF[c]]
            else:
                notes = [r + o for o in GTR_NOTES[c]]
            out.append((gi * sd, (nxt - gi) * sd, notes, c in 'MmST', vel))
        return out

    lp_mute = butter('lowpass', 650)

    def render_take(evs, detune, delay, seed):
        r2 = np.random.default_rng(seed)
        di = np.zeros(ctx.L)
        for (t0, dur, notes, muted, vel) in evs:
            st = int((t0 + delay + r2.uniform(0, 0.003)) * SR)
            n = int((dur + 0.03) * SR)
            if muted:
                n = min(n, int(0.5 * SR))
            t = tvec(n)
            sig = np.zeros(n)
            for m in notes:
                for d in (-1, 1):
                    f = midi_hz(m) * 2 ** ((d * detune + r2.normal(0, 2)) / 1200)
                    sig += osc_saw(f, n, r2.random())
            if muted:
                sig = signal.sosfilt(lp_mute, sig)
                env = (1 - np.exp(-t / 0.002)) * np.exp(-t / 0.10) * 0.9
            else:
                env = (1 - np.exp(-t / 0.003)) * (0.6 + 0.4 * np.exp(-t / 0.3))
            rel = np.clip((dur - t) / 0.015 + 1, 0, 1)
            place(di, sig * env * rel * vel / len(notes) ** 0.5, st)
        di = ctx.done(di)
        di /= np.percentile(np.abs(di), 99.9) + 1e-9
        return amp(ctx, di, T.get('gtr_gain', 9.0))

    gE = gtr_events(gev)
    gL = render_take(gE, 7, 0.0, T['seed'] + 1)
    gR = render_take(gE, 9, 0.011, T['seed'] + 2)

    # ---------------- bass ----------------
    bass = np.zeros(ctx.L)
    lpb = butter('lowpass', 800)
    for (t0, dur, notes, muted, vel) in gtr_events(bev, bass=True):
        st = int(t0 * SR)
        n = int((dur + 0.02) * SR)
        t = tvec(n)
        f = midi_hz(notes[0])
        s = 0.6 * osc_saw(f, n, rng.random()) + 0.6 * np.sin(2 * np.pi * f * t)
        s = signal.sosfilt(lpb, s)
        env = (1 - np.exp(-t / 0.003)) * (0.55 + 0.45 * np.exp(-t / 0.25))
        env *= np.clip((dur - t) / 0.015 + 1, 0, 1)
        place(bass, s * env * vel, st)
    bass = ctx.done(bass)
    bass = np.tanh(2.0 * bass / (np.max(np.abs(bass)) + 1e-9))
    bass = ctx.filt(bass, butter('lowpass', 3000), butter('highpass', 35))

    # ---------------- drums ----------------
    kit = dict(k=mk_kick(T.get('kick_f', 48)), s=mk_snare(T.get('snare_f', 185)),
               h=mk_hat(0.035), o=mk_hat(0.3, 15), c=mk_crash(), t1=mk_tom(150), t2=mk_tom(105))
    kgain = dict(k=1.0, s=0.85, h=0.22, o=0.2, c=0.4, t1=0.7, t2=0.75)
    kpan = dict(k=0, s=0.05, h=0.35, o=0.35, t1=-0.3, t2=0.35)
    dbus = np.zeros((2, ctx.L))
    sbus = np.zeros(ctx.L)
    for gi, kind, vel in drums:
        st = int((gi * sd + rng.uniform(0, 0.002)) * SR)
        g = kgain[kind] * vel * (1 + rng.normal(0, 0.05))
        smp = kit[kind]
        if kind == 'c':
            place(dbus, smp * g, st)
        else:
            place(dbus, pan(smp * g, kpan[kind]), st)
        if kind in ('s', 't1', 't2'):
            place(sbus, smp * g, st)
    dbus = ctx.done(dbus)
    sbus = ctx.done(sbus)
    dbus = np.tanh(1.2 * dbus / (np.max(np.abs(dbus)) + 1e-9))
    dscale = db(-14.5) / active_rms(dbus)
    dbus *= dscale
    sbus *= dscale

    # ---------------- lead ----------------
    if not loop and lead:
        last = lead[-1]
        if last[0] + last[1] >= total:
            last[1] += int(ext * 0.8)
    leadsig = render_lead(ctx, lead, sd, T.get('lead_gain', 14.0))

    # ---------------- pads / arp ----------------
    padsig = None
    arpsig = None
    if pad_on.any():
        padsig = render_pad(ctx, chord_at, pad_on, sd, rng)
    if arp_on.any():
        arpsig = render_arp(ctx, chord_at, arp_on, sd, spb, rng)

    # ---------------- mix ----------------
    mix = pan(set_rms(gL, -18.5), -0.85) + pan(set_rms(gR, -18.5), 0.85)
    mix += pan(set_rms(bass, -17.5), 0.0)
    mix += dbus
    rev_in = pan(sbus * 0.5, 0)
    if np.max(np.abs(leadsig)) > 0:
        ls = set_rms(leadsig, -16.5)
        mix += pan(ls, 0.05)
        mix += ctx.pingpong(ls, int(3 * sd * SR), 0.35) * 0.22
        rev_in += pan(ls * 0.45, 0)
    if padsig is not None:
        ps = set_rms(padsig, -24)
        mix += ps
        rev_in += ps * 0.3
    if arpsig is not None:
        a_ = set_rms(arpsig, -26)
        mix += pan(a_, 0)
        mix += ctx.pingpong(a_, int(3 * sd * SR), 0.45, 6) * 0.4
    rev_in += mix[:, :] * 0.06
    ir = make_ir(2.0, T.get('rt60', 1.5), np.random.default_rng(T['seed'] + 9))
    mix += ctx.conv(rev_in, ir) * 0.35
    # master
    mix = ctx.filt(mix, butter('highpass', 30))
    mix = mix / (np.percentile(np.abs(mix), 99.9) + 1e-9) * 0.9
    mix = np.tanh(mix)
    if not loop:
        fl = int(0.4 * SR)
        mix[:, -fl:] *= np.linspace(1, 0, fl) ** 2
    mix *= db(-1.0) / np.max(np.abs(mix))
    return mix


def amp(ctx, di, gain):
    x = ctx.filt(di, butter('highpass', 140), peaking(800, 4, 0.8))
    x = os2(lambda v: np.tanh(gain * v + 0.15) - np.tanh(0.15), x, ctx.loop)
    x = os2(lambda v: np.tanh(1.5 * v), x, ctx.loop)
    x = ctx.filt(x, butter('highpass', 80), peaking(420, -4, 1.0), peaking(2200, 3, 1.2),
                 butter('lowpass', 4700, 4))
    return x


def render_lead(ctx, notes, sd, gain):
    L = ctx.L
    if not notes:
        return np.zeros(ctx.N)
    pc = np.full(L, float(notes[0][2]))
    gate = np.zeros(L)
    bend = np.zeros(L)
    vib = np.zeros(L)
    starts = [int(round(n[0] * sd * SR)) for n in notes]
    for k, (st, ns, m, b) in enumerate(notes):
        s = starts[k]
        nxt = starts[k + 1] if k + 1 < len(notes) else L
        pc[s:nxt] = m
        e = min(s + int(round(ns * sd * SR)), L)
        gate[s:e] = 1.0
        if e >= nxt and e - s > 400:
            gate[e - int(0.006 * SR):e] = 0.3  # re-articulation dip
        if b:
            nb = min(int(0.12 * SR), e - s)
            bend[s:s + nb] = -2.0 * (1 - np.linspace(0, 1, nb)) ** 2
        if e - s > int(0.25 * SR):
            tt = tvec(e - s)
            depth = 0.35 * np.clip((tt - 0.18) / 0.3, 0, 1)
            vib[s:e] = depth * np.sin(2 * np.pi * 5.6 * tt)
    a = 1 - np.exp(-1 / (0.012 * SR))
    pcs = signal.lfilter([a], [1, -(1 - a)], pc, zi=[pc[0] * (1 - a)])[0]
    a2 = 1 - np.exp(-1 / (0.008 * SR))
    gs = signal.lfilter([a2], [1, -(1 - a2)], gate)
    f = midi_hz(pcs + bend + vib)
    dt = f / SR
    ph = np.cumsum(dt)
    osc = 0.55 * blep_saw(ph, dt) + 0.4 * blep_saw(np.cumsum(dt * 1.0035), dt * 1.0035)
    osc += 0.25 * (blep_saw(ph, dt) - blep_saw(ph + 0.5, dt))
    x = ctx.done(osc * gs)
    x = ctx.filt(x, butter('highpass', 250), peaking(1000, 4, 0.8))
    x = os2(lambda v: np.tanh(gain * v + 0.1) - np.tanh(0.1), x, ctx.loop)
    x = ctx.filt(x, butter('lowpass', 5500, 4), peaking(2500, 3, 1.0), butter('highpass', 150))
    return x


def triad(ch, base=48):
    pc, q = ch
    r = base + (pc - base) % 12
    third = 3 if q.startswith('m') else 4
    return [r, r + third, r + 7, r + 12]


def render_pad(ctx, chord_at, on, sd, rng):
    out = np.zeros((2, ctx.L))
    lp = butter('lowpass', 2200)
    i = 0
    total = len(on)
    while i < total:
        if not on[i]:
            i += 1
            continue
        j = i
        while j < total and on[j] and chord_at[j] == chord_at[i]:
            j += 1
        dur = (j - i) * sd
        n = int((dur + 0.5) * SR)
        t = tvec(n)
        env = (1 - np.exp(-t / 0.12)) * np.clip((dur + 0.05 - t) / 0.35 + 1, 0, 1)
        for c in range(2):
            s = np.zeros(n)
            for m in triad(chord_at[i]):
                for d in (-11, 0, 13):
                    s += osc_saw(midi_hz(m) * 2 ** ((d + (c * 4 - 2)) / 1200), n, rng.random())
            place(out[c], signal.sosfilt(lp, s) * env, int(i * sd * SR))
        i = j
    out = ctx.done(out)
    return ctx.filt(out, butter('highpass', 150))


def render_arp(ctx, chord_at, on, sd, spb, rng):
    out = np.zeros(ctx.L)
    order = [0, 1, 2, 3, 4, 3, 2, 1]
    n = int(0.25 * SR)
    t = tvec(n)
    env = (1 - np.exp(-t / 0.002)) * np.exp(-t / 0.09)
    for gi in np.nonzero(on)[0]:
        tri = triad(chord_at[gi], 57)
        notes = tri + [tri[1] + 12, tri[2] + 12]
        m = notes[order[gi % 8]]
        s = osc_square(midi_hz(m), n, 0, 0.3) * env * (1.0 if gi % spb == 0 else 0.8)
        place(out, s, int(gi * sd * SR))
    out = ctx.done(out)
    return ctx.filt(out, butter('lowpass', 4000), butter('highpass', 200))


# ---------------------------------------------------------------------------
# Song & jingle definitions (10 tracks, stereo 44.1 kHz, -1 dBFS)
# ---------------------------------------------------------------------------

SONGS = [
    # 1. Title screen - anthemic heroic arcade rock (E major, 152 BPM, 44 bars ~69.5s)
    dict(
        name='music_title', bpm=152, spb=4, key='E', scale='major', seed=101, loop=True,
        gtr_gain=9.5, lead_gain=15.0, rt60=1.6, solo_range=(68, 88),
        desc='Anthemic heroic arcade rock title theme (E major, 152 BPM)',
        sections=[
            dict(name='intro', bars=4, chords=['E', 'B', 'C#m', 'A B'],
                 gtr='O.......O...O...', drums='hits', pad=True,
                 lead=mel('E5:4 G#5:4 B5:8 | ^F#5:4 B5:4 D#6:8 | E6:6 D#6:2 C#6:4 B5:4 | A5:4 G#5:4 F#5:8')),
            dict(name='verse', bars=8, chords=['E', 'E', 'A', 'B', 'C#m', 'A', 'F#m', 'B'],
                 gtr='M.m.M.m.M.m.M.O.', drums='rock',
                 lead=mel('B5:4 G#5:2 E5:2 G#5:4 B5:4 | E6:6 D#6:2 B5:8 | C#6:4 A5:2 E5:2 A5:4 C#6:4 | B5:8 r:8 '
                          '| G#5:4 B5:4 C#6:4 E6:4 | ^C#6:6 A5:2 E5:8 | F#5:4 A5:4 C#6:4 B5:4 | B5:12 r:4')),
            dict(name='pre', bars=4, chords=['C#m', 'A', 'F#m', 'B'],
                 gtr='M.M.M.M.M.M.O...', drums='build', pad=True,
                 lead=mel('G#5:4 B5:4 C#6:8 | A5:4 C#6:4 E6:8 | F#6:6 E6:2 D#6:4 C#6:4 | ^B5:12 r:4')),
            dict(name='chorus1', bars=8, chords=['E', 'B', 'C#m', 'A', 'E', 'B', 'A', 'B'],
                 gtr='P...P.P.P...P.P.', drums='chorus', pad=True,
                 lead=mel('^E6:6 B5:2 G#5:4 B5:4 | F#6:6 D#6:2 B5:8 | E6:4 D#6:4 C#6:4 B5:4 | ^C#6:8 A5:8 '
                          '| E6:6 B5:2 G#5:4 E6:4 | F#6:6 D#6:2 B5:8 | A6:4 G#6:4 F#6:4 E6:4 | ^F#6:12 r:4')),
            dict(name='solo', bars=8, chords=['C#m', 'A', 'E', 'B', 'C#m', 'A', 'F#m', 'B'],
                 gtr='M.m.M.m.O.m.M.m.', drums='double', lead='solo'),
            dict(name='chorus2', bars=8, chords=['E', 'B', 'C#m', 'A', 'E', 'B', 'A', 'B'],
                 gtr='P...P.P.P...P.P.', drums='chorus', pad=True, bigfill=True,
                 lead=mel('^E6:6 B5:2 G#5:4 B5:4 | F#6:6 D#6:2 B5:8 | E6:4 D#6:4 C#6:4 B5:4 | ^C#6:8 A5:8 '
                          '| G#6:6 F#6:2 E6:4 B5:4 | F#6:6 D#6:2 B5:8 | A6:4 G#6:4 F#6:4 E6:4 | ^B6:12 r:4')),
            dict(name='tag', bars=4, chords=['A', 'B', 'E', 'B'],
                 gtr='O...O...O.O.O...', drums='rock2',
                 lead=mel('A5:4 C#6:4 E6:8 | B5:4 D#6:4 F#6:8 | ^E6:8 B5:4 G#5:4 | F#5:4 G#5:4 B5:8')),
        ],
    ),

    # 2. Car/Course Select - very urgent fast (A mixolydian, 176 BPM, 24 bars ~32.7s)
    dict(
        name='music_select', bpm=176, spb=4, key='A', scale='mixo', seed=102, loop=True,
        gtr_gain=10.5, lead_gain=15.0, rt60=1.1, solo_range=(69, 88),
        desc='Urgent high-speed car/course select rock (A mixolydian, 176 BPM)',
        sections=[
            dict(name='hook', bars=4, chords=['A', 'G', 'D', 'E'],
                 gtr='O.M.O.M.O.M.O.M.', drums='punk', arp=True,
                 lead=mel('A5:2 A5:2 C#6:4 E6:4 A5:4 | G5:2 G5:2 B5:4 D6:8 | F#5:4 A5:4 D6:4 A5:4 | ^E6:8 B5:8')),
            dict(name='partA', bars=8, chords=['A', 'A', 'G', 'D', 'A', 'G', 'D', 'E'],
                 gtr='M.m.M.m.O.m.M.m.', drums='punk', arp=True,
                 lead=mel('A5:2 C#6:2 E6:2 A6:2 G6:4 E6:4 | C#6:4 A5:4 G5:4 E5:4 | G5:4 B5:4 D6:4 B5:4 | F#5:4 A5:4 D6:8 '
                          '| A5:2 C#6:2 E6:2 A6:2 G6:4 E6:4 | G6:4 D6:4 B5:4 G5:4 | A5:4 D6:4 F#6:4 D6:4 | ^E6:12 r:4')),
            dict(name='partB', bars=4, chords=['F', 'G', 'A', 'E'],
                 gtr='O...O...O.O.O.O.', drums='double', pad=True,
                 lead=mel('F5:4 A5:4 C6:8 | G5:4 B5:4 D6:8 | A5:4 C#6:4 E6:8 | ^G#6:8 E6:8')),
            dict(name='solo', bars=8, chords=['A', 'G', 'D', 'E', 'A', 'G', 'D', 'E'],
                 gtr='O.M.O.M.O.M.O.M.', drums='chorus', arp=True, bigfill=True, lead='solo'),
        ],
    ),

    # 3. Race 1 - Sunny Speedway Anthem (D mixolydian, 158 BPM, 52 bars ~79.0s)
    dict(
        name='music_race1', bpm=158, spb=4, key='D', scale='mixo', seed=103, loop=True,
        gtr_gain=9.5, lead_gain=15.0, rt60=1.5, solo_range=(66, 88),
        desc='Sunny speedway anthem, upbeat major/mixolydian rock (D mixolydian, 158 BPM)',
        sections=[
            dict(name='intro', bars=4, chords=['D', 'C', 'G', 'A'],
                 gtr='O...O.O.O...O.O.', drums='rock', pad=True,
                 lead=mel('D6:4 A5:4 F#5:4 A5:4 | C6:4 G5:4 E5:4 G5:4 | B5:4 D6:4 G6:4 D6:4 | ^E6:12 r:4')),
            dict(name='verse1', bars=8, chords=['D', 'D', 'C', 'G', 'D', 'C', 'G', 'A'],
                 gtr='M.m.M.O.M.m.M.O.', drums='rock',
                 lead=mel('F#5:4 A5:4 D6:4 A5:4 | B5:2 A5:2 F#5:4 D5:8 | E5:4 G5:4 C6:4 G5:4 | B5:8 G5:8 '
                          '| F#5:4 A5:4 D6:4 F#6:4 | E6:4 C6:4 G5:4 C6:4 | B5:4 D6:4 G6:4 D6:4 | ^E6:12 r:4')),
            dict(name='chorus1', bars=8, chords=['D', 'A', 'G', 'A', 'D', 'C', 'G', 'A'],
                 gtr='P...P.P.P...P.P.', drums='chorus', pad=True,
                 lead=mel('^F#6:6 D6:2 A5:4 D6:4 | E6:6 C#6:2 A5:8 | D6:4 B5:4 G5:4 B5:4 | ^C#6:8 A5:8 '
                          '| F#6:6 D6:2 A5:4 F#6:4 | G6:6 E6:2 C6:8 | D6:4 B5:4 G6:4 F#6:4 | ^E6:12 r:4')),
            dict(name='verse2', bars=8, chords=['D', 'C', 'G', 'D', 'Bm', 'G', 'Em', 'A'],
                 gtr='M.m.O.m.M.m.O.m.', drums='rock2',
                 lead=mel('D6:2 D6:2 C6:2 A5:2 F#5:4 A5:4 | C6:4 G5:4 E5:4 G5:4 | B5:4 G5:4 D6:4 B5:4 | A5:8 F#5:8 '
                          '| B5:4 D6:4 F#6:4 D6:4 | G6:4 D6:4 B5:4 G5:4 | E6:4 B5:4 G5:4 B5:4 | ^A5:12 r:4')),
            dict(name='chorus2', bars=8, chords=['D', 'A', 'G', 'A', 'D', 'C', 'G', 'A'],
                 gtr='P...P.P.P...P.P.', drums='chorus', pad=True,
                 lead=mel('^F#6:6 D6:2 A5:4 D6:4 | E6:6 C#6:2 A5:8 | D6:4 B5:4 G5:4 B5:4 | ^C#6:8 A5:8 '
                          '| F#6:6 D6:2 A5:4 F#6:4 | G6:6 E6:2 C6:8 | D6:4 B5:4 G6:4 F#6:4 | ^E6:12 r:4')),
            dict(name='solo', bars=8, chords=['G', 'A', 'D', 'Bm', 'G', 'A', 'C', 'A'],
                 gtr='M.m.M.m.O.m.M.m.', drums='double', lead='solo'),
            dict(name='chorus3', bars=8, chords=['D', 'A', 'G', 'A', 'D', 'C', 'G', 'A'],
                 gtr='P...P.P.P...P.P.', drums='chorus', pad=True, bigfill=True,
                 lead=mel('^F#6:6 D6:2 A5:4 D6:4 | E6:6 C#6:2 A5:8 | G6:4 F#6:4 D6:4 B5:4 | ^E6:8 A5:8 '
                          '| A6:6 F#6:2 D6:4 F#6:4 | G6:6 E6:2 C6:8 | D6:4 B5:4 G6:4 F#6:4 | ^A6:12 r:4')),
        ],
    ),

    # 4. Race 2 - Canyon Road Course (E minor, 154 BPM, 48 bars ~74.8s)
    dict(
        name='music_race2', bpm=154, spb=4, key='E', scale='minor', seed=104, loop=True,
        gtr_gain=12.0, lead_gain=16.5, kick_f=44, snare_f=175, rt60=1.4, solo_range=(64, 88),
        desc='Canyon road course, heavy minor galloping hard rock (E minor, 154 BPM)',
        sections=[
            dict(name='intro', bars=4, chords=['Em', 'Em', 'C', 'D'],
                 gtr='M.mmM.mmM.mmO...', drums='gallop',
                 lead=mel('E5:4 G5:4 B5:4 E6:4 | ^D6:6 B5:2 G5:8 | C6:4 G5:4 E5:4 G5:4 | F#5:4 A5:4 D6:8')),
            dict(name='verse', bars=8, chords=['Em', 'Em', 'G', 'D', 'Em', 'C', 'Am', 'B'],
                 gtr='M.mmM.mmM.mmM.O.', drums='gallop',
                 lead=mel('E5:2 G5:2 B5:4 E5:2 G5:2 B5:4 | D6:4 B5:4 G5:4 E5:4 | G5:4 B5:4 D6:4 B5:4 | A5:8 F#5:8 '
                          '| E5:2 G5:2 B5:4 E6:4 B5:4 | C6:4 G5:4 E5:4 G5:4 | A5:4 C6:4 E6:4 C6:4 | ^B5:12 r:4')),
            dict(name='chorus1', bars=8, chords=['C', 'D', 'Em', 'G', 'C', 'D', 'B', 'B'],
                 gtr='P...P.P.P...P.P.', drums='double', pad=True,
                 lead=mel('^E6:6 C6:2 G5:4 C6:4 | F#6:6 D6:2 A5:8 | G6:4 F#6:4 E6:4 B5:4 | D6:8 B5:8 '
                          '| E6:6 C6:2 G5:4 E6:4 | F#6:6 D6:2 A5:8 | ^B5:8 D#6:8 | F#6:12 r:4')),
            dict(name='bridge', bars=8, chords=['Am', 'Em', 'C', 'B', 'Am', 'Em', 'F', 'B'],
                 gtr='O.......O...O...', drums='half', pad=True,
                 lead=mel('A5:8 C6:4 E6:4 | B5:8 G5:4 E5:4 | C6:8 G5:4 E5:4 | ^F#5:12 r:4 '
                          '| A5:8 C6:4 E6:4 | G6:8 E6:4 B5:4 | F6:6 E6:2 C6:4 A5:4 | ^B5:12 r:4')),
            dict(name='solo', bars=8, chords=['Em', 'D', 'C', 'B', 'Em', 'D', 'C', 'B'],
                 gtr='M.mmM.mmM.mmM.mm', drums='double', lead='solo'),
            dict(name='chorus2', bars=8, chords=['C', 'D', 'Em', 'G', 'C', 'D', 'B', 'B'],
                 gtr='P...P.P.P...P.P.', drums='double', pad=True, bigfill=True,
                 lead=mel('^E6:6 C6:2 G5:4 C6:4 | F#6:6 D6:2 A5:8 | G6:4 F#6:4 E6:4 B5:4 | D6:8 B5:8 '
                          '| G6:6 E6:2 C6:4 E6:4 | A6:6 F#6:2 D6:8 | ^F#6:8 D#6:8 | B6:12 r:4')),
            dict(name='outro', bars=4, chords=['Em', 'D', 'C', 'B'],
                 gtr='M.mmM.mmO.O.O...', drums='gallop',
                 lead=mel('E6:4 B5:4 G5:4 E5:4 | D6:4 A5:4 F#5:4 D5:4 | C6:4 G5:4 E5:4 C5:4 | ^B5:12 r:4')),
        ],
    ),

    # 5. Race 3 - Night Neon City (C minor, 160 BPM, 52 bars ~78.0s)
    dict(
        name='music_race3', bpm=160, spb=4, key='C', scale='minor', seed=105, loop=True,
        gtr_gain=10.5, lead_gain=15.5, kick_f=46, snare_f=195, rt60=1.7, solo_range=(63, 87),
        desc='Night neon city driving minor synth-rock with pads & arps (C minor, 160 BPM)',
        sections=[
            dict(name='intro', bars=4, chords=['Cm', 'Ab', 'Bb', 'G'],
                 gtr=None, bass=True, bpat='m.m.m.m.m.m.m.m.', drums='kick4', pad=True, arp=True,
                 lead=mel('C6:8 G5:4 Eb5:4 | Ab5:8 Eb5:8 | Bb5:8 F5:4 D5:4 | G5:12 r:4')),
            dict(name='verse1', bars=8, chords=['Cm', 'Cm', 'Ab', 'Bb', 'Cm', 'Ab', 'Fm', 'G'],
                 gtr='M.m.M.m.M.m.M.O.', drums='four', arp=True,
                 lead=mel('G5:4 C6:4 Eb6:4 C6:4 | D6:4 C6:4 G5:8 | Ab5:4 C6:4 Eb6:4 C6:4 | Bb5:8 F5:8 '
                          '| G5:4 C6:4 Eb6:4 G6:4 | F6:4 Eb6:4 C6:4 Ab5:4 | F5:4 Ab5:4 C6:4 Ab5:4 | ^G5:12 r:4')),
            dict(name='chorus1', bars=8, chords=['Ab', 'Bb', 'Cm', 'Eb', 'Ab', 'Bb', 'G', 'G'],
                 gtr='P...P.P.P...P.P.', drums='chorus', pad=True, arp=True,
                 lead=mel('^Eb6:6 C6:2 Ab5:4 C6:4 | F6:6 D6:2 Bb5:8 | G6:4 F6:4 Eb6:4 C6:4 | Eb6:8 Bb5:8 '
                          '| Eb6:6 C6:2 Ab5:4 Eb6:4 | F6:6 D6:2 Bb5:8 | ^G6:8 D6:8 | B5:12 r:4')),
            dict(name='breakdown', bars=8, chords=['Fm', 'Cm', 'Ab', 'G', 'Fm', 'Cm', 'Bb', 'G'],
                 gtr='M...m...M...m...', drums='four', pad=True, arp=True,
                 lead=mel('C6:6 Ab5:2 F5:8 | G5:6 Eb5:2 C5:8 | Ab5:4 C6:4 Eb6:4 C6:4 | B5:8 G5:8 '
                          '| C6:6 Ab5:2 F5:8 | Eb6:6 C6:2 G5:8 | F6:4 D6:4 Bb5:4 F5:4 | ^G5:12 r:4')),
            dict(name='solo', bars=8, chords=['Cm', 'Ab', 'Bb', 'Gm', 'Cm', 'Ab', 'Fm', 'G'],
                 gtr='M.m.M.m.O.m.M.m.', drums='double', arp=True, lead='solo'),
            dict(name='chorus2', bars=8, chords=['Ab', 'Bb', 'Cm', 'Eb', 'Ab', 'Bb', 'G', 'G'],
                 gtr='P...P.P.P...P.P.', drums='chorus', pad=True, arp=True, bigfill=True,
                 lead=mel('^Eb6:6 C6:2 Ab5:4 C6:4 | F6:6 D6:2 Bb5:8 | G6:4 F6:4 Eb6:4 C6:4 | G6:8 Eb6:8 '
                          '| Ab6:6 G6:2 Eb6:4 C6:4 | F6:6 D6:2 Bb5:8 | ^G6:8 D6:8 | G6:12 r:4')),
            dict(name='outro', bars=8, chords=['Cm', 'Ab', 'Bb', 'G', 'Cm', 'Ab', 'Bb', 'G'],
                 gtr='M.m.O.m.M.m.O.m.', drums='four', pad=True, arp=True,
                 lead=mel('C6:4 G5:4 Eb6:4 C6:4 | Ab5:4 Eb6:4 C6:4 Ab5:4 | Bb5:4 F6:4 D6:4 Bb5:4 | G5:8 B5:8 '
                          '| C6:4 G5:4 Eb6:4 G6:4 | Ab6:4 Eb6:4 C6:4 Ab5:4 | Bb5:4 D6:4 F6:4 D6:4 | ^G6:12 r:4')),
        ],
    ),

    # 6. Race 4 - Twilight Superspeedway (A blues shuffle/boogie, 164 BPM, spb=3, 52 bars ~76.1s)
    dict(
        name='music_race4', bpm=164, spb=3, key='A', scale='blues', seed=106, loop=True,
        gtr_gain=10.5, lead_gain=15.5, kick_f=48, snare_f=185, rt60=1.4, solo_range=(64, 88),
        desc='Twilight superspeedway fast shuffle/boogie hard rock (A blues, 164 BPM, 12/8)',
        sections=[
            dict(name='intro', bars=4, chords=['A', 'A', 'G', 'D E'],
                 gtr='M.SM.TM.SM.O', drums='hits12',
                 lead=mel('A5:3 C6:2 C#6:1 E6:3 A5:3 | G6:3 E6:3 C6:3 A5:3 | G5:3 B5:3 D6:6 | D6:3 F#6:3 E6:6')),
            dict(name='verse1', bars=8, chords=['A', 'A', 'A', 'A', 'D', 'D', 'A', 'E'],
                 gtr='M.SM.TM.SM.T', drums='shuffle',
                 lead=mel('E6:3 C6:2 A5:1 G5:3 A5:3 | C6:3 A5:3 r:6 | E6:3 G6:3 A6:3 G6:3 | E6:6 r:6 '
                          '| D6:3 F#6:3 A6:3 F#6:3 | D6:6 C6:3 A5:3 | C#6:3 E6:3 A5:6 | ^E6:9 r:3')),
            dict(name='chorus1', bars=8, chords=['A', 'G', 'D', 'A', 'A', 'G', 'D', 'E'],
                 gtr='P..P.PP..P.P', drums='shuffle2', pad=True,
                 lead=mel('^A6:4 G6:2 E6:3 C#6:3 | G6:4 D6:2 B5:6 | F#6:4 D6:2 A5:3 D6:3 | ^E6:6 A5:6 '
                          '| A6:4 G6:2 E6:3 A6:3 | G6:4 D6:2 B5:6 | F#6:3 D6:3 A5:3 D6:3 | ^E6:9 r:3')),
            dict(name='verse2', bars=8, chords=['A', 'A', 'D', 'D', 'A', 'G', 'D', 'E'],
                 gtr='M.SM.TM.SM.T', drums='shuffle',
                 lead=mel('A5:2 C6:1 E6:3 G6:3 E6:3 | C#6:3 A5:3 G5:3 E5:3 | D5:3 F#5:3 A5:3 D6:3 | C6:3 A5:3 F#5:6 '
                          '| A5:3 C#6:3 E6:3 A6:3 | G6:3 D6:3 B5:3 G5:3 | F#5:3 A5:3 D6:3 A5:3 | ^E6:9 r:3')),
            dict(name='solo', bars=8, chords=['A', 'A', 'D', 'D', 'A', 'G', 'D', 'E'],
                 gtr='M.SM.TM.SM.T', drums='shuffle2', lead='solo'),
            dict(name='bridge', bars=8, chords=['D', 'D', 'A', 'A', 'G', 'D', 'E', 'E'],
                 gtr='O..O..O.OO..', drums='shuffle', pad=True,
                 lead=mel('D6:6 F#6:3 A6:3 | G6:6 F#6:3 D6:3 | E6:6 C#6:3 A5:3 | G5:6 A5:6 '
                          '| G6:6 D6:3 B5:3 | F#6:6 D6:3 A5:3 | E6:6 G#6:6 | ^B6:9 r:3')),
            dict(name='chorus2', bars=8, chords=['A', 'G', 'D', 'A', 'A', 'G', 'D', 'E'],
                 gtr='P..P.PP..P.P', drums='shuffle2', pad=True, bigfill=True,
                 lead=mel('^A6:4 G6:2 E6:3 C#6:3 | G6:4 D6:2 B5:6 | F#6:4 D6:2 A5:3 D6:3 | ^E6:6 A5:6 '
                          '| A6:4 G6:2 E6:3 A6:3 | B6:4 G6:2 D6:6 | A6:3 F#6:3 D6:3 F#6:3 | ^A6:9 r:3')),
        ],
    ),

    # 6b. Race 5 - Daytona Tri-Oval Arena Rock Anthem (F major, 168 BPM, 52 bars ~74.3s)
    dict(
        name='music_race5', bpm=168, spb=4, key='F', scale='major', seed=115, loop=True,
        gtr_gain=10.0, lead_gain=16.0, kick_f=50, snare_f=190, rt60=1.5, solo_range=(65, 89),
        desc='Daytona Tri-Oval triumphant Sega-style arena rock anthem (F major, 168 BPM)',
        sections=[
            dict(name='intro', bars=4, chords=['F', 'C', 'Dm', 'Bb'],
                 gtr='O...O.O.O...O.O.', drums='hits', pad=True, arp=True,
                 lead=mel('F5:4 A5:4 C6:4 F6:4 | ^E6:6 C6:2 G5:8 | D6:4 F6:4 A6:4 F6:4 | ^D6:12 r:4')),
            dict(name='verse1', bars=8, chords=['F', 'F', 'Bb', 'C', 'Dm', 'C', 'Bb', 'C'],
                 gtr='O.M.O.M.M.m.O.m.', drums='punk',
                 lead=mel('F5:2 A5:2 C6:4 F6:4 C6:4 | D6:2 C6:2 A5:4 F5:8 | Bb5:4 D6:4 F6:4 D6:4 | E6:8 C6:8 '
                          '| D6:4 F6:4 A6:4 F6:4 | G6:4 E6:4 C6:4 E6:4 | D6:4 Bb5:4 F6:4 D6:4 | ^E6:12 r:4')),
            dict(name='chorus1', bars=8, chords=['F', 'C', 'Dm', 'Bb', 'F', 'C', 'Bb', 'C'],
                 gtr='P...P.P.P...P.P.', drums='chorus', pad=True,
                 lead=mel('^F6:6 C6:2 A5:4 C6:4 | G6:6 E6:2 C6:8 | F6:4 D6:4 A5:4 D6:4 | ^D6:8 Bb5:8 '
                          '| A6:6 F6:2 C6:4 F6:4 | G6:6 E6:2 C6:8 | F6:4 D6:4 Bb5:4 F6:4 | ^G6:12 r:4')),
            dict(name='verse2', bars=8, chords=['Dm', 'Bb', 'F', 'C', 'Dm', 'Bb', 'Gm', 'C'],
                 gtr='M.m.O.m.M.m.O.m.', drums='rock2', arp=True,
                 lead=mel('A5:4 F5:4 D6:4 A5:4 | Bb5:4 D6:4 F6:4 D6:4 | C6:4 F6:4 A6:4 F6:4 | G6:8 E6:8 '
                          '| D6:4 F6:4 A6:4 F6:4 | D6:4 Bb5:4 F6:4 D6:4 | G6:4 D6:4 Bb5:4 D6:4 | ^E6:12 r:4')),
            dict(name='solo', bars=8, chords=['F', 'C', 'Dm', 'Bb', 'F', 'C', 'Bb', 'C'],
                 gtr='O.M.O.M.O.M.O.M.', drums='double', arp=True, lead='solo'),
            dict(name='chorus2', bars=8, chords=['F', 'C', 'Dm', 'Bb', 'F', 'C', 'Bb', 'C'],
                 gtr='P...P.P.P...P.P.', drums='chorus', pad=True, bigfill=True,
                 lead=mel('^F6:6 C6:2 A5:4 C6:4 | G6:6 E6:2 C6:8 | A6:4 F6:4 D6:4 F6:4 | ^F6:8 D6:8 '
                          '| A6:6 F6:2 C6:4 F6:4 | G6:6 E6:2 C6:8 | Bb6:4 A6:4 F6:4 D6:4 | ^C7:12 r:4')),
            dict(name='tag', bars=8, chords=['F', 'Bb', 'C', 'F', 'Dm', 'Bb', 'C', 'F'],
                 gtr='O...O.O.O...O.O.', drums='rock', pad=True,
                 lead=mel('F6:4 C6:4 A5:4 C6:4 | Bb5:4 D6:4 F6:8 | G6:4 E6:4 C6:4 E6:4 | A6:8 F6:8 '
                          '| F6:4 D6:4 A5:4 D6:4 | Bb5:4 D6:4 F6:4 D6:4 | E6:4 G6:4 C6:4 E6:4 | ^F6:12 r:4')),
        ],
    ),

    # 7. Results - Triumphant Victory Groove (G major, 144 BPM, 16 bars ~26.7s)
    dict(
        name='music_results', bpm=144, spb=4, key='G', scale='major', seed=107, loop=True,
        gtr_gain=8.5, lead_gain=14.0, rt60=1.6, solo_range=(67, 88),
        desc='Triumphant victory groove for race results (G major, 144 BPM)',
        sections=[
            dict(name='theme', bars=8, chords=['G', 'D', 'Em', 'C', 'G', 'D', 'C', 'D'],
                 gtr='O...O.M.O...O.M.', drums='rock2', pad=True,
                 lead=mel('G5:4 B5:4 D6:4 G6:4 | ^F#6:6 D6:2 A5:8 | E6:4 D6:4 B5:4 G5:4 | C6:8 G5:8 '
                          '| G5:4 B5:4 D6:4 G6:4 | A6:6 F#6:2 D6:8 | E6:4 C6:4 G5:4 C6:4 | ^D6:12 r:4')),
            dict(name='celebrate', bars=8, chords=['C', 'D', 'Em', 'G', 'C', 'D', 'G', 'D'],
                 gtr='P...P.P.P...P.P.', drums='chorus', pad=True, bigfill=True, lead='solo'),
        ],
    ),

    # 8. Jingle Finish - Checkered-flag fanfare (~4.2s one-shot)
    dict(
        name='jingle_finish', bpm=156, spb=4, key='E', scale='major', seed=108, loop=False, tail=1.1,
        gtr_gain=9.5, lead_gain=15.0, rt60=1.8,
        desc='Checkered-flag victory fanfare one-shot',
        sections=[
            dict(name='fanfare', bars=2, chords=['A B', 'E'],
                 gtr='O...O...O.......', drums='rec', fill=False, pad=True,
                 lead=mel('A5:2 C#6:2 E6:4 B5:2 D#6:2 F#6:4 | ^G#6:4 F#6:4 E6:8')),
        ],
    ),

    # 9. Jingle Game Over - Rock game over sting (~4.6s one-shot)
    dict(
        name='jingle_gameover', bpm=140, spb=4, key='A', scale='minor', seed=109, loop=False, tail=1.2,
        gtr_gain=11.0, lead_gain=15.0, rt60=2.0,
        desc='Classic arcade rock game over sting one-shot',
        sections=[
            dict(name='sting', bars=2, chords=['Am G', 'F E'],
                 gtr='O.......O.......', drums='hits', fill=False, pad=True,
                 lead=mel('E6:4 C6:4 D6:4 B5:4 | C6:4 A5:4 ^G#5:8')),
        ],
    ),

    # 10. Jingle New Record - Celebratory new record sting (~3.3s one-shot)
    dict(
        name='jingle_record', bpm=176, spb=4, key='C', scale='major', seed=110, loop=False, tail=0.6,
        gtr_gain=9.0, lead_gain=14.5, rt60=1.5,
        desc='New record fanfare sting one-shot',
        sections=[
            dict(name='sting', bars=2, chords=['F G', 'C'],
                 gtr='O.O.O.O.P.......', drums='rec', fill=False, pad=True,
                 lead=mel('C6:2 E6:2 F6:2 A6:2 G6:2 B6:2 D7:2 B6:2 | ^C7:16')),
        ],
    ),
]


# ---------------------------------------------------------------------------
# Sound effects (31 files, 44.1 kHz, -3 dBFS; mono except crowd_*)
# ---------------------------------------------------------------------------

def sfx_engine_low():
    """Seamless 1.0s V8 low-RPM rumble (pitch-shiftable)."""
    n = SR  # 1.0s exact
    t = tvec(n)
    rng = np.random.default_rng(201)
    f0 = 56.0  # integer Hz -> exact cycles in 1.0s
    # Cross-plane V8 lope: sub-harmonic + firing harmonics with uneven amplitude modulation
    lope = 1.0 + 0.18 * np.sin(2 * np.pi * 14.0 * t) + 0.10 * np.cos(2 * np.pi * 28.0 * t + 0.7)
    y = np.zeros(n)
    harmonics = [(0.5, 0.55), (1.0, 1.0), (1.5, 0.42), (2.0, 0.85), (3.0, 0.55),
                 (4.0, 0.38), (5.0, 0.22), (6.0, 0.16), (8.0, 0.09)]
    for mult, amp_ in harmonics:
        ph = rng.random() * 2 * np.pi
        y += amp_ * np.sin(2 * np.pi * (f0 * mult) * t + ph)
    y *= lope
    # Exhaust throat rasp + mechanical chug
    rasp = fft_noise(n, 90, 950, rng, tilt=1.0) * (0.25 + 0.25 * np.sin(2 * np.pi * f0 * t) ** 2)
    y = np.tanh(1.8 * (y + rasp))
    y = cfilt(y, butter('highpass', 32), peaking(112, 5, 1.4), peaking(280, 4, 1.2),
              butter('lowpass', 2200, 3))
    return y


def sfx_engine_high():
    """Seamless 1.0s V8 high-RPM scream (pitch-shiftable)."""
    n = SR
    t = tvec(n)
    rng = np.random.default_rng(202)
    f0 = 168.0  # integer Hz -> exact cycles in 1.0s
    # Subtle micro-flutter (exact 6 Hz)
    fm = 0.35 * np.sin(2 * np.pi * 6.0 * t)
    ph0 = 2 * np.pi * f0 * t + fm
    y = np.zeros(n)
    harmonics = [(0.5, 0.28), (1.0, 1.0), (1.5, 0.32), (2.0, 0.92), (3.0, 0.75),
                 (4.0, 0.58), (5.0, 0.42), (6.0, 0.30), (7.0, 0.20), (8.0, 0.15), (10.0, 0.09)]
    for mult, amp_ in harmonics:
        y += amp_ * np.sin(mult * ph0 + rng.random() * 2 * np.pi)
    rasp = fft_noise(n, 400, 3800, rng, tilt=0.5) * (0.28 + 0.18 * np.sin(ph0) ** 2)
    y = np.tanh(2.4 * (y + rasp))
    y = cfilt(y, butter('highpass', 75), peaking(850, 4.5, 1.1), peaking(2200, 4.0, 1.3),
              butter('lowpass', 6200, 3))
    return y


def sfx_engine_ai():
    """Seamless 1.0s buzzier opponent engine."""
    n = SR
    t = tvec(n)
    rng = np.random.default_rng(203)
    f0 = 132.0  # exact integer cycles in 1.0s
    ph = (f0 * t) % 1.0
    dt = np.full(n, f0 / SR)
    y = 0.7 * blep_saw(ph, dt) + 0.45 * blep_saw((2 * f0 * t) % 1.0, dt * 2)
    y += 0.35 * np.sin(2 * np.pi * (f0 * 0.5) * t)
    y += 0.22 * fft_noise(n, 300, 2800, rng) * (0.5 + 0.5 * np.sin(2 * np.pi * f0 * t))
    y = np.tanh(2.1 * y)
    y = cfilt(y, butter('highpass', 95), peaking(700, 5.5, 1.5), peaking(1650, 4.0, 1.4),
              butter('lowpass', 4200, 3))
    return y


def sfx_tire_screech():
    """Seamless 1.5s arcade tire screech."""
    n = int(1.5 * SR)  # 66150 samples; 1.5s -> frequencies in multiples of 2/3 Hz are periodic
    t = tvec(n)
    rng = np.random.default_rng(204)
    # Periodic LFOs (cycles per 1.5s must be integers: 2/1.5, 4/1.5, 10/1.5 Hz)
    lfo1 = np.sin(2 * np.pi * (4.0 / 1.5) * t)
    lfo2 = np.sin(2 * np.pi * (10.0 / 1.5) * t + 1.1)
    # Exact integer cycles over 1.5s
    f1 = round(1480.0 * 1.5) / 1.5
    f2 = round(2620.0 * 1.5) / 1.5
    f3 = round(3890.0 * 1.5) / 1.5
    s1 = np.sin(2 * np.pi * f1 * t + 4.0 * lfo1 + 1.5 * lfo2)
    s2 = np.sin(2 * np.pi * f2 * t + 5.5 * lfo2 - 2.0 * lfo1)
    s3 = np.sin(2 * np.pi * f3 * t + 3.0 * lfo1)
    nz = fft_noise(n, 1100, 5200, rng) * (0.65 + 0.35 * lfo1)
    y = 0.45 * s1 + 0.35 * s2 + 0.18 * s3 + 0.55 * nz
    y = np.tanh(1.7 * y)
    y = cfilt(y, butter('highpass', 750), peaking(1550, 4.5, 2.0), peaking(2700, 3.5, 2.2),
              butter('lowpass', 6500, 3))
    return y


def sfx_curb_rumble():
    """Seamless 0.5s rhythmic rumble strip."""
    n = int(0.5 * SR)
    rng = np.random.default_rng(205)
    y = np.zeros(n)
    hits = 6  # 12 Hz thumps
    thump_n = int(0.075 * SR)
    tt = tvec(thump_n)
    f = 135 * np.exp(-tt / 0.012) + 52
    thump = np.sin(2 * np.pi * np.cumsum(f) / SR) * np.exp(-tt / 0.032)
    slap = lfilt(rng.standard_normal(thump_n), butter('bandpass', [200, 1400])) * np.exp(-tt / 0.018) * 0.45
    unit = np.tanh(1.6 * (thump + slap))
    for k in range(hits):
        circ_add(y, unit * (0.92 + 0.08 * (k % 2)), int(k * n / hits))
    y += 0.15 * fft_noise(n, 50, 450, rng)
    return cfilt(y, butter('highpass', 35), butter('lowpass', 1800))


def sfx_wind():
    """Seamless 2.0s aerodynamic wind rush."""
    n = int(2.0 * SR)
    t = tvec(n)
    rng = np.random.default_rng(206)
    base = fft_noise(n, 140, 1400, rng, tilt=1.2)
    whistle = fft_noise(n, 650, 2600, rng, tilt=0.4) * (0.55 + 0.45 * np.sin(2 * np.pi * 0.5 * t))
    low = fft_noise(n, 45, 240, rng, tilt=1.5) * (0.7 + 0.3 * np.cos(2 * np.pi * 1.0 * t))
    y = 0.55 * base + 0.30 * whistle + 0.45 * low
    return cfilt(y, butter('highpass', 45), butter('lowpass', 3200))


def sfx_scrape_loop():
    """Seamless 1.0s metal-on-guardrail scrape."""
    n = SR
    t = tvec(n)
    rng = np.random.default_rng(207)
    mod = 0.65 + 0.35 * np.sin(2 * np.pi * 9.0 * t) * np.cos(2 * np.pi * 4.0 * t)
    grit = fft_noise(n, 1400, 9500, rng, tilt=-0.3) * mod
    ring = (np.sin(2 * np.pi * 2340 * t) + 0.7 * np.sin(2 * np.pi * 3710 * t)
            + 0.5 * np.sin(2 * np.pi * 5180 * t)) * fft_noise(n, 80, 900, rng) * 0.45
    body = fft_noise(n, 220, 1200, rng) * 0.35
    y = np.tanh(1.9 * (grit + ring + body))
    return cfilt(y, butter('highpass', 300), peaking(3200, 4, 1.5), butter('lowpass', 10500))


def sfx_offroad_loop():
    """Seamless 1.0s gravel/dirt off-road rumble."""
    n = SR
    rng = np.random.default_rng(208)
    rumble = fft_noise(n, 45, 260, rng, tilt=1.0) * 0.75
    gravel = fft_noise(n, 500, 4200, rng, tilt=0.2) * 0.40
    y = rumble + gravel
    # Circularly scatter pebble/clod impacts
    pn = int(0.025 * SR)
    pt = tvec(pn)
    for _ in range(55):
        f_p = rng.uniform(400, 2600)
        peb = lfilt(rng.standard_normal(pn), butter('bandpass', [f_p * 0.6, min(f_p * 1.5, 9000)]))
        peb *= np.exp(-pt / rng.uniform(0.003, 0.010)) * rng.uniform(0.3, 0.9)
        circ_add(y, peb, int(rng.integers(0, n)))
    return cfilt(np.tanh(1.4 * y), butter('highpass', 40), butter('lowpass', 5500))


def sfx_crowd_loop():
    """Seamless 4.0s stereo stadium crowd + cheering + distant air horns."""
    n = int(4.0 * SR)
    t = tvec(n)
    rng = np.random.default_rng(209)
    st = np.zeros((2, n))
    for c in range(2):
        swell = 0.75 + 0.25 * np.sin(2 * np.pi * 0.25 * t + c * 1.4) + 0.12 * np.sin(2 * np.pi * 0.75 * t + c)
        bed = fft_noise(n, 180, 4200, rng, tilt=0.9) * swell
        # Vocal formant shaping for realistic stadium roar
        bed = (0.55 * cfilt(bed, butter('bandpass', [280, 750]))
               + 0.65 * cfilt(bed, butter('bandpass', [750, 1700]))
               + 0.45 * cfilt(bed, butter('bandpass', [1800, 3600])))
        st[c] = bed
    # Distant air horns circularly placed
    horn_times = [0.6, 2.35]
    horn_freqs = [(440.0, 554.37), (392.0, 493.88)]
    for ht, (f1, f2) in zip(horn_times, horn_freqs):
        hn = int(0.65 * SR)
        tt = tvec(hn)
        env = (1 - np.exp(-tt / 0.015)) * np.exp(-np.maximum(0, tt - 0.35) / 0.12)
        h = (osc_saw(f1, hn) + osc_saw(f1 * 1.006, hn) + 0.8 * osc_saw(f2, hn)) * env
        h = lfilt(h, butter('bandpass', [350, 2600])) * 0.14
        p = pan(h, rng.uniform(-0.6, 0.6))
        s0 = int(ht * SR)
        for c in range(2):
            circ_add(st[c], p[c], s0)
    ir = make_ir(1.2, 1.1, np.random.default_rng(210), lp=4500, predelay=0.02, stereo=True)
    st = st * 0.75 + circ_conv(st, ir) * 0.35
    return cfilt(st, butter('highpass', 110), butter('lowpass', 7500))


def sfx_crowd_cheer():
    """One-shot 3.0s stereo stadium cheer burst."""
    n = int(3.0 * SR)
    t = tvec(n)
    rng = np.random.default_rng(211)
    env = (1 - np.exp(-t / 0.14)) * np.exp(-np.maximum(0, t - 1.1) / 0.75)
    st = np.zeros((2, n))
    for c in range(2):
        raw = rng.standard_normal(n)
        cheer = (0.5 * lfilt(raw, butter('bandpass', [320, 850]))
                 + 0.8 * lfilt(raw, butter('bandpass', [850, 2100]))
                 + 0.55 * lfilt(raw, butter('bandpass', [2100, 4500])))
        st[c] = cheer * env
    # Celebratory stadium horn blast
    hn = int(0.85 * SR)
    tt = tvec(hn)
    henv = (1 - np.exp(-tt / 0.015)) * np.exp(-np.maximum(0, tt - 0.45) / 0.16)
    horn = (osc_saw(466.16, hn) + osc_saw(587.33, hn) + osc_saw(698.46, hn)) * henv
    horn = lfilt(horn, butter('bandpass', [400, 3200])) * 0.12
    place(st, pan(horn, 0.25), int(0.18 * SR))
    ir = make_ir(1.2, 1.0, np.random.default_rng(212), lp=5000, predelay=0.015, stereo=True)
    st = st * 0.75 + signal.fftconvolve(st, ir, axes=-1)[..., :n] * 0.4
    fl = int(0.25 * SR)
    st[:, -fl:] *= np.linspace(1, 0, fl) ** 2
    return lfilt(st, butter('highpass', 100), butter('lowpass', 8500))


def sfx_crash_heavy():
    """Massive arcade car crash (~1.4s)."""
    n = int(1.4 * SR)
    t = tvec(n)
    rng = np.random.default_rng(213)
    # Deep sub impact
    f_sub = 135 * np.exp(-t / 0.045) + 32
    sub = np.sin(2 * np.pi * np.cumsum(f_sub) / SR) * np.exp(-t / 0.35) * 1.1
    # Heavy metallic crunch noise
    crunch = lfilt(rng.standard_normal(n), butter('bandpass', [120, 4500])) * np.exp(-t / 0.26)
    crunch += lfilt(rng.standard_normal(n), butter('highpass', 2200)) * np.exp(-t / 0.14) * 0.8
    # Metallic clang resonances
    clang = modes(n, [240, 415, 690, 1180, 1940, 3150],
                  [0.35, 0.28, 0.22, 0.18, 0.12, 0.08],
                  [0.5, 0.45, 0.38, 0.30, 0.22, 0.15], rng)
    # Debris/glass tinkle tail
    debris = np.zeros(n)
    dn = int(0.06 * SR)
    dt_ = tvec(dn)
    for _ in range(28):
        st = int(rng.uniform(0.05, 0.75) * SR)
        f_g = rng.uniform(2800, 7800)
        g = np.sin(2 * np.pi * f_g * dt_) * np.exp(-dt_ / rng.uniform(0.008, 0.025)) * rng.uniform(0.08, 0.22)
        place(debris, g, st)
    y = np.tanh(2.3 * (sub + 0.9 * crunch + 0.55 * clang)) + 0.45 * debris
    fl = int(0.15 * SR)
    y[-fl:] *= np.linspace(1, 0, fl) ** 2
    return lfilt(y, butter('highpass', 30), butter('lowpass', 11000))


def sfx_crash_light():
    """Tight bumper bump / fender thud (~0.45s)."""
    n = int(0.45 * SR)
    t = tvec(n)
    rng = np.random.default_rng(214)
    f = 175 * np.exp(-t / 0.022) + 55
    thump = np.sin(2 * np.pi * np.cumsum(f) / SR) * np.exp(-t / 0.095)
    crunch = lfilt(rng.standard_normal(n), butter('bandpass', [280, 3400])) * np.exp(-t / 0.075) * 0.75
    clang = modes(n, [320, 610, 1280], [0.09, 0.07, 0.05], [0.35, 0.25, 0.18], rng)
    y = np.tanh(1.9 * (thump + crunch + clang))
    fl = int(0.05 * SR)
    y[-fl:] *= np.linspace(1, 0, fl) ** 2
    return lfilt(y, butter('highpass', 40), butter('lowpass', 7500))


def sfx_shift():
    """Crisp sequential gearbox clunk + brief exhaust chirp (~0.18s)."""
    n = int(0.18 * SR)
    t = tvec(n)
    rng = np.random.default_rng(215)
    clunk = modes(n, [190, 470, 1120, 2400], [0.028, 0.02, 0.012, 0.008], [0.8, 0.6, 0.4, 0.25], rng)
    click = lfilt(rng.standard_normal(n), butter('bandpass', [900, 4800])) * np.exp(-t / 0.008) * 0.7
    chirp = np.sin(2 * np.pi * np.cumsum(260 + 220 * np.exp(-t / 0.02)) / SR) * np.exp(-t / 0.045) * 0.35
    y = np.tanh(1.6 * (clunk + click + chirp))
    return lfilt(y, butter('highpass', 60), butter('lowpass', 8000))


def sfx_backfire():
    """Punchy exhaust backfire pop/crack (~0.35s)."""
    n = int(0.35 * SR)
    t = tvec(n)
    rng = np.random.default_rng(216)
    pop = np.sin(2 * np.pi * np.cumsum(220 * np.exp(-t / 0.012) + 65) / SR) * np.exp(-t / 0.06)
    crack = lfilt(rng.standard_normal(n), butter('bandpass', [180, 5500])) * np.exp(-t / 0.032) * 1.2
    # Secondary small pop 55ms later
    p2 = np.zeros(n)
    n2 = int(0.12 * SR)
    t2 = tvec(n2)
    s2 = lfilt(rng.standard_normal(n2), butter('bandpass', [220, 4000])) * np.exp(-t2 / 0.02) * 0.55
    place(p2, s2, int(0.055 * SR))
    y = np.tanh(2.5 * (pop + crack + p2))
    fl = int(0.05 * SR)
    y[-fl:] *= np.linspace(1, 0, fl) ** 2
    return lfilt(y, butter('highpass', 45), butter('lowpass', 9000))


def sfx_beep_count():
    """Classic arcade countdown beep (A5 = 880 Hz, ~0.32s)."""
    n = int(0.32 * SR)
    t = tvec(n)
    env = (1 - np.exp(-t / 0.002)) * np.exp(-np.maximum(0, t - 0.14) / 0.055)
    y = (0.55 * osc_square(880.0, n, duty=0.5) + 0.35 * osc_saw(880.0, n)
         + 0.25 * np.sin(2 * np.pi * 1760.0 * t)) * env
    return lfilt(y, butter('lowpass', 5500), butter('highpass', 200))


def sfx_beep_go():
    """Exciting GO! synth horn blast (A6 + E6 + A5, ~0.65s)."""
    n = int(0.65 * SR)
    t = tvec(n)
    env = (1 - np.exp(-t / 0.003)) * np.exp(-np.maximum(0, t - 0.36) / 0.11)
    y = (0.5 * osc_square(1760.0, n, duty=0.45) + 0.4 * osc_saw(1760.0 * 1.004, n)
         + 0.35 * osc_saw(1318.51, n) + 0.3 * osc_saw(880.0, n)) * env
    y = np.tanh(1.3 * y)
    return lfilt(y, butter('lowpass', 8500), butter('highpass', 250))


def sfx_firework_launch():
    """Rising firework whistle + whoosh (~0.85s)."""
    n = int(0.85 * SR)
    t = tvec(n)
    rng = np.random.default_rng(217)
    f = 480 + 1850 * (t / 0.85) ** 1.3 + 45 * np.sin(2 * np.pi * 24 * t)
    env = (1 - np.exp(-t / 0.025)) * np.exp(-np.maximum(0, t - 0.65) / 0.08)
    whistle = np.sin(2 * np.pi * np.cumsum(f) / SR) * 0.45
    whoosh = lfilt(rng.standard_normal(n), butter('bandpass', [700, 4800])) * 0.55
    y = (whistle + whoosh) * env
    return lfilt(y, butter('highpass', 250), butter('lowpass', 9000))


def sfx_firework_boom():
    """Deep sky firework burst + sparkle crackle (~1.6s)."""
    n = int(1.6 * SR)
    t = tvec(n)
    rng = np.random.default_rng(218)
    f = 115 * np.exp(-t / 0.05) + 34
    boom = np.sin(2 * np.pi * np.cumsum(f) / SR) * np.exp(-t / 0.38)
    burst = lfilt(rng.standard_normal(n), butter('lowpass', 1800)) * np.exp(-t / 0.28) * 0.9
    # Sparkle crackles in the tail
    crackle = np.zeros(n)
    cn = int(0.018 * SR)
    ct = tvec(cn)
    for _ in range(45):
        st = int(rng.uniform(0.12, 1.25) * SR)
        c = lfilt(rng.standard_normal(cn), butter('highpass', 3200)) * np.exp(-ct / 0.004)
        place(crackle, c * rng.uniform(0.15, 0.55), st)
    y = np.tanh(1.8 * (boom + burst)) + 0.5 * crackle
    fl = int(0.2 * SR)
    y[-fl:] *= np.linspace(1, 0, fl) ** 2
    return lfilt(y, butter('highpass', 28), butter('lowpass', 11000))


def sfx_air_wrench():
    """Pit-stop pneumatic impact wrench (~0.55s)."""
    n = int(0.55 * SR)
    t = tvec(n)
    rng = np.random.default_rng(219)
    # Two quick bursts: short tighten + final zip
    env = (np.clip((t - 0.01) / 0.01, 0, 1) * np.clip((0.20 - t) / 0.015, 0, 1)
           + np.clip((t - 0.26) / 0.01, 0, 1) * np.clip((0.50 - t) / 0.025, 0, 1))
    f_spin = 1650 + 950 * np.clip((t - 0.26) / 0.22, 0, 1)
    hammer = 0.55 + 0.45 * np.sign(np.sin(2 * np.pi * 58 * t))
    whine = (osc_saw(f_spin, n) + 0.6 * osc_saw(f_spin * 1.49, n)) * hammer
    air = lfilt(rng.standard_normal(n), butter('highpass', 3500)) * 0.65
    y = np.tanh(1.6 * (0.65 * whine + air)) * env
    return lfilt(y, butter('highpass', 400), butter('lowpass', 10000))


def sfx_jack():
    """Pneumatic pit jack hiss + hydraulic clunk (~0.40s)."""
    n = int(0.40 * SR)
    t = tvec(n)
    rng = np.random.default_rng(220)
    hiss = lfilt(rng.standard_normal(n), butter('bandpass', [1800, 9000]))
    hiss *= (1 - np.exp(-t / 0.015)) * np.exp(-t / 0.14) * 0.85
    # Heavy mechanical lock clunk at 0.14s
    clunk_n = int(0.22 * SR)
    cl = modes(clunk_n, [110, 290, 640, 1420], [0.06, 0.04, 0.025, 0.015], [0.9, 0.6, 0.4, 0.2], rng)
    y = hiss.copy()
    place(y, np.tanh(1.8 * cl) * 0.9, int(0.13 * SR))
    return lfilt(y, butter('highpass', 45), butter('lowpass', 10000))


def sfx_pit_go():
    """Energetic pit-release chime/horn (~0.60s)."""
    n = int(0.60 * SR)
    y = np.zeros(n)
    notes = [(0.0, 523.25, 0.12), (0.09, 659.25, 0.12), (0.18, 783.99, 0.14), (0.27, 1046.5, 0.32)]
    for t0, f, dur in notes:
        m = int(dur * SR)
        tt = tvec(m)
        env = (1 - np.exp(-tt / 0.003)) * np.exp(-tt / (dur * 0.45))
        s = (0.55 * osc_saw(f, m) + 0.45 * osc_square(f * 2, m, duty=0.35)) * env
        place(y, s, int(t0 * SR))
    return lfilt(np.tanh(1.3 * y), butter('lowpass', 7500), butter('highpass', 200))


def sfx_ui_move():
    """Snappy arcade menu move blip (~0.08s)."""
    n = int(0.08 * SR)
    t = tvec(n)
    f = 660 + 260 * (t / 0.08)
    env = (1 - np.exp(-t / 0.0015)) * np.exp(-t / 0.022)
    y = (0.65 * osc_square(f, n, duty=0.35) + 0.35 * np.sin(2 * np.pi * np.cumsum(f * 2) / SR)) * env
    return lfilt(y, butter('lowpass', 6500), butter('highpass', 250))


def sfx_ui_select():
    """Punchy arcade confirm chime (~0.22s)."""
    n = int(0.22 * SR)
    y = np.zeros(n)
    for t0, f, dur in [(0.0, 659.25, 0.10), (0.06, 987.77, 0.16)]:
        m = int(dur * SR)
        tt = tvec(m)
        env = (1 - np.exp(-tt / 0.002)) * np.exp(-tt / (dur * 0.42))
        s = (0.55 * osc_square(f, m, duty=0.4) + 0.45 * osc_saw(f * 2, m)) * env
        place(y, s, int(t0 * SR))
    return lfilt(y, butter('lowpass', 7500), butter('highpass', 200))


def sfx_ui_back():
    """Crisp descending cancel blip (~0.18s)."""
    n = int(0.18 * SR)
    y = np.zeros(n)
    for t0, f, dur in [(0.0, 622.25, 0.08), (0.055, 440.0, 0.12)]:
        m = int(dur * SR)
        tt = tvec(m)
        env = (1 - np.exp(-tt / 0.002)) * np.exp(-tt / (dur * 0.45))
        s = (0.6 * osc_square(f, m, duty=0.5) + 0.3 * osc_saw(f, m)) * env
        place(y, s, int(t0 * SR))
    return lfilt(y, butter('lowpass', 5000), butter('highpass', 180))


def sfx_ui_tick():
    """Short percussive countdown/UI tick (~0.05s)."""
    n = int(0.05 * SR)
    t = tvec(n)
    env = (1 - np.exp(-t / 0.0008)) * np.exp(-t / 0.009)
    y = (np.sin(2 * np.pi * 1480 * t) + 0.5 * np.sin(2 * np.pi * 2960 * t)) * env
    return lfilt(y, butter('highpass', 400))


def sfx_ui_start():
    """Triumphant PRESS START / coin-in arcade chime (~0.75s)."""
    n = int(0.75 * SR)
    y = np.zeros(n)
    # Rapid bright arpeggio C5-G5-C6-E6-G6
    arp = [(0.0, 523.25, 0.22), (0.06, 783.99, 0.22), (0.12, 1046.5, 0.25),
           (0.18, 1318.5, 0.35), (0.24, 1568.0, 0.50)]
    for t0, f, dur in arp:
        m = int(dur * SR)
        tt = tvec(m)
        env = (1 - np.exp(-tt / 0.002)) * np.exp(-tt / (dur * 0.45))
        s = (0.5 * osc_saw(f, m) + 0.4 * osc_square(f, m, duty=0.35) + 0.3 * np.sin(2 * np.pi * 2 * f * tt)) * env
        place(y, s, int(t0 * SR))
    # Sub impact on start
    sn = int(0.25 * SR)
    st = tvec(sn)
    place(y, np.sin(2 * np.pi * np.cumsum(140 * np.exp(-st / 0.03) + 52) / SR) * np.exp(-st / 0.10) * 0.65, 0)
    return lfilt(np.tanh(1.3 * y), butter('lowpass', 9500), butter('highpass', 45))


def sfx_time_extend():
    """Classic arcade checkpoint TIME EXTEND fanfare (~0.90s)."""
    n = int(0.90 * SR)
    y = np.zeros(n)
    arp = [(0.0, 523.25, 0.16), (0.075, 659.25, 0.16), (0.15, 783.99, 0.16),
           (0.225, 987.77, 0.18), (0.30, 1046.5, 0.58), (0.30, 1568.0, 0.58)]
    for t0, f, dur in arp:
        m = int(dur * SR)
        tt = tvec(m)
        env = (1 - np.exp(-tt / 0.002)) * np.exp(-tt / (dur * 0.48))
        s = (0.5 * osc_saw(f, m) + 0.45 * osc_square(f, m, duty=0.3) + 0.25 * np.sin(2 * np.pi * f * 2 * tt)) * env
        place(y, s, int(t0 * SR))
    return lfilt(np.tanh(1.25 * y), butter('lowpass', 9000), butter('highpass', 180))


def sfx_lap():
    """Crisp lap-completed two-tone bell chime (~0.55s)."""
    n = int(0.55 * SR)
    y = np.zeros(n)
    for t0, f, dur in [(0.0, 783.99, 0.20), (0.11, 1174.66, 0.43)]:
        m = int(dur * SR)
        tt = tvec(m)
        env = (1 - np.exp(-tt / 0.002)) * np.exp(-tt / (dur * 0.42))
        s = (0.55 * np.sin(2 * np.pi * f * tt) + 0.35 * osc_saw(f, m)
             + 0.25 * np.sin(2 * np.pi * f * 2 * tt)) * env
        place(y, s, int(t0 * SR))
    return lfilt(y, butter('lowpass', 8500), butter('highpass', 220))


def sfx_eliminated():
    """Dramatic descending elimination buzzer (~1.1s)."""
    n = int(1.1 * SR)
    t = tvec(n)
    f1 = 311.13 * np.exp(-t / 0.85) + 75.0
    f2 = 220.0 * np.exp(-t / 0.85) + 52.0  # dissonant tritone droop
    env = (1 - np.exp(-t / 0.008)) * np.exp(-np.maximum(0, t - 0.65) / 0.22)
    y = (0.55 * osc_saw(f1, n) + 0.55 * osc_saw(f2, n) + 0.35 * osc_square(f2 * 0.5, n)) * env
    y = np.tanh(2.0 * y)
    return lfilt(y, butter('lowpass', 3800), butter('highpass', 45))


def sfx_overtake():
    """Exciting Doppler whoosh + bright pass glint (~0.40s)."""
    n = int(0.40 * SR)
    t = tvec(n)
    rng = np.random.default_rng(221)
    env_w = np.sin(np.pi * t / 0.40) ** 1.4
    whoosh = lfilt(rng.standard_normal(n), butter('bandpass', [280, 3200])) * env_w * 0.75
    f = 520 + 780 * (t / 0.40)
    glint = (0.5 * np.sin(2 * np.pi * np.cumsum(f) / SR)
             + 0.3 * np.sin(2 * np.pi * np.cumsum(f * 1.5) / SR)) * np.exp(-np.maximum(0, t - 0.10) / 0.09) * 0.55
    return lfilt(whoosh + glint, butter('highpass', 150), butter('lowpass', 8000))


def sfx_slipstream():
    """Seamless 1.0s aerodynamic slipstream draft hum."""
    n = SR
    t = tvec(n)
    rng = np.random.default_rng(222)
    lfo = 0.65 + 0.35 * np.sin(2 * np.pi * 3.0 * t)
    air = fft_noise(n, 350, 3600, rng, tilt=0.4) * lfo * 0.65
    hum = (0.40 * np.sin(2 * np.pi * 240 * t + 1.5 * np.sin(2 * np.pi * 2.0 * t))
           + 0.30 * np.sin(2 * np.pi * 480 * t)
           + 0.20 * np.sin(2 * np.pi * 720 * t)) * (0.7 + 0.3 * np.cos(2 * np.pi * 4.0 * t))
    y = air + 0.45 * hum
    return cfilt(y, butter('highpass', 120), peaking(950, 4, 1.5), butter('lowpass', 5500))


def sfx_coin_in():
    """Classic crisp arcade coin-drop twin-tone chime (B5 -> E6) + mechanical slot clink (~0.62s)."""
    n = int(0.62 * SR)
    y = np.zeros(n)
    rng = np.random.default_rng(229)
    # Mechanical coin slot metallic clink
    cn = int(0.035 * SR)
    ct = tvec(cn)
    clink = lfilt(rng.standard_normal(cn), butter('bandpass', [2200, 7500])) * np.exp(-ct / 0.008) * 0.45
    place(y, clink, 0)
    # Iconic arcade B5 -> E6 bell chime
    for t0, f, dur in [(0.04, 987.77, 0.22), (0.125, 1318.51, 0.48)]:
        m = int(dur * SR)
        tt = tvec(m)
        env = (1 - np.exp(-tt / 0.0015)) * np.exp(-tt / (dur * 0.45))
        s = (0.58 * np.sin(2 * np.pi * f * tt)
             + 0.28 * np.sin(2 * np.pi * f * 2.0 * tt)
             + 0.14 * osc_square(f, m, duty=0.5)) * env
        place(y, s, int(t0 * SR))
    return lfilt(np.tanh(1.15 * y), butter('highpass', 320), butter('lowpass', 10500))


# (fn, stereo, loop, description)
SFX_SPECS = {
    'engine_low':      (sfx_engine_low,      False, True,  'V8 low RPM rumble (pitch-shiftable)'),
    'engine_high':     (sfx_engine_high,     False, True,  'V8 high RPM scream (pitch-shiftable)'),
    'engine_ai':       (sfx_engine_ai,       False, True,  'Buzzier opponent engine'),
    'tire_screech':    (sfx_tire_screech,    False, True,  'Tire screech / drift squeal'),
    'curb_rumble':     (sfx_curb_rumble,     False, True,  'Rumble strip / curb thumps'),
    'wind':            (sfx_wind,            False, True,  'High-speed aerodynamic wind rush'),
    'scrape_loop':     (sfx_scrape_loop,     False, True,  'Metal guardrail scrape'),
    'offroad_loop':    (sfx_offroad_loop,    False, True,  'Gravel / off-road rumble'),
    'crowd_loop':      (sfx_crowd_loop,      True,  True,  'Stadium crowd roar + cheering + air horns'),
    'crowd_cheer':     (sfx_crowd_cheer,     True,  False, 'Stadium crowd cheer burst'),
    'crash_heavy':     (sfx_crash_heavy,     False, False, 'Heavy car impact & debris'),
    'crash_light':     (sfx_crash_light,     False, False, 'Light bumper bump'),
    'shift':           (sfx_shift,           False, False, 'Sequential gear shift clunk'),
    'backfire':        (sfx_backfire,        False, False, 'Exhaust backfire pop'),
    'beep_count':      (sfx_beep_count,      False, False, 'Start countdown beep'),
    'beep_go':         (sfx_beep_go,         False, False, 'Start GO! synth blast'),
    'firework_launch': (sfx_firework_launch, False, False, 'Firework whistle launch'),
    'firework_boom':   (sfx_firework_boom,   False, False, 'Firework sky burst & crackle'),
    'air_wrench':      (sfx_air_wrench,      False, False, 'Pit stop pneumatic air wrench'),
    'jack':            (sfx_jack,            False, False, 'Pit stop pneumatic jack'),
    'pit_go':          (sfx_pit_go,          False, False, 'Pit stop release chime'),
    'ui_move':         (sfx_ui_move,         False, False, 'UI cursor move blip'),
    'ui_select':       (sfx_ui_select,       False, False, 'UI confirm selection'),
    'ui_back':         (sfx_ui_back,         False, False, 'UI cancel / back blip'),
    'ui_tick':         (sfx_ui_tick,         False, False, 'UI timer tick'),
    'ui_start':        (sfx_ui_start,        False, False, 'Press Start / coin-in fanfare'),
    'coin_in':         (sfx_coin_in,         False, False, 'Arcade coin insert metallic chime'),
    'time_extend':     (sfx_time_extend,     False, False, 'Checkpoint time extended chime'),
    'lap':             (sfx_lap,             False, False, 'Lap completed chime'),
    'eliminated':      (sfx_eliminated,      False, False, 'Eliminated buzzer'),
    'overtake':        (sfx_overtake,        False, False, 'Overtake Doppler whoosh + glint'),
    'slipstream':      (sfx_slipstream,      False, True,  'Slipstream aerodynamic draft hum'),
}


# ---------------------------------------------------------------------------
# Announcer voice lines (26 files, mono 44.1 kHz, -3 dBFS, edge-tts GuyNeural)
# ---------------------------------------------------------------------------

VO_LINES = {
    'vo_title':         'Arizona Five Hundred! Yeah!',
    'vo_coin':          'Credit accepted! Ready to race!',
    'vo_select_mode':   'Select your mode!',
    'vo_select_course': 'Select your course!',
    'vo_select_car':    'Choose your car!',
    'vo_select_trans':  'Select transmission!',
    'vo_automatic':     'Automatic!',
    'vo_manual':        'Manual transmission!',
    'vo_get_ready':     'Get ready!',
    'vo_go':            'Green flag! Go, go, go!',
    'vo_final_lap':     'Final lap! Give it everything!',
    'vo_time_extended': 'Time extended! Keep pushing!',
    'vo_game_over':     'Game over!',
    'vo_time_over':     'Time over!',
    'vo_pit_in':        'Box, box! Pit lane!',
    'vo_pit_out':       'Go, go, go! Back on track!',
    'vo_eliminated':    'Eliminated!',
    'vo_winner':        'Checkered flag! You are the champion!',
    'vo_new_record':    'New track record! Incredible!',
    'vo_continue':      'Continue?',
    'vo_checkered':     'Checkered flag! Great race!',
    'vo_hurry':         'Hurry up! Step on it!',
    'vo_rolling':       'Gentlemen, start your engines! Rolling start!',
    'vo_position_up':   'What a pass!',
    'vo_slipstream':    'Slipstream!',
    'vo_rival':         'Watch out! Rival approaching!',
}


def render_vo(name, text):
    """Synthesize enthusiastic human-like arcade announcer voice via edge-tts + stadium PA DSP."""
    os.makedirs(TMP, exist_ok=True)
    raw_mp3 = os.path.join(TMP, f'{name}_tts.mp3')
    raw_wav = os.path.join(TMP, f'{name}_tts.wav')

    # Energetic American sports-announcer pacing & lifted pitch
    rate = '+16%' if name in ('vo_go', 'vo_pit_out', 'vo_pit_in', 'vo_hurry') else '+12%'
    pitch = '+6Hz' if name in ('vo_title', 'vo_go', 'vo_winner', 'vo_final_lap', 'vo_time_extended') else '+3Hz'
    if name in ('vo_game_over', 'vo_eliminated', 'vo_time_over'):
        rate, pitch = '+6%', '-2Hz'

    ok = False
    for voice_name in ('en-US-GuyNeural', 'en-US-AndrewNeural', 'en-US-ChristopherNeural'):
        try:
            subprocess.run(
                ['edge-tts', '--voice', voice_name, f'--rate={rate}', f'--pitch={pitch}',
                 '--volume=+10%', '--text', text, '--write-media', raw_mp3],
                check=True, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, timeout=25,
            )
            if os.path.exists(raw_mp3) and os.path.getsize(raw_mp3) > 800:
                subprocess.run(
                    ['ffmpeg', '-y', '-loglevel', 'error', '-i', raw_mp3,
                     '-ar', str(SR), '-ac', '1', raw_wav],
                    check=True,
                )
                ok = True
                break
        except Exception:
            continue

    if not ok:
        subprocess.run(
            ['espeak-ng', '-v', 'en-us+m3', '-p', '52', '-s', '175', '-a', '190', '-w', raw_wav, text],
            check=True, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL,
        )

    sr_in, data = wavfile.read(raw_wav)
    if data.ndim > 1:
        data = data.mean(axis=1)
    x = data.astype(np.float64) / (np.max(np.abs(data)) + 1e-9)
    if sr_in != SR:
        target_n = int(round(len(x) * (SR / float(sr_in))))
        x = signal.resample(x, target_n)

    # Trim dead leading/trailing silence cleanly
    nz = np.flatnonzero(np.abs(x) > 0.012)
    if len(nz):
        s0 = max(0, nz[0] - int(0.015 * SR))
        s1 = min(len(x), nz[-1] + int(0.05 * SR))
        x = x[s0:s1]

    # Add short tail for crisp stadium PA slapback
    x = np.concatenate([x, np.zeros(int(0.32 * SR))])

    # Broadcast arcade PA EQ: warm chest punch + crisp intelligible presence (no mud!)
    x = lfilt(x, butter('highpass', 85), peaking(155, 4.2, 1.0), peaking(460, -1.8, 1.1),
              peaking(3400, 4.8, 1.1), butter('lowpass', 9500, 3))
    # Punchy broadcast compressor
    env = lfilt(np.abs(x), butter('lowpass', 22))
    x = x / (0.22 + 1.35 * env)
    x = np.tanh(1.35 * x)

    # Subtle bright stadium slapback reverb (kept tight so voice stays crystal clear!)
    seed = sum(ord(c) * (i + 1) for i, c in enumerate(name))
    ir = make_ir(0.32, 0.24, np.random.default_rng(seed), lp=6400, predelay=0.014, stereo=False)
    wet = signal.fftconvolve(x, ir)[:len(x)]
    y = 0.88 * x + 0.16 * wet

    fi = min(int(0.004 * SR), len(y) // 4)
    fo = min(int(0.06 * SR), len(y) // 4)
    y[:fi] *= np.linspace(0, 1, fi)
    y[-fo:] *= np.linspace(1, 0, fo) ** 2
    return lfilt(y, butter('highpass', 75), butter('lowpass', 10500))


# ---------------------------------------------------------------------------
# Encoding, verification & orchestration
# ---------------------------------------------------------------------------

def normalize_and_check(x, target_dbfs, name):
    x = np.asarray(x, dtype=np.float64)
    if not np.isfinite(x).all():
        raise ValueError(f'{name}: contains NaN or Inf')
    peak = np.max(np.abs(x))
    if peak < 1e-9:
        raise ValueError(f'{name}: silent output')
    x = x * (db(target_dbfs) / peak)
    if np.max(np.abs(x)) > 1.0:
        raise ValueError(f'{name}: clipping detected')
    return x


def write_ogg(name, sig, target_dbfs, quality):
    sig = normalize_and_check(sig, target_dbfs, name)
    os.makedirs(TMP, exist_ok=True)
    os.makedirs(OUT, exist_ok=True)
    wav_path = os.path.join(TMP, f'{name}.wav')
    ogg_path = os.path.join(OUT, f'{name}.ogg')

    if sig.ndim == 2:
        # (2, N) -> (N, 2)
        pcm = np.clip(np.round(sig.T * 32767.0), -32768, 32767).astype(np.int16)
        channels = 2
    else:
        pcm = np.clip(np.round(sig * 32767.0), -32768, 32767).astype(np.int16)
        channels = 1

    wavfile.write(wav_path, SR, pcm)
    subprocess.run(
        ['ffmpeg', '-y', '-loglevel', 'error', '-i', wav_path,
         '-c:a', 'libvorbis', '-q:a', str(quality), '-ar', str(SR), '-ac', str(channels), ogg_path],
        check=True,
    )
    dur = (sig.shape[-1]) / float(SR)
    size = os.path.getsize(ogg_path)
    return name, dur, channels, size


def _run_task(task):
    kind, name, payload = task
    if kind == 'music':
        sig = render_song(payload)
        return write_ogg(name, sig, -1.0, 5)
    if kind == 'sfx':
        fn, stereo, loop, desc = SFX_SPECS[name]
        sig = fn()
        if stereo and sig.ndim == 1:
            sig = np.stack([sig, sig])
        return write_ogg(name, sig, -3.0, 4)
    if kind == 'vo':
        sig = render_vo(name, payload)
        return write_ogg(name, sig, -3.0, 4)
    raise ValueError(f'Unknown task kind: {kind}')


def probe_duration(path):
    res = subprocess.run(
        ['ffprobe', '-v', 'error', '-show_entries', 'format=duration:stream=channels,sample_rate',
         '-of', 'json', path],
        check=True, capture_output=True, text=True,
    )
    info = json.loads(res.stdout)
    dur = float(info['format']['duration'])
    st = info['streams'][0]
    return dur, int(st['channels']), int(st['sample_rate'])


def write_readme():
    lines = [
        '# THUNDERDRIVE 500 — Audio Assets',
        '',
        'All audio assets are procedurally synthesized offline by `tools/audio/gen_audio.py`',
        '(zero external samples) and encoded as OGG Vorbis at 44.1 kHz:',
        '- **Music & Jingles**: Stereo, normalized to `-1.0 dBFS`, Vorbis `-q:a 5`',
        '- **SFX & Announcer VO**: Mono (except stereo crowd tracks), normalized to `-3.0 dBFS`, Vorbis `-q:a 4`',
        '- **Looping assets**: Rendered circularly (events & filters wrap seamlessly with zero clicks/fades).',
        '',
    ]

    def add_table(title, rows):
        lines.append(f'## {title}')
        lines.append('')
        lines.append('| File | Duration | Channels | Loop | Size | Description |')
        lines.append('| --- | ---: | :---: | :---: | ---: | --- |')
        for fname, dur, ch, loop, sz, desc in rows:
            ch_s = 'Stereo' if ch == 2 else 'Mono'
            loop_s = 'Yes' if loop else 'No'
            lines.append(f'| `{fname}` | {dur:.2f}s | {ch_s} | {loop_s} | {sz / 1024:.1f} KB | {desc} |')
        lines.append('')

    music_rows, sfx_rows, vo_rows = [], [], []
    total_bytes = 0

    for s in SONGS:
        fname = f"{s['name']}.ogg"
        p = os.path.join(OUT, fname)
        if os.path.exists(p):
            dur, ch, _ = probe_duration(p)
            sz = os.path.getsize(p)
            total_bytes += sz
            music_rows.append((fname, dur, ch, s.get('loop', True), sz, s['desc']))

    for name, (_, _, loop, desc) in SFX_SPECS.items():
        fname = f'{name}.ogg'
        p = os.path.join(OUT, fname)
        if os.path.exists(p):
            dur, ch, _ = probe_duration(p)
            sz = os.path.getsize(p)
            total_bytes += sz
            sfx_rows.append((fname, dur, ch, loop, sz, desc))

    for name, text in VO_LINES.items():
        fname = f'{name}.ogg'
        p = os.path.join(OUT, fname)
        if os.path.exists(p):
            dur, ch, _ = probe_duration(p)
            sz = os.path.getsize(p)
            total_bytes += sz
            vo_rows.append((fname, dur, ch, False, sz, f'Announcer: "{text}"'))

    add_table('Music & Jingles', music_rows)
    add_table('Sound Effects (SFX)', sfx_rows)
    add_table('Announcer Voice Lines', vo_rows)

    total_files = len(music_rows) + len(sfx_rows) + len(vo_rows)
    lines.append(f'**Total**: {total_files} files, {total_bytes / (1024 * 1024):.2f} MB')
    lines.append('')

    readme_path = os.path.join(OUT, 'README.md')
    with open(readme_path, 'w', encoding='utf-8') as f:
        f.write('\n'.join(lines))
    return readme_path, total_files, total_bytes


def main():
    filters = sys.argv[1:]

    def match(name):
        return not filters or any(f in name for f in filters)

    tasks = []
    for s in SONGS:
        if match(s['name']):
            tasks.append(('music', s['name'], s))
    for name in SFX_SPECS:
        if match(name):
            tasks.append(('sfx', name, None))
    for name, text in VO_LINES.items():
        if match(name):
            tasks.append(('vo', name, text))

    if not tasks:
        print('No matching audio targets.')
        return

    print(f'Generating {len(tasks)} audio assets into {OUT} ...')
    os.makedirs(OUT, exist_ok=True)
    os.makedirs(TMP, exist_ok=True)

    workers = min(os.cpu_count() or 4, 8)
    with ProcessPoolExecutor(max_workers=workers) as ex:
        for name, dur, ch, size in ex.map(_run_task, tasks):
            ch_s = 'stereo' if ch == 2 else 'mono'
            print(f'  [ok] {name}.ogg ({dur:.2f}s, {ch_s}, {size / 1024:.1f} KB)')

    if os.path.exists(TMP):
        shutil.rmtree(TMP, ignore_errors=True)

    readme_path, total_files, total_bytes = write_readme()
    print(f'Done! Wrote {readme_path} ({total_files} files, {total_bytes / (1024 * 1024):.2f} MB total).')


if __name__ == '__main__':
    main()

