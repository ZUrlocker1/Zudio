#!/usr/bin/env python3
"""Fetch fan-transcribed MIDI for the Chill Cinema reference set.

Usage:
    python3 tools/fetch_cinema_midi.py                  # -> reference-midi/cinema (gitignored)
    python3 tools/fetch_cinema_midi.py <out-dir>
    python3 tools/fetch_cinema_midi.py --list           # show matches, download nothing
    python3 tools/fetch_cinema_midi.py --cool           # only the 1962-68 half
    python3 tools/fetch_cinema_midi.py --funk           # only the 1968-73 half
    python3 tools/fetch_cinema_midi.py --bond           # only the lesser-known Bond set

Then measure with the Soho tools, which are corpus-agnostic:
    python3 tools/soho_analyze.py reference-midi/cinema
    python3 tools/soho_tracks.py / soho_harmony.py / soho_sustained.py

WHAT THESE FILES ARE
Fan transcriptions of copyrighted film scores, held locally for private measurement. The
default output directory, reference-midi/, is gitignored on purpose: never commit, ship or copy them into
assets/. A measurement is only worth a rule if it holds across several files. Follows
tools/fetch_soho_midi.py; see docs/Chill-cinema-plan.md for the reference set.

MATCHING
Film themes are filed under the film far more often than the composer, so most targets match on
a distinctive title alone. Where the title is a common phrase ("The Look of Love", "Alfie",
"In the Heat of the Night") a second pattern for the composer or film is required too.
"""
import json, os, re, sys, time, urllib.parse, urllib.request

# (group, label, [queries], [regexes — ALL must match the normalised result name], keep)
TARGETS = [
    # ---- Cool: 1962-68, brushes, upright bass, pensive ----
    ("cool", "Barry - The Ipcress File",
     ["ipcress file", "ipcress", "john barry ipcress"], [r"ipcress"], 2),
    ("cool", "Barry - The Persuaders",
     ["persuaders theme", "the persuaders", "john barry persuaders"], [r"persuaders"], 2),
    ("cool", "Barry - The Quiller Memorandum",
     ["quiller memorandum", "wednesday's child john barry"], [r"quiller|wednesday s child"], 1),
    ("cool", "Elfers - Funeral in Berlin",
     ["funeral in berlin"], [r"funeral\s*in\s*berlin"], 2),
    ("cool", "Bennett - Billion Dollar Brain",
     ["billion dollar brain"], [r"billion\s*dollar\s*brain"], 2),
    ("cool", "Rollins - Alfie",
     ["sonny rollins alfie", "alfie theme", "alfie"], [r"alfie", r"rollins|theme|bacharach"], 2),
    ("cool", "Mancini - Peter Gunn",
     ["peter gunn", "peter gunn theme"], [r"peter\s*gunn"], 2),
    ("cool", "Schifrin - Mission Impossible",
     ["mission impossible theme", "mission impossible schifrin", "mission impossible"],
     [r"mission\s*impossible"], 2),
    ("cool", "Jones - Soul Bossa Nova",
     ["soul bossa nova", "quincy jones soul bossa"], [r"soul\s*bossa"], 2),
    ("cool", "Legrand - Thomas Crown Affair",
     ["thomas crown affair", "windmills of your mind", "his eyes her eyes"],
     [r"thomas\s*crown|windmills|his\s*eyes"], 2),
    ("cool", "Hagen - Harlem Nocturne",
     ["harlem nocturne"], [r"harlem\s*nocturne"], 2),
    ("cool", "Mancini - Charade",
     ["mancini charade", "charade theme", "charade"], [r"charade"], 1),
    ("cool", "Astley - Danger Man",
     ["danger man theme", "danger man", "high wire edwin astley"], [r"danger\s*man|high\s*wire"], 1),
    ("cool", "Johnson - The Avengers",
     ["avengers theme laurie johnson", "the avengers theme 1960s"],
     [r"avengers", r"johnson|theme|tv"], 1),

    # ---- Funk: 1968-73, sixteenths, electric bass, still minor ----
    ("funk", "Schifrin - Bullitt",
     ["bullitt", "bullitt theme", "lalo schifrin bullitt"], [r"bullitt"], 2),
    ("funk", "Budd - Get Carter",
     ["get carter", "get carter theme", "roy budd"], [r"get\s*carter|roy\s*budd"], 2),
    ("funk", "Budd - The Black Windmill",
     ["black windmill", "roy budd black windmill"], [r"black\s*windmill"], 1),
    ("funk", "Jones - Ironside",
     ["ironside theme", "ironside quincy jones", "ironside"], [r"ironside"], 2),
    ("funk", "Jones - In the Heat of the Night",
     ["in the heat of the night quincy jones", "in the heat of the night ray charles",
      "in the heat of the night"],
     [r"heat\s*of\s*the\s*night", r"quincy|charles|theme|ray"], 1),
    ("funk", "Jones - The Italian Job",
     ["italian job", "on days like these", "self preservation society"],
     [r"italian\s*job|days\s*like\s*these|self\s*preservation"], 1),
    ("funk", "Hayes - Shaft",
     ["theme from shaft", "isaac hayes shaft", "shaft"], [r"shaft", r"hayes|theme"], 2),
    ("funk", "Schifrin - Mannix",
     ["mannix theme", "mannix"], [r"mannix"], 1),     # 3/4: harmony and colour only

    # ---- Lesser-known Bond: Barry's quieter and lounge material ----
    ("bond", "Barry - Mr Kiss Kiss Bang Bang",
     ["mr kiss kiss bang bang", "kiss kiss bang bang"], [r"kiss\s*kiss\s*bang\s*bang"], 2),
    ("bond", "Bacharach - The Look of Love (Casino Royale)",
     ["look of love casino royale", "look of love bacharach", "dusty springfield look of love",
      "the look of love"],
     [r"look\s*of\s*love", r"casino|bacharach|springfield|dusty|royale"], 2),
    ("bond", "Bacharach - Casino Royale theme",
     ["casino royale 1967", "casino royale bacharach", "casino royale herb alpert"],
     [r"casino\s*royale", r"bacharach|alpert|1967|tijuana"], 1),
    ("bond", "Barry - From Russia with Love",
     ["from russia with love", "from russia with love instrumental"],
     [r"from\s*russia"], 2),
    ("bond", "Barry - On Her Majesty's Secret Service",
     ["on her majesty's secret service", "ohmss", "on her majestys secret service"],
     [r"majesty|ohmss"], 2),
    ("bond", "Barry - We Have All the Time in the World",
     ["we have all the time in the world", "all the time in the world armstrong"],
     [r"all\s*the\s*time\s*in\s*the\s*world"], 1),
    ("bond", "Barry - You Only Live Twice",
     ["you only live twice"], [r"only\s*live\s*twice"], 1),
    ("bond", "Barry - Diamonds Are Forever",
     ["diamonds are forever", "diamonds are forever bassey"], [r"diamonds\s*are\s*forever"], 1),
]

API  = "https://bitmidi.com/api/midi/search?q={}"
BASE = "https://bitmidi.com"
UA   = "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) Zudio-research/1.0"

# Names containing these are rarely the original arrangement. "live" is guarded so that
# "You Only Live Twice" survives.
REJECT = (r"remix", r"\bcover\b", r"tribute", r"karaoke", r"\blive\b(?!\s*twice)", r"medley",
          r"megamix", r"smooth\s*jazz", r"pan\s*flute", r"8\s*bit", r"ringtone", r"techno",
          r"trance", r"metal", r"dubstep", r"presents", r"darey",
          r"o\s*callaghan", r"\bdj\b")


def get(url, binary=False, tries=3):
    """bitmidi sometimes drops a download mid-stream (IncompleteRead), so retry briefly."""
    for attempt in range(tries):
        try:
            req = urllib.request.Request(url, headers={"User-Agent": UA})
            with urllib.request.urlopen(req, timeout=30) as r:
                body = r.read()
            if binary and not body and attempt < tries - 1:
                raise IOError("empty body")
            return body if binary else json.loads(body.decode("utf-8", "replace"))
        except Exception:
            if attempt == tries - 1:
                raise
            time.sleep(2.0 * (attempt + 1))


def search(query):
    """Returns [(name, absolute_download_url)] for one query string."""
    try:
        data = get(API.format(urllib.parse.quote(query)))
    except Exception as e:
        print(f"      search failed: {e}")
        return []
    results = (data.get("result") or {}).get("results") or []
    out = []
    for r in results:
        dl = r.get("downloadUrl") or ""
        if dl:
            out.append((r.get("name") or "untitled", dl if dl.startswith("http") else BASE + dl))
    return out


def norm(name):
    """Lowercase and flatten _ - . + ' into spaces so one pattern covers every naming style."""
    return re.sub(r"[_\-.+']+", " ", name.lower())


def safe_name(group, label, name):
    stem = "".join(c if c.isalnum() or c in " -_" else "_" for c in name)[:60].strip()
    lab = "".join(c if c.isalnum() or c in "-_" else "_" for c in label.replace(" ", "_"))
    return f"{group}__{lab}__{stem or 'file'}.mid"


def main():
    args = sys.argv[1:]
    list_only = "--list" in args
    groups = {g for g in ("cool", "funk", "bond") if f"--{g}" in args} or {"cool", "funk", "bond"}
    args = [a for a in args if not a.startswith("--")]
    repo = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
    out_dir = os.path.expanduser(args[0]) if args else os.path.join(repo, "reference-midi", "cinema")

    if list_only:
        print("Listing only, nothing will be downloaded.\n")
    else:
        os.makedirs(out_dir, exist_ok=True)
        print(f"Output: {out_dir}\n")

    grabbed, missing = 0, []
    for group, label, queries, require, keep in TARGETS:
        if group not in groups:
            continue
        print(f"  [{group}] {label}")
        pool, seen = [], set()
        for q in queries:
            for name, url in search(q):
                if url in seen:
                    continue
                low = norm(name)
                if any(re.search(rx, low) for rx in REJECT):
                    continue
                if not all(re.search(rx, low) for rx in require):
                    continue
                seen.add(url)
                pool.append((name, url))
            if len(pool) >= keep:
                break
            time.sleep(0.4)
        if not pool:
            print("      no confirmed match")
            missing.append(label)
            continue
        for name, url in pool[:keep]:
            if list_only:
                print(f"      {name}")
                continue
            dest = os.path.join(out_dir, safe_name(group, label, name))
            if os.path.exists(dest):
                print(f"      have: {os.path.basename(dest)}")
                continue
            try:
                blob = get(url, binary=True)
            except Exception as e:
                print(f"      FAILED {name}: {e}")
                continue
            if not blob.startswith(b"MThd"):
                print(f"      skipped {name}: not a MIDI file")
                continue
            with open(dest, "wb") as f:
                f.write(blob)
            grabbed += 1
            print(f"      saved: {os.path.basename(dest)} ({len(blob)/1024:.0f} KB)")
            time.sleep(1.0)
        time.sleep(0.5)

    if missing:
        print("\n  No match on bitmidi: " + ", ".join(missing))
        print("  Next sources: MidiShow, MuseScore (MIDI export), Ultimate Guitar Guitar Pro tabs.")
    if not list_only:
        print(f"\n  {grabbed} file(s) downloaded to {out_dir}")


if __name__ == "__main__":
    main()
