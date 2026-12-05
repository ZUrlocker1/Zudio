#!/usr/bin/env python3
"""First-pass analysis of the Chill Cinema reference MIDI (reference-midi/cinema).

Usage:
    python3 tools/cinema_analyze.py                      # table + per-file report to stdout
    python3 tools/cinema_analyze.py --json out.json      # also dump the feature dicts
    python3 tools/cinema_analyze.py <dir-or-files...>

Per file it estimates: key, meter, tempo, the chord on every half bar (template match, bass
weighted), harmonic rhythm, minor-line-cliche chords, bass role (notes per bar, note length,
root/5th/b7 shares, how much one bar-pattern repeats), drum grid (kick, snare, hat/ride
subdivision, swing) and lead role (notes per bar, held-note share, chromatic share, silence).
These are rough heuristics on fan sequences, good for sorting styles and for seeing which
gestures recur, not for exact rule numbers. Corpus-agnostic like the Soho tools.
"""
import glob, json, math, os, sys
from collections import Counter, defaultdict
import mido

NAMES = ["C", "Db", "D", "Eb", "E", "F", "Gb", "G", "Ab", "A", "Bb", "B"]
DEG = {0: "I", 1: "bII", 2: "II", 3: "bIII", 4: "III", 5: "IV", 6: "#IV", 7: "V", 8: "bVI", 9: "VI", 10: "bVII", 11: "VII"}
TEMPL = {
    "": (0, 4, 7), "m": (0, 3, 7), "7": (0, 4, 7, 10), "m7": (0, 3, 7, 10), "maj7": (0, 4, 7, 11),
    "m(maj7)": (0, 3, 7, 11), "m6": (0, 3, 7, 9), "6": (0, 4, 7, 9), "dim": (0, 3, 6),
    "m7b5": (0, 3, 6, 10), "dim7": (0, 3, 6, 9), "sus4": (0, 5, 7), "7sus4": (0, 5, 7, 10),
    "aug": (0, 4, 8), "m9": (0, 2, 3, 7, 10), "9": (0, 2, 4, 7, 10), "7#9": (0, 3, 4, 7, 10),
    "5": (0, 7),
}
KS_MAJ = [6.35, 2.23, 3.48, 2.33, 4.38, 4.09, 2.52, 5.19, 2.39, 3.66, 2.29, 2.88]
KS_MIN = [6.33, 2.68, 3.52, 5.38, 2.60, 3.53, 2.54, 4.75, 3.98, 2.69, 3.34, 3.17]
KICK = {35, 36}; SNARE = {38, 40}; STICK = {37}; HAT = {42, 44}; OPEN = {46}; RIDE = {51, 53, 59}
CRASH = {49, 57}; PERC = set(range(56, 82)) - RIDE - CRASH - {56}


def load(path):
    m = mido.MidiFile(path, clip=True)
    ppq = m.ticks_per_beat
    bpm = ts = None
    notes = []          # (start_beat, end_beat, pitch, vel, ch, program)
    prog = {}
    for tr in m.tracks:
        t = 0; on = {}; cur = defaultdict(int)
        for x in tr:
            t += x.time
            if x.type == "set_tempo" and bpm is None:
                bpm = 60e6 / x.tempo
            elif x.type == "time_signature" and ts is None:
                ts = (x.numerator, x.denominator)
            elif x.type == "program_change":
                cur[x.channel] = x.program
                prog.setdefault(x.channel, x.program)
            elif x.type == "note_on" and x.velocity > 0:
                on.setdefault((x.channel, x.note), []).append((t, x.velocity, cur[x.channel]))
            elif x.type in ("note_off", "note_on"):
                k = (x.channel, x.note)
                if on.get(k):
                    s, v, p = on[k].pop(0)
                    notes.append((s / ppq, max(t, s + 1) / ppq, x.note, v, x.channel, p))
    return notes, bpm or 120, ts or (4, 4), prog


def bar_beats(ts):
    return ts[0] * 4.0 / ts[1]


def channel_stats(notes):
    ch = defaultdict(list)
    for n in notes:
        if n[4] != 9:
            ch[n[4]].append(n)
    out = {}
    for c, ns in ch.items():
        ns.sort()
        mono = 0
        for a, b in zip(ns, ns[1:]):
            if b[0] >= a[1] - 0.05:
                mono += 1
        out[c] = dict(n=len(ns), mean=sum(x[2] for x in ns) / len(ns), mono=mono / max(1, len(ns) - 1),
                      prog=ns[0][5], notes=ns)
    return out


def pick_roles(stats):
    bass = lead = None
    cands = [(c, s) for c, s in stats.items() if s["n"] >= 8]
    b = [x for x in cands if 32 <= x[1]["prog"] <= 39 or x[1]["mean"] < 50]
    if b:
        bass = max(b, key=lambda x: (x[1]["mono"] > 0.6, x[1]["n"]))[0]
    elif cands:
        bass = min(cands, key=lambda x: x[1]["mean"])[0]
    l = [x for x in cands if x[0] != bass and x[1]["mean"] >= 60 and x[1]["mono"] > 0.7]
    if l:
        # the most melodic channel: many notes but not a constant arpeggio; prefer wind/brass/lead voices
        def score(x):
            p = x[1]["prog"]
            solo = 1.0 if (56 <= p <= 79 or 8 <= p <= 15 or p in (6, 7, 24, 25, 26, 27, 28)) else 0.6
            return solo * x[1]["n"]
        lead = max(l, key=score)[0]
    return bass, lead


def key_of(notes):
    h = [0.0] * 12
    for s, e, p, v, c, pr in notes:
        if c != 9:
            h[p % 12] += (e - s) * v / 127
    best = None
    for tonic in range(12):
        for mode, prof in (("major", KS_MAJ), ("minor", KS_MIN)):
            r = [prof[(i - tonic) % 12] for i in range(12)]
            ma, mb = sum(h) / 12, sum(r) / 12
            num = sum((h[i] - ma) * (r[i] - mb) for i in range(12))
            den = math.sqrt(sum((x - ma) ** 2 for x in h) * sum((x - mb) ** 2 for x in r)) or 1
            sc = num / den
            if best is None or sc > best[0]:
                best = (sc, tonic, mode)
    return best[1], best[2]


def chord_for(w, bass_pc):
    tot = sum(w) or 1
    best = None
    for root in range(12):
        for q, t in TEMPL.items():
            pcs = {(root + i) % 12 for i in t}
            cov = sum(w[p] for p in pcs) / tot
            miss = sum(1 for p in pcs if w[p] < 0.07 * tot)
            sc = cov - 0.16 * miss - 0.015 * len(t)
            if bass_pc is not None and root == bass_pc:
                sc += 0.12
            if q == "5":
                sc -= 0.1
            if best is None or sc > best[0]:
                best = (sc, root, q)
    return best[1], best[2]


def analyse(path):
    notes, bpm, ts, prog = load(path)
    if not notes:
        return None
    bb = bar_beats(ts)
    end = max(n[1] for n in notes)
    nbars = max(1, int(end // bb) + 1)
    st = channel_stats(notes)
    bass_ch, lead_ch = pick_roles(st)
    tonic, mode = key_of(notes)
    f = dict(file=os.path.basename(path), bpm=round(bpm), ts=f"{ts[0]}/{ts[1]}", bars=nbars, key=f"{NAMES[tonic]} {mode}")

    # ---- chords per half bar
    half = bb            # one chord window per bar; the lead is left out so passing notes do not churn
    win = int(end // half) + 1
    wts = [[0.0] * 12 for _ in range(win)]
    bw = [[0.0] * 12 for _ in range(win)]
    for s, e, p, v, c, pr in notes:
        if c == 9 or (c == lead_ch and len(st) > 2):
            continue
        k0, k1 = int(s // half), int((e - 1e-6) // half)
        for k in range(k0, min(k1, win - 1) + 1):
            ov = min(e, (k + 1) * half) - max(s, k * half)
            if ov <= 0:
                continue
            wgt = ov * v / 127 * (1.4 if c == bass_ch else 1.0)
            wts[k][p % 12] += wgt
            if c == bass_ch:
                bw[k][p % 12] += ov
    chords = []
    for k in range(win):
        if sum(wts[k]) < 0.05:
            chords.append(None); continue
        bp = max(range(12), key=lambda i: bw[k][i]) if sum(bw[k]) > 0 else None
        chords.append(chord_for(wts[k], bp))
    # smooth: a window equal to neighbours on both sides is kept; compress to runs
    runs = []
    for c in chords:
        if c is None:
            continue
        if runs and runs[-1][0] == c:
            runs[-1][1] += 1
        else:
            runs.append([c, 1])
    # drop one-window blips between identical chords
    clean = []
    for i, (c, n) in enumerate(runs):
        if n == 1 and 0 < i < len(runs) - 1 and runs[i - 1][0] == runs[i + 1][0]:
            clean[-1][1] += 1
            continue
        if clean and clean[-1][0] == c:
            clean[-1][1] += n
        else:
            clean.append([c, n])
    runs = clean
    label = lambda c: NAMES[c[0]] + c[1]
    rn = lambda c: DEG[(c[0] - tonic) % 12] + c[1]
    f["chord_runs"] = [(label(c), n) for c, n in runs]          # (chord, bars)
    f["roman_runs"] = [(rn(c), n) for c, n in runs]
    f["distinct_chords"] = len({c for c, _ in runs})
    f["bars_per_chord"] = round(sum(n for _, n in runs) / max(1, len(runs)), 2)
    qs = Counter()
    for c, n in runs:
        qs[c[1] or "maj"] += n
    tot = sum(qs.values()) or 1
    f["quality_share"] = {q: round(v / tot, 2) for q, v in qs.most_common(7)}
    # minor-line cliche: same root, quality m -> m(maj7) -> m7 -> m6 (any adjacent pair), or bass pedal with changing top
    cl = 0
    for (a, _), (b, _) in zip(runs, runs[1:]):
        if a[0] == b[0] and {a[1], b[1]} <= {"m", "m(maj7)", "m7", "m6", "m9"} and a[1] != b[1]:
            cl += 1
    f["cliche_steps"] = cl
    f["mmaj7_share"] = round(qs.get("m(maj7)", 0) / tot, 3)
    f["dom_ext_share"] = round((qs.get("7", 0) + qs.get("9", 0) + qs.get("7#9", 0)) / tot, 2)
    # roman transitions
    trans = Counter()
    for (a, _), (b, _) in zip(runs, runs[1:]):
        if a != b:
            trans[(DEG[(a[0] - tonic) % 12] + a[1]) + ">" + (DEG[(b[0] - tonic) % 12] + b[1])] += 1
    f["top_transitions"] = trans.most_common(5)

    # ---- bass
    if bass_ch is not None:
        bn = sorted(st[bass_ch]["notes"])
        per = len(bn) / nbars
        durs = []
        for a, b in zip(bn, bn[1:]):
            ioi = b[0] - a[0]
            if ioi > 0.05:
                durs.append(min(1.0, (a[1] - a[0]) / ioi))
        steps = int(round(bb * 4))
        pos = Counter()
        pat = defaultdict(list)
        ints = Counter()
        chord_at = lambda beat: chords[min(len(chords) - 1, int(beat // half))]
        for s, e, p, v, c, pr in bn:
            bar = int(s // bb)
            sp = int(round((s - bar * bb) * 4)) % steps
            pos[sp] += 1
            ch = chord_at(s)
            if ch:
                iv = (p - ch[0]) % 12
                ints[{0: "root", 7: "5th", 10: "b7", 11: "maj7", 3: "b3", 4: "3rd", 5: "4th", 2: "9th/2nd"}.get(iv, "other")] += 1
                pat[bar].append((sp, iv))
        patc = Counter(tuple(v) for v in pat.values() if v)
        top = patc.most_common(1)[0] if patc else (None, 0)
        f["bass"] = dict(prog=st[bass_ch]["prog"], per_bar=round(per, 1), legato=round(sum(durs) / len(durs), 2) if durs else None,
                         on_beat1=round(pos[0] / max(1, len(bn)), 2), offgrid8=round(sum(v for k, v in pos.items() if k % 2) / max(1, len(bn)), 2),
                         intervals={k: round(v / max(1, sum(ints.values())), 2) for k, v in ints.most_common(5)},
                         ostinato=round(top[1] / max(1, len(pat)), 2), reg=round(st[bass_ch]["mean"]),
                         top_pattern=[(a, b) for a, b in (top[0] or ())][:10])
    # ---- drums
    dn = [n for n in notes if n[4] == 9]
    if dn:
        steps = int(round(bb * 4))
        g = defaultdict(lambda: [0] * steps)
        cnt = Counter()
        swing = []
        for s, e, p, v, c, pr in dn:
            bar = int(s // bb)
            sp = int(round((s - bar * bb) * 4)) % steps
            v_ = "kick" if p in KICK else "snare" if p in SNARE else "stick" if p in STICK else "hat" if p in HAT | OPEN else "ride" if p in RIDE else "crash" if p in CRASH else "perc" if p in PERC else "tom" if p in range(41, 51) else "other"
            g[v_][sp] += 1; cnt[v_] += 1
            if v_ in ("hat", "ride"):
                frac = (s % 1.0)
                if 0.4 < frac < 0.9:
                    swing.append(frac)
        nb = nbars
        d = {k: round(v / nb, 1) for k, v in cnt.most_common()}
        hat16 = sum(1 for k in ("hat", "ride") for i, v in enumerate(g[k]) if i % 2 == 1 and i % 4 != 2 and v)  # odd 16ths used
        grid = {k: "".join(str(min(9, round(x / nb * 4))) if x else "." for x in g[k]) for k in ("kick", "snare", "hat", "ride") if sum(g[k])}
        f["drums"] = dict(per_bar=d, grid=grid, sixteenths=hat16 >= 3, swing=round(sum(swing) / len(swing), 2) if len(swing) > 8 else None,
                          dens=round(len(dn) / nb, 1))
    # ---- lead
    if lead_ch is not None:
        ln = sorted(st[lead_ch]["notes"])
        durs = [e - s for s, e, *_ in ln]
        cov = sum(durs)
        iv = [abs(b[2] - a[2]) for a, b in zip(ln, ln[1:])]
        bars_with = len({int(s // bb) for s, *_ in ln})
        f["lead"] = dict(prog=st[lead_ch]["prog"], per_bar=round(len(ln) / nbars, 1), med_dur=round(sorted(durs)[len(durs) // 2], 2),
                         held=round(sum(1 for d in durs if d >= 1.0) / len(durs), 2), semis=round(sum(1 for i in iv if i == 1) / max(1, len(iv)), 2),
                         steps=round(sum(1 for i in iv if i <= 2) / max(1, len(iv)), 2), silent=round(1 - bars_with / nbars, 2),
                         reg=round(st[lead_ch]["mean"]), cover=round(cov / end, 2))
    # ---- texture
    tex = Counter()
    for c, s in st.items():
        if c in (bass_ch, lead_ch):
            continue
        p = s["prog"]
        fam = ("strings" if 40 <= p <= 51 else "brass" if 56 <= p <= 63 else "reeds" if 64 <= p <= 71 else "winds" if 72 <= p <= 79 else
               "keys" if p < 8 else "mallets" if 8 <= p <= 15 else "organ" if 16 <= p <= 23 else "guitar" if 24 <= p <= 31 else "pad" if 88 <= p <= 95 else "other")
        tex[fam] += s["n"]
    f["texture"] = dict(tex.most_common(4))
    f["prog_names"] = sorted({p for p in prog.values()})
    return f


def main():
    args = [a for a in sys.argv[1:] if not a.startswith("--")]
    jpath = None
    if "--json" in sys.argv:
        i = sys.argv.index("--json"); jpath = sys.argv[i + 1]; args = [a for a in args if a != jpath]
    root = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "reference-midi", "cinema")
    files = []
    for a in (args or [root]):
        files += sorted(glob.glob(os.path.join(a, "*.mid"))) if os.path.isdir(a) else [a]
    res = []
    for p in files:
        try:
            r = analyse(p)
        except Exception as e:
            print("ERR", os.path.basename(p), e); continue
        if r:
            res.append(r)
    if jpath:
        json.dump(res, open(jpath, "w"), indent=1, default=str)
    for r in res:
        print("=" * 100)
        print(f"{r['file']}\n  {r['bpm']} bpm  {r['ts']}  {r['bars']} bars  {r['key']}")
        print(f"  chords: {r['distinct_chords']} distinct, {r['bars_per_chord']} bars/chord, quality {r['quality_share']}, cliche {r['cliche_steps']}, m(maj7) {r['mmaj7_share']}")
        print("  progression: " + " ".join(f"{c}x{n:g}" for c, n in r["roman_runs"][:26]))
        print(f"  transitions: {r['top_transitions']}")
        if "bass" in r: print("  bass:", r["bass"])
        if "drums" in r: print("  drums:", r["drums"])
        if "lead" in r: print("  lead:", r["lead"])
        print("  texture:", r["texture"])


if __name__ == "__main__":
    main()
