#!/usr/bin/env python3
"""Deeper measurement of the Chill Cinema slow noir set (docs/Chill-cinema-plan.md).

Usage (phrases split at 1 beat of rest):
    python3 tools/cinema_noir_measure.py                 # every slow noir file
    python3 tools/cinema_noir_measure.py --notes Charade # + raw per-bar notes for files matching

Builds on tools/cinema_analyze.py (same loader, role picker, key and chord matching) and adds,
per file:
  - LEAD PHRASES: split at 2 beats of silence; notes, length in beats, range, contour, start and
    end scale degree, where the longest note falls, rests between phrases
  - COMPING: per chordal channel, notes per onset (voicing size), spread, the interval stack
    above the lowest note, register, and the onset grid
  - BASS ACROSS CHANGES: the onset grid of each bar, and whether a repeated rhythm keeps its
    interval shape when the root moves (transposed ostinato) or re-voices
  - SECTIONS: runs of bars with the same set of sounding channels, and lead-present runs
  - INNER LINE: the chromatic descent over a held root (minor line cliche), read from notes

Meters other than 4/4 are measured on their own grid: steps per bar = beats per bar x 4.
"""
import glob, os, sys
from collections import Counter, defaultdict

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from cinema_analyze import load, bar_beats, channel_stats, pick_roles, key_of, chord_for, NAMES, DEG  # noqa: E402

DIR = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "reference-midi", "cinema")
SLOW = ["Persuaders", "Diamonds", "Harlem", "From_Russia", "Thunderball_piano", "charade",
        "Avengers", "We_Have_All"]
DEGN = {0: "1", 1: "b2", 2: "2", 3: "b3", 4: "3", 5: "4", 6: "b5", 7: "5", 8: "b6", 9: "6", 10: "b7", 11: "7"}
PHRASE_GAP = 1.0
# The role picker's lead is wrong in several of these files; these were read off the notes.
LEAD = {"Persuaders": 5, "charade": 0, "Avengers": 2, "Diamonds": 8, "From_Russia": 0, "We_Have_All": 3}


def contour(ps):
    if len(ps) < 3:
        return "short"
    hi = ps.index(max(ps)); lo = ps.index(min(ps)); n = len(ps) - 1
    d = ps[-1] - ps[0]
    if 0 < hi < n and max(ps) - max(ps[0], ps[-1]) >= 3:
        return "arch"
    if 0 < lo < n and min(ps[0], ps[-1]) - min(ps) >= 3:
        return "bowl"
    if d <= -3:
        return "falling"
    if d >= 3:
        return "rising"
    return "level"


def lead_phrases(notes, tonic, bb):
    ns = sorted(notes)
    phrases, cur = [], []
    for n in ns:
        if cur and n[0] - max(x[1] for x in cur) >= PHRASE_GAP:
            phrases.append(cur); cur = []
        cur.append(n)
    if cur:
        phrases.append(cur)
    out = []
    for i, ph in enumerate(phrases):
        ps = [x[2] for x in ph]
        durs = [x[1] - x[0] for x in ph]
        li = durs.index(max(durs))
        rest = (phrases[i + 1][0][0] - max(x[1] for x in ph)) if i + 1 < len(phrases) else None
        out.append(dict(n=len(ph), beats=round(max(x[1] for x in ph) - ph[0][0], 1), rng=max(ps) - min(ps),
                        shape=contour(ps), start=DEGN[(ps[0] - tonic) % 12], end=DEGN[(ps[-1] - tonic) % 12],
                        longpos=round(li / max(1, len(ph) - 1), 2), longest=round(max(durs), 1),
                        rest=None if rest is None else round(rest, 1), bar=int(ph[0][0] // bb) + 1))
    return out


def comping(notes, bb):
    on = defaultdict(list)
    for n in notes:
        on[round(n[0] * 4) / 4].append(n)
    sizes, spreads, stacks, grid, durs = Counter(), [], Counter(), Counter(), []
    for t, grp in on.items():
        ps = sorted({x[2] for x in grp})
        sizes[len(ps)] += 1
        grid[int(round((t % bb) * 4))] += 1
        durs.append(max(x[1] - x[0] for x in grp))
        if len(ps) >= 3:
            spreads.append(ps[-1] - ps[0])
            stacks[tuple(b - a for a, b in zip(ps, ps[1:]))] += 1
    return sizes, spreads, stacks, grid, durs, len(on)


def bar_root(bassn, k, bb):
    w = Counter()
    for s, e, p, *_ in bassn:
        ov = min(e, (k + 1) * bb) - max(s, k * bb)
        if ov > 0:
            w[p % 12] += ov
    return w.most_common(1)[0][0] if w else None


def bass_changes(bassn, bb, nbars):
    by = defaultdict(list)
    for n in bassn:
        by[int(n[0] // bb)].append(n)
    rows = []
    for k in range(nbars):
        ns = sorted(by.get(k, []))
        if not ns:
            rows.append(None); continue
        grid = tuple(int(round((n[0] - k * bb) * 4)) for n in ns)
        root = bar_root(bassn, k, bb)
        shape = tuple((n[2] - ns[0][2]) for n in ns)
        rows.append((grid, root, shape, ns[0][2]))
    trans = same = rev = 0
    for a, b in zip(rows, rows[1:]):
        if not a or not b or a[0] != b[0]:
            continue
        if a[1] == b[1]:
            same += 1
        elif a[2] == b[2]:
            trans += 1
        else:
            rev += 1
    grids = Counter(r[0] for r in rows if r)
    return rows, grids, same, trans, rev


def sections(st, nbars, bb, lead_ch):
    sig = []
    for k in range(nbars):
        a = frozenset(c for c, s in st.items()
                      if any(n[0] < (k + 1) * bb and n[1] > k * bb for n in s["notes"]))
        sig.append(a)
    runs = []
    for k, a in enumerate(sig):
        if runs and runs[-1][0] == a:
            runs[-1][1] += 1
        else:
            runs.append([a, 1, k + 1])
    merged = []  # fold one-bar blips into their neighbour
    for r in runs:
        if merged and r[1] == 1:
            merged[-1][1] += 1
        else:
            merged.append(r)
    lead = [lead_ch in a for a in sig] if lead_ch is not None else []
    lruns, cur = [], None
    for k, on in enumerate(lead):
        if cur and cur[0] == on:
            cur[1] += 1
        else:
            cur = [on, 1]; lruns.append(cur)
    return [(r[2], r[1], len(r[0])) for r in merged], [(("L" if a else "-"), b) for a, b in lruns]


def inner_line(notes, bassn, st, lead_ch, bass_ch, bb, nbars, tonic):
    """Bars where the bass root holds and an upper voice steps down by semitones from the root."""
    hits = []
    chordal = [n for n in notes if n[4] not in (9, lead_ch, bass_ch)]
    for k in range(nbars - 2):
        r = bar_root(bassn, k, bb)
        if r is None:
            continue
        span = [k]
        while span[-1] + 1 < nbars and bar_root(bassn, span[-1] + 1, bb) == r and len(span) < 8:
            span.append(span[-1] + 1)
        if len(span) < 3:
            continue
        line = []
        for j in span:
            pcs = Counter()
            for s, e, p, *_ in chordal:
                ov = min(e, (j + 1) * bb) - max(s, j * bb)
                if ov > 0:
                    pcs[(p - r) % 12] += ov
            top = [iv for iv in (0, 11, 10, 9, 8) if pcs[iv] > 0.25 * bb]
            line.append(top)
        seq = []
        want = [0, 11, 10, 9]
        for top in line:
            nxt = want[len(seq)] if len(seq) < 4 else None
            if nxt is not None and nxt in top and (nxt != 0 or not seq):
                seq.append(nxt)
        if len(seq) >= 3:
            hits.append((k + 1, NAMES[r], DEG[(r - tonic) % 12], [DEGN[x] for x in seq], len(span)))
    out, last = [], -9
    for h in hits:
        if h[0] - last > 2:
            out.append(h)
        last = h[0]
    return out


def dump_notes(notes, bb, nbars, limit=24):
    by = defaultdict(list)
    for n in notes:
        if n[4] != 9:
            by[int(n[0] // bb)].append(n)
    for k in range(min(nbars, limit)):
        row = defaultdict(list)
        for s, e, p, v, c, pr in sorted(by.get(k, [])):
            row[c].append(f"{NAMES[p % 12]}{p // 12 - 1}@{(s - k * bb):.2g}/{e - s:.2g}")
        print(f"    bar {k + 1:3d}: " + " | ".join(f"ch{c}: " + " ".join(v) for c, v in sorted(row.items())))


def report(path, show_notes):
    notes, bpm, ts, prog = load(path)
    bb = bar_beats(ts)
    nbars = int(max(n[1] for n in notes) // bb) + 1
    st = channel_stats(notes)
    bass_ch, lead_ch = pick_roles(st)
    base = os.path.basename(path)
    lead_ch = next((c for k, c in LEAD.items() if k.lower() in base.lower()), None if "Thunderball" in base else lead_ch)
    tonic, mode = key_of(notes)
    print("=" * 96)
    print(f"{os.path.basename(path)}\n  {round(bpm)} bpm {ts[0]}/{ts[1]}, {nbars} bars, {NAMES[tonic]} {mode}, "
          f"bass ch{bass_ch} (p{st[bass_ch]['prog']}), lead ch{lead_ch} (p{st[lead_ch]['prog'] if lead_ch is not None else '-'})")

    if lead_ch is not None:
        ph = lead_phrases(st[lead_ch]["notes"], tonic, bb)
        shapes = Counter(p["shape"] for p in ph)
        ends = Counter(p["end"] for p in ph)
        starts = Counter(p["start"] for p in ph)
        lp = sorted(p["n"] for p in ph); lb = sorted(p["beats"] for p in ph)
        rests = sorted(p["rest"] for p in ph if p["rest"] is not None)
        print(f"  LEAD: {len(ph)} phrases; notes/phrase median {lp[len(lp)//2]} (range {lp[0]}-{lp[-1]}); "
              f"beats median {lb[len(lb)//2]}; rest between median {rests[len(rests)//2] if rests else '-'} beats")
        print(f"    shapes {dict(shapes.most_common())}")
        print(f"    start degrees {dict(starts.most_common(5))}  end degrees {dict(ends.most_common(5))}")
        lps = [p["longpos"] for p in ph if p["n"] >= 3]
        if lps:
            late = sum(1 for x in lps if x >= 0.75) / len(lps)
            print(f"    longest note in the last quarter of the phrase: {late:.0%} of phrases of 3+ notes")
        print("    first phrases: " + "; ".join(f"b{p['bar']} {p['n']}n {p['beats']}bt {p['shape']} {p['start']}->{p['end']}"
                                               for p in ph[:8]))

    for c, s in sorted(st.items()):
        if c in (bass_ch, lead_ch) or s["n"] < 30 or s["mono"] > 0.85:
            continue
        sizes, spreads, stacks, grid, durs, nonsets = comping(s["notes"], bb)
        if sum(v for k, v in sizes.items() if k >= 3) < 0.25 * nonsets:
            continue
        spreads.sort(); durs.sort()
        top = ", ".join(f"{list(k)}x{v}" for k, v in stacks.most_common(3))
        g = ", ".join(f"{k}:{v}" for k, v in sorted(grid.items(), key=lambda x: -x[1])[:6])
        print(f"  COMP ch{c} p{s['prog']}: {nonsets} onsets ({nonsets / nbars:.1f}/bar), sizes {dict(sorted(sizes.items()))}, "
              f"spread median {spreads[len(spreads)//2] if spreads else '-'}, dur median {durs[len(durs)//2]:.2f} beats, "
              f"mean pitch {s['mean']:.0f}")
        print(f"    stacks {top}\n    onset steps {g}")

    if bass_ch is not None:
        rows, grids, same, trans, rev = bass_changes(st[bass_ch]["notes"], bb, nbars)
        filled = sum(1 for r in rows if r)
        print(f"  BASS: {filled} bars with notes; top grids " +
              "; ".join(f"{list(g)} x{n}" for g, n in grids.most_common(4)))
        print(f"    same rhythm next bar: same root {same}, root moved + shape kept {trans}, root moved + re-voiced {rev}")
        top = grids.most_common(1)[0][0] if grids else None
        shapes = Counter(r[2] for r in rows if r and r[0] == top)
        print("    shapes on the top grid: " + "; ".join(f"{list(k)} x{v}" for k, v in shapes.most_common(3)))

    secs, lruns = sections(st, nbars, bb, lead_ch)
    print("  SECTIONS (start bar, bars, channels): " + " ".join(f"{a}:{b}({c})" for a, b, c in secs))
    print("  LEAD runs: " + " ".join(f"{a}{b}" for a, b in lruns))

    if bass_ch is not None:
        il = inner_line(notes, st[bass_ch]["notes"], st, lead_ch, bass_ch, bb, nbars, tonic)
        print("  INNER LINE (bar, root, degree, steps, held bars): " +
              ("; ".join(f"b{a} {b} {c} {'-'.join(d)} ({e})" for a, b, c, d, e in il) or "none found"))
    if show_notes:
        dump_notes(notes, bb, nbars, limit=40)


def main():
    args = [a for a in sys.argv[1:] if not a.startswith("--")]
    want = None
    if "--notes" in sys.argv:
        want = sys.argv[sys.argv.index("--notes") + 1]
        args = [a for a in args if a != want]
    files = sorted(glob.glob(os.path.join(DIR, "*.mid")))
    files = [f for f in files if any(k.lower() in os.path.basename(f).lower() for k in SLOW)]
    for f in files:
        report(f, want is not None and want.lower() in os.path.basename(f).lower())


if __name__ == "__main__":
    main()
