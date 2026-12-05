# Chill Cinema — Design & Implementation

Status: **proposal, nothing built.** Written 2026-12-03, for a release after 3.5.

Chill Cinema would be the fourth Chill presentation, after base Chill, Chill Blues and Chill
Soho. Where Soho is British sophisticated pop of the early 80s, Chill Cinema is the **jazz spy
and crime score of the 1960s and early 1970s**: John Barry's London scores, Lalo Schifrin's and
Quincy Jones's Hollywood ones, Henry Mancini's crime jazz, and the funkier turn the genre
took around 1970 with Roy Budd and Isaac Hayes. The target is the slow, pensive end of that
music, the scene under the main title before anyone is chased, with a funkier variant for the
early 70s. As with Soho, its rules are to be measured from MIDI transcriptions rather than
written from description.

---

## Naming

**Chill Cinema.** It names the medium rather than a franchise. "Spy" is too narrow, since half
the reference set is crime and heist scoring, and it invites parody. "Noir" is already a Motorik
substyle. Alternatives considered: Chill Dossier, Chill Agent. Rules follow the album-named
convention, each named for the score it was measured from and spread across several scores so
no single film dominates.

---

## Musical identity

### Reference artists and songs

Tempos marked "approx" are from memory; the corpus measurement replaces them.

- **John Barry** — *The Ipcress File* main title (1965). The model for the whole substyle: a slow
  minor theme on cimbalom over brushes and bass, with a jazz arrangement adding vibraphone
  counterpoint. Monothematic, so it shows how one theme is varied for a whole film. Approx 80–90
- **John Barry** — *The Persuaders!* theme (1971). Cimbalom and early Moog over strings, slow and
  melancholy. How to add a synth colour without leaving the period
- **John Barry** — *The Quiller Memorandum* (1966), main theme and "Wednesday's Child". The
  saddest end of Barry: long string lines and vibraphone
- **Lesser-known Bond** — Barry's quieter material rather than the main theme: *Mr. Kiss Kiss
  Bang Bang* (the original *Thunderball* theme, a lounge piece), the *From Russia with Love* and
  *On Her Majesty's Secret Service* instrumentals, *We Have All the Time in the World*, and the
  *Diamonds Are Forever* lounge cues ("Bond Smells a Rat", "Tiffany Case"). 
- **Henry Mancini** — *Peter Gunn* (1958). Early and not pensive, but the bass ostinato every
  later spy score descends from. Bass only
- **Lalo Schifrin** — *Mission: Impossible*, "The Plot" (1967). The cool 4/4 companion to the 5/4
  main theme, a vamp with flute and bass
- **Lalo Schifrin** — *Bullitt* main title (1968). Alto flute and guitar "over a counter staccato
  bass line with funky horn bursts". The bridge between the two grooves
- **Quincy Jones** — *Soul Bossa Nova* (1962). Flute, bossa groove, big-band stabs
- **Quincy Jones** — *Ironside* (1967) and *In the Heat of the Night* (1967). Big-band funk stabs;
  the slow bluesy floor of the funk half
- **Roy Budd** — *Get Carter* theme (1971). Double-bass ostinato, tabla, harpsichord and electric
  piano, hypnotic and minor. The best pensive-funky record in the set
- **Isaac Hayes** — *Theme from Shaft* (1971). Sixteenth hi-hat, wah guitar, flute and horns. Drum
  and guitar feel only; too busy to copy whole
- **Earle Hagen** — *Harlem Nocturne* (1939; the private-eye TV theme). Older than the period
  but the standard noir sax ballad and widely transcribed. Lead 1 phrasing for the slowest songs
- **Henry Mancini** — *Charade* (1963). Harp, strings and a light Latin lilt
- **Lalo Schifrin** — *Mannix* (1968). Big-band jazz waltz; harmony and horn colour only, since
  its 3/4 meter is not used

### What defines the sound

- **The minor line cliché.** A minor chord held while one inner voice falls a semitone at a
  time: root, major 7th, minor 7th, 6th (`Im – Im(maj7) – Im7 – Im6`), and its rising twin
  (5th, sharp 5th, 6th, sharp 5th). The most recognisable harmonic gesture in the genre. Barry
  also uses the minor-major seventh as a resting chord, a dissonance that never resolves
- **Static harmony under a bass ostinato.** Barry's cues sit on one chord for a whole scene. The
  ostinato is the engine: *Peter Gunn*, *Get Carter*, *Bullitt* and *Mission: Impossible* are
  all one- or two-bar loops on one chord, which suits Zudio's loop-based design
- **Colour instruments.** Flute and alto flute, vibraphone, harpsichord, cimbalom, muted trumpet,
  breathy tenor sax, clean guitar with spring reverb. Strings as beds and tremolo swells, never
  busy lines
- **Brass as punctuation.** Short low-brass and horn stabs, often on an offbeat, on a chord with a
  major 7th or sharp 9th in it
- **Chromatic, stealthy melody.** Short notes creeping by semitone, then a long note landing on a
  tension tone: 9th, 11th or flat 5th. Barry's lines are slow and sad rather than sneaky
- **Sixties stereo.** Instruments panned hard left and right, a big plate or chamber reverb on
  everything but the bass. Cheap in Zudio, and half of what makes a recording sound like 1966

### Funk is a turn in the genre, not a separate style

The reference set splits by date. The 1962–1968 scores are brushes, upright bass and swing or
straight eighths; from 1968 (*Bullitt*) the same minor vamps move onto hi-hat sixteenths,
electric bass and wah guitar. What holds both halves together is the minor vamp, the ostinato,
the colour instruments and the stabs, not the drums. So the substyle is split into a **Cool
half and a Funk half**, the way Soho splits into Latin and Soul. Bossa is a colour inside Cool
(Quincy Jones, Mancini's *Charade*), borrowed from Soho rather than rebuilt.

---

## Evidence base

Partly collected: 13 files so far, split Cool, Funk and Bond, to be measured with the Soho
tools unchanged: `tools/soho_analyze.py` per channel, `tools/soho_tracks.py` per named track (needed
for Guitar Pro exports), `tools/soho_harmony.py` for chord cycles and `tools/soho_sustained.py` for
held-note phrases. They are corpus-agnostic despite the names. Fan transcriptions of copyrighted
scores go to `reference-midi/cinema` in the repo, which is gitignored, and are never committed or shipped.

### Downloaded from BitMidi (2026-12-03)

`tools/fetch_cinema_midi.py` searched BitMidi for 30 targets in three groups (cool, funk, bond)
and saved 13 files. Tempo, length and parts as the files report them:

- *The Persuaders!* — 104 BPM, 2.8 min, 11 parts: harpsichord, shakuhachi (standing in for the
  cimbalom), fretless bass, clean guitar, piano, drums
- *Harlem Nocturne* — 85 BPM, 3.1 min, 9 parts: a full sax section, trumpets, trombone,
  acoustic bass, drums
- *Windmills of Your Mind* (*Thomas Crown*) — 58 BPM, 3.5 min: nylon guitar, strings, piano,
  acoustic bass. Removed from the set 2026-12-03 (too sappy, not spy-like)
- *Charade* — 120 BPM, 1.9 min: harp, music box, piano, strings, acoustic bass, drums
- *Peter Gunn* — 118 BPM, 2.1 min, 13-part big band. Two files with identical parts and note
  counts, probably one arrangement; measure only one
- *Ironside* — 122 BPM, 1.2 min: xylophone, brass, French horn, finger bass, drums
- *Theme from Shaft* — 117 BPM, 3.4 min, 14 parts: clavinet, fretless bass, flutes, strings,
  trombones, muted guitar, drums
- *Mannix* — 3.8 min, 16-part big band; reports 207 BPM, the waltz written fast
- *On Her Majesty's Secret Service* — two files: a 7-part arrangement at 100 BPM and a two-hand
  piano reduction at 120
- *We Have All the Time in the World* — 88 BPM, 3.3 min: flute, trumpet, strings, guitars,
  finger bass, drums


### Added 2026-12-03: the Bond fallback

A second BitMidi pass for the Bond material found the two period Barry themes and nothing else

- *James Bond Theme* (1962) — 146 BPM, 2.1 min, 12 parts: acoustic bass, vibraphone, clean guitar,
  alto sax, trombones, muted guitar, drums. The twangy minor-major-seventh line over a bass
  ostinato; fast, so bass and harmony only
- *James Bond 007* — a second arrangement, 143 BPM, 1.9 min, 16 parts, with trumpet, sax and strings
- *Goldfinger* — two files, 115 and 120 BPM; the first has piano, bass, guitar, strings, timpani and
  drums. The minor-major-seventh colour and the brass stab placement

None is a slow pensive cue, so they inform the stabs, the minor-major seventh and the bass
ostinato rather than Lead 1. Zack reviewed them and they are good.

### Added 2026-12-03: generic 60s spy and crime jazz

Ipcress, Quiller and *Our Man Flint* could not be found as band or orchestra MIDI anywhere
searched; fingerstyle and solo piano versions are no use. A wider BitMidi sweep of about 75
period TV, film and cool-jazz titles turned up 20 files, of which six are kept with an `extra__`
prefix:

- *The Avengers* — 70 BPM, 0.9 min: harpsichord, brass, strings, harp, alto sax. The closest thing
  to a British spy cue in the set
- *Dragnet* — 60 BPM in 2/4: brass, French horn, timpani, tremolo strings. Stabs only
- *Moanin'* (Bobby Timmons, 1958) — two arrangements at 122 and 132 BPM, hard-bop sextet: minor
  call and response, for Lead 1 against Lead 2
- *Night Train* — 104 BPM, a 15-part big band. Brass section voicing and riffs
- *Caravan* (Miles Davis combo) — 180 BPM: muted trumpet, tenor, vibes. Exotic minor colour

Rejected: *Walk on the Wild Side* (all three were Lou Reed), the 1989 *Batman* score, a thin
three-part Hefti *Batman*, *The Fugitive* (a guitar pop song), a rock *spy.mid*, and a
piano-only *Cool Jazz*. Not on BitMidi at all: *The Man from U.N.C.L.E.*, *Experiment in Terror*,
*Midnight Cowboy*, *A Shot in the Dark*, *Hawaii Five-O*, *The Untouchables*, *Get Smart*,
*I Spy*, *Johnny Staccato*, *Mission: Impossible*.

### Added 2026-12-03: Lakh MIDI clean set

Zack downloaded the Lakh MIDI "clean" set (17,259 files under 2,199 artist folders, from
`hog.ee.columbia.edu/craffel/lmd/clean_midi.tar.gz`) to `~/Downloads/clean_midi`. It has no spy
scores: no Barry spy material (only *Dances with Wolves*), no Schifrin, no Goldsmith, and the
Mancini folder is *Moon River* and the like. It does hold 60s jazz in the right mood, played by a
band, and nine files were copied in with a `lakh__` prefix:

- *Caravan* (Ellington) — full big band with four muted trumpets, 135 BPM. Brass voicing and
  exotic minor colour
- *So What* (Miles Davis, 1959) — modal, two chords for the whole tune; the static-harmony model
  and the bass call
- *Stolen Moments* (Oliver Nelson, 1961) — slow minor, brooding; the horn lines are filed as
  piano channels, so use the notes rather than the parts
- *Green Onions* (Booker T., 1962) — minor organ vamp with brass and guitars; the bridge between
  Cool and Funk
- *Comin' Home Baby* (Herbie Mann, 1962) — flute over a minor bass groove; the flute is filed as
  pan flute
- *Wade in the Water* (Ramsey Lewis, 1966) — minor soul-jazz with trombones
- *Shaft* — a second arrangement (flutes, oboe, strings, trombones, Rhodes, clavinet) to check the
  first against
- *Love Theme* (Love Unlimited Orchestra, 1973) — strings, flute, French horn and wah guitar, the
  early-70s string-funk sound for the Funk half
- *Alfie* (Bacharach) — the vocal version with vibes, Rhodes, French horn and tenor. Pensive,
  weaker evidence

Passed over: *All Blues* (3/4), *Take Five* (5/4), Ellington and Basie standards, the Ventures'
surf records, *Chameleon* (too sparse a file), *Streetlife* (1979) and *Pick Up the Pieces*.

### Added 2026-12-03: Lakh full set, searched by embedded text

Zack downloaded the full Lakh set (178,561 files, hash-named, in 16 folders under
`~/Downloads/lmd_full`). The filenames mean nothing, so every file's embedded text (track names,
title, copyright and sequencer credit) was scanned for about 120 spy, crime and composer
keywords: 423 files matched. **There is no Ipcress, Quiller, Our Man Flint, Bullitt or Get Carter
in the set**, and no Funeral in Berlin or Billion Dollar Brain. Everything else on the list
exists, mostly from 1995-2001 sequencers (Gary Rogers, Blue Max, Neil Strawbridge, Don Carroll),
and the 90s TV and film work is well arranged for band. Twenty-six were kept with an `lmd__`
prefix, grouped by what they give the measurement:

- **Barry, the real thing** — *Thunderball* (two: piano, trombone, horn, trumpet at 105 BPM, and a
  rock-organ and guitar sequence at 120), *From Russia with Love* (two: trumpet, acoustic bass,
  jazz guitar, vibes, strings at 100 BPM, in E minor, and a vibes, clarinet, horn, Rhodes
  arrangement), *Midnight Cowboy* (85 BPM, Rhodes, steel guitar, strings), *Diamonds Are Forever*
  (93 BPM, muted trumpet, horn, harp, Rhodes, strings: the lounge-spy sound)
- **James Bond Theme, band versions** — Blue Max 14-part big band at 127 BPM, Gary Rogers
  sequence with vibes and sax at 130, a Legat arrangement at 130
- **Schifrin, Mission: Impossible** — a 5/4 main theme with strings, flute, trombone, brass and
  bongos; a second 5/4 band version; and a 4/4 flute, bass and brass sequence. Bass and harmony
  only, since 5/4 is not used
- **British spy** — *The Avengers* (Laurie Johnson; 14 parts with harpsichord, vibes, harp, horn,
  tremolo strings, timpani, gunshot). The best period-British file in the set
- **American 60s and 70s TV** — *Get Smart* (Szathmary, brass, tenor, Rhodes, strings), *Hawaii
  Five-O* (clean guitar, brass, horn, flute), *The Streets of San Francisco* (clavinet, brass,
  horn, 115 BPM: the Funk half), *Peter Gunn* (two more, brass and piccolo over bass)
- **Band jazz** — Hefti's *Cute* (Blue Max, 15-part Basie band) and *The Odd Couple* (121 BPM
  big band), *Li'l Darlin'* (Basie, 70 BPM, a real slow ballad), Nelson Riddle's salute (97 BPM,
  muted trumpet, vibes, strings), a second *Harlem Nocturne* (70 BPM, Rhodes, strings, muted
  trumpets), two *Alfie* band versions (80 BPM, tenor, vibes, strings) and a *Casino Royale*
  (trumpet, trombone, horn, strings)

Rejected: rock and pop covers, karaoke files, a French chanson mislabelled as Bond, the Orbital
*Mission Impossible*, the a-ha *Living Daylights*, game-music Bond and the U2 version of the
*Mission: Impossible* theme.

**Gap that remains:** no film cue from the Harry Palmer set and no slow Barry string-and-cimbalom
cue, so Lead 1 for the pensive Cool songs rests on *Harlem Nocturne*, *Li'l Darlin'*, *Midnight
Cowboy*, *From Russia with Love*, *Alfie* and *The Persuaders!*.

### Sources found but not downloaded

- **On this Mac**, `~/Documents/Guitar Pro Tabs/`: *Peter Gunn* in four versions (Duane Eddy
  `.gpx` twice, ELP and Blues Brothers `.gp4`). `tools/gp_dump.py` reads only GP7 `.gp` files;
  open each in Guitar Pro and use File → Export → MIDI
- **MidiShow** (midishow.com, user uploads): *Soul Bossa Nova* (18 parts), a second *Harlem
  Nocturne* (16 parts) and several *James Bond Theme* files. Quality and terms unchecked; downloads may need an account
- **University of Michigan misc MIDI page**: a *Mission Impossible* theme, probably the 5/4 main
  title, so bass and harmony only
- **Gunbarrel MIDI Project** (ajb007.co.uk forum): short sequences for *From Russia with Love*,
  *Goldfinger*, *Thunderball* and *You Only Live Twice*, carrying Barry's orchestration
- **Paid fallbacks**: Geerdes pro MIDI of *Soul Bossa Nova* and *Peter Gunn* (about 4 each);
  a PaidTabs *Get Carter* lesson with Guitar Pro and MIDI files (about 10)

### Sources still missing

Not on BitMidi: *The Ipcress File*, *Funeral in Berlin*, *Billion Dollar Brain*, *The Quiller
Memorandum*, *Alfie*, *Bullitt*, *Get Carter*, *The Black Windmill*, *The Italian Job*,
*Mission: Impossible*, *Soul Bossa Nova*, *In the Heat of the Night*, *Danger Man*, *The
Avengers*, *Mr. Kiss Kiss Bang Bang*, *The Look of Love*, *You Only Live Twice* and *Diamonds Are
Forever*. The three Harry Palmer scores, *Bullitt* and *Get Carter* matter most. Next places to
look are MidiShow, MuseScore community scores (MIDI export with a free account) and Ultimate
Guitar Guitar Pro tabs for *Get Carter* and *Bullitt*. If they cannot be found, a hand
transcription of the bass ostinato and first eight bars of melody of *Bullitt*, *Get Carter* and
*Ipcress* covers most of the identity.

`tools/fetch_cinema_midi.py` follows `tools/fetch_soho_midi.py`: BitMidi search, ALL-regex
matching on result names, `--cool` / `--funk` / `--bond` groups, retries on dropped downloads.

### What the corpus has to answer

1. **Tempo band** for each half. Working guess: Cool 70–100, Funk 88–110
2. **Harmonic rhythm.** Working guess: two to eight bars on a chord, far slower than Soho's chord
   every 1–1.5 bars
3. **The minor line cliché**: how often it appears and over how many bars it moves
4. **Bass ostinato shape**: one or two bars, notes per bar, share of root, 5th, flat 7th, octave
   and chromatic approach notes
5. **Lead density**: notes per bar and held-note length, against Soho's 2–3 notes a bar held
   2–4 steps
6. **Stab placement**: which beats the brass hits, and how many per eight bars
7. **Percussion share**: how often bongos, congas or tabla sit over the kit

### Findings that shaped the design

The rule catalog below is still a hypothesis; what follows is the first pass.

#### Preliminary analysis, 2026-12-03

Run with `tools/cinema_analyze.py` over the 29 files left in `reference-midi/cinema` after Zack's
cull (24 flagged green). The numbers come from fan sequences of uneven quality, so they sort
styles and show recurring gestures; they are not rule values. Chord labels are template matches
on one-bar windows: trust `m`, `m6`, `m(maj7)`, `maj7` and `dim`, and read `sus4`, `aug` and `5`
as "third missing". Tempos are as the files report them; *So What* and *Stolen Moments* say 200
and are really half or two thirds of that.

**Three styles separate cleanly.**

1. **Slow noir, the target.** *The Persuaders!*, *Diamonds Are Forever*, *Harlem Nocturne*, *From
   Russia with Love*, *Thunderball* (piano and brass), *Charade*, *The Avengers* and *We Have All
   the Time in the World*. *Thomas Crown* was here and is now rejected (see Michel Legrand above)
   - Tempo 70 to 105, most 85 to 105
   - Chord every 1.2 to 4.5 bars: *Persuaders* alternates `IVm9` and `Im` one 6/4 bar each
     (corrected below; the first pass misread a long hold); *Harlem Nocturne* alternates `Im6` and `IIm7b5` four bars each; *Diamonds*
     alternates `Im` and `bVI` two bars each, then `bVII`, `bIImaj7`; *Thunderball* holds `bVImaj7`
     five bars before `Im`, `Im6`
   - Bass 1 to 5.7 notes a bar, held (legato 0.77 to 0.94), 45 to 80 percent roots
   - Lead 1.8 to 4 notes a bar, silent for 40 to 65 percent of bars, median note 0.4 to 0.8 beats
     but the longest notes run 2 to 4.8 beats; *Persuaders* has two phrases in 49 bars
   - Drums light: hat or ride eighths 4.6 to 8 a bar, kick about 2, snare or side stick 1.5 to 3.
     Straight eighths in *Persuaders*, *Diamonds* and *From Russia* (swing ratio 0.5); swung only
     in *Harlem Nocturne* (0.66)
   - Voices: harpsichord, Rhodes or piano comping, strings, muted or section brass, alto and tenor,
     clean or nylon guitar, vibes
2. **Action vamp.** *Mannix*, *Streets of San Francisco*, *Ironside*, *Shaft*, *Peter Gunn*,
   *Mission: Impossible*, both *James Bond Theme* files, *Thunderball* (organ and guitar), the
   120 BPM *Goldfinger*
   - Tempo 115 to 207; one- or two-chord vamps (`Im7` over `bIImaj7` four bars each in *Shaft*, `I9`
     for 19 bars in *Peter Gunn*)
   - Busy drums: *Shaft* 12 hats a bar, *Ironside* 10 snare hits a bar, sixteenths throughout
   - Bass either a hard ostinato (*Peter Gunn* 62 percent of bars identical) or short staccato
     notes (legato under 0.7 in *Ironside*, *Shaft*, *Mission*)
   - Brass and keys dominate; the lead is a riff, not a melody
3. **Swing and soul-jazz groove.** *Moanin'* (two), *Night Train*, *Caravan*, *So What*, *Stolen
   Moments*, *Green Onions*, *Wade in the Water*, *Comin' Home Baby*
   - Tempo 104 to 136, swing ratio 0.62 to 0.72, walking quarters (4 to 5.6 bass notes a bar, legato
     above 0.82), jazz ride pattern, minor blues and modal changes in `m7`, `m9`, `7sus4`, `9`
   - Not spy music, but the source for the walking bass, swung ride and horn-section voicing the
     Cool half's B sections need, and the bridge to the Funk half (*Green Onions*, *Wade*)

*Goldfinger* (115) and *We Have All the Time in the World* are a small fourth group, lounge and
Latin pop, with 14 to 34 percussion hits a bar; use them for colour, not structure.

**Findings that carry straight into the slow noir rules**

- **The minor line cliché is real and clean in *Charade*.** `Im – Im(maj7) – Im7 – Im6`, twice, then
  `bVImaj7`, with a long `IIdim` (really `IIm7b5`) before the turnaround on an augmented V. It also
  turns up in *Comin' Home Baby* (12 steps), *Thunderball* (8) and *Green Onions* (4)
- ~~***Persuaders* uses `Im(maj7)` as a resting chord.**~~ **Wrong; corrected in the deeper
  measurement below.** The major 7th is the cimbalom ostinato's lower neighbour (E to D#), not a
  chord, and there is a `V7sus4`
- **Bass skeleton shared by four files.** On 16th steps in 4/4: root on 0 (beat 1), a push on 6 (the
  "and" of 2), a note on 8 (beat 3), a pickup on 12 (beat 4). *Persuaders* has it as root, 5th, flat
  7th, root and repeats it in 48 percent of bars; *From Russia*, *We Have All the Time* and
  *Thunderball* use the same four slots. This is the Ostinato rule's shape
- **Lead pitch vocabulary.** Scale degrees 1, 5, 2, b3, b6 and 4 make up about 85 percent of the
  lead notes in the slow set. The flat 6 is 7 to 16 percent (Aeolian colour); natural 7 is 8
  percent or less; flat 5 is 6 percent or less (*Harlem Nocturne* only)
- **Endings.** *Thunderball* ends on `Im6`, *Diamonds* on `bVImaj7` into `Im` held four bars, *Persuaders*
  on `Im` after `IVm`. All settle on a minor chord with a colour tone, which supports the plan's
  cold ending on `m(maj7)` or `m6`
- **Dynamics.** Mean velocity runs 73 to 103; *Persuaders* spans 52 to 104
- **Silence is part of the sound.** The lead is absent from half the bars in most of the slow set

**Duplicates and thin files**

- The two *James Bond Theme* files (143 and 146 BPM) are near-duplicates from one sequencing
  lineage; keep one for measurement
- The two *Moanin'* files are different arrangements (122 and 132 BPM), so both stay
- *Avengers* is 16 bars, *Mission: Impossible* is 5/4 and *Mannix* is 3/4, so they supply colour
  and bass only
- The chord detector reads the Bond Theme's minor-major seventh as a root-position oddity; check
  those by ear before using them

**Not found:** no Ipcress, Quiller or other Harry Palmer cue, so the cimbalom-and-brushes sound of
the pensive end rests on *Persuaders* (harpsichord, cimbalom ostinato), *Harlem Nocturne* and
*Diamonds*.

#### Slow noir measurement and verification, 2026-12-03

Run with `tools/cinema_noir_measure.py` over the eight slow noir files, with raw notes read for
the claims below. The role picker chose the wrong lead in five files; the script now carries
per-file lead channels read off the notes (*Persuaders* ch5 theme, *Charade* ch0 music box,
*Avengers* ch2 trumpet, *Diamonds* ch8 horn, *From Russia* ch0). *Thunderball* (piano and brass)
has no single lead: its three brass channels are identical copies at one fixed note length, a
mechanical sequence, so it counts for harmony and bass only.

**Meters.** 6/4 maps onto 4/4 by keeping the first four beats and moving the beat-6 pickup to
the end of the 4/4 bar (Zack's ruling). *Persuaders* reads cleanly that way. *Charade* (3/4)
keeps its harmony and line; its rhythm is not used.

**Verified from the notes**

- **Minor line cliché, falling from the root.** *Charade* bars 9 to 12: `Cm`, `Cm(maj7)`, `Cm7`,
  `Cm6`, one bar each over a held C, then `Ab` (`bVI`), `Cm`, `IVm6`, then `IIm7b5` and `V7(#5)`
  alternating for eight bars. It comes three times (bars 9, 25, 57), not twice. *Harlem Nocturne*
  has a shorter one on `bIII` (bar 42)
- **Line cliché, rising from the 5th.** The *James Bond Theme* holds `Im` with a moving B, C, C#, C
  line (5, b6, 6, b6). There is no D#, so no minor-major chord in this file; the "odd root" in the
  first pass was this line. *Thunderball* has a third form: three-note brass voicings over `Im`
  whose top voice falls b7, 6, b6, 5. Three distinct line clichés, one per direction and range:
  the Comping rule should pick among them
- **Bass skeleton: confirmed in four files, with Zack's 6/4 mapping.** Onsets on 16th steps 0, 6
  and 8 ("one, and of two, three") are the core; a beat-4 note on 12 or a pickup on 14 is common
  but optional
  - *From Russia*: 0, 6, 8, 12 in 29 bars, 0, 6, 8, 10, 12, 14 in 22
  - *Thunderball*: 0, 6, 8 in 38 bars, 0, 6, 8, 12 in 13
  - *We Have All the Time*: 0, 6, 8, 12, 14 and 0, 6, 8, 14 in 17 bars each
  - *Persuaders*: 0, 6, 8, 12 plus a beat-6 pickup, which maps to 0, 6, 8, 12, 14
- **Pitch shapes on the skeleton.** Mostly root repeated, with the 5th below near the end of the
  bar: *From Russia* root x4 or root x3 then 5th below; *Thunderball* root, 5th below, root;
  *Persuaders* root, 5th, flat 7th below, root; *We Have All the Time* root x3, 5th below, then a
  semitone below the next root (a chromatic approach)
- **The ostinato moves with the chord and keeps its shape.** Across bars with the same rhythm
  where the root changes, the interval shape is kept 59 times and re-voiced 34 times (*From
  Russia* 13 to 6, *We Have All the Time* 8 to 2, *Charade* 27 to 14, *Thunderball* 11 to 12).
  About two times in three, transpose the figure intact
- ***Persuaders* harmony is a one-bar rock, not a pedal.** `IVm9` and `Im` alternate every 6/4
  bar (Am and Em in E minor), with `Vsus4` and `V7sus4` at phrase ends. The D# that read as
  `Im(maj7)` is the cimbalom ostinato rocking E to D#: a lower-neighbour trill, which is a Texture
  or Rhythm gesture, not a chord

**Lead phrases** (split at one beat of rest)

- Two kinds of line. Short statements: *We Have All the Time* 3 notes a phrase, 2.6 beats long,
  2.2 beats of rest; *Charade* 4 to 8 notes; *Avengers* and *Diamonds* 12 to 14. Long legato
  lines with almost no full-beat rest: *Persuaders*, *Harlem Nocturne*, *From Russia* (35 to 106
  notes before a breath)
- Shapes: falling phrases dominate the short-statement files (*Charade* 10 of 14, *We Have All
  the Time* 10 of 31); arches dominate the legato ones
- Endings: 1 or 5 in *We Have All the Time* (18 of 31) and *From Russia* (6 of 6); *Charade*
  repeats a 4-to-2 fall nine times; *Diamonds* hangs on b6 or b7, the suspense ending
- The longest note sits in the last quarter of the phrase in 93 percent of *We Have All the
  Time*'s phrases and all of *Avengers*', but only about 30 percent in *Charade* and *Diamonds*
- Entry: the lead waits 4 to 15 bars before its first phrase (*Diamonds* 15, *Charade* 8,
  *Harlem* and *We Have All the Time* 4), and drops out for 3 to 10 bars between sections

**Comping voicings**

- Three-note triads and inversions, spread a 6th to a 9th: stacks of 3+4, 4+3, 4+5 and 5+4
  semitones. Not rootless jazz voicings
- The colour comes from `m6` (*Harlem Nocturne* brass 3+4+2, *Charade* piano `Cm6` as C, Eb, A)
  and from wide brass stabs in *Diamonds* (a 16-semitone spread, very short)
- Strings and pads hold one chord for the whole bar (median 3 to 4 beats)
- Onsets: *We Have All the Time* guitar 0, 3, 6, 9, 12, 14 (a 3-3-3-3-2-2 lilt); *From Russia*
  guitar on the offbeats 2, 6, 10, 14; *Thunderball* doubles the bass skeleton 0, 6, 8, 12

**Section lengths**

- *Charade* is in eight-bar blocks: intro 8, A 8 (the line cliché), B 8 (the ii–V), repeated.
  *Diamonds* runs an 8-bar intro, then 10-bar blocks (8 plus a 2-bar tag). *Harlem Nocturne* 16
  then about 10. *From Russia* has no arrangement changes at all: every part plays throughout
- An intro without the lead, 4 to 15 bars, is the norm

**Swing.** *Harlem Nocturne* writes its swing into the grid: the bass plays on 16th steps 0, 3,
4, 7, 8, 11, 12, 15, a dotted-eighth and sixteenth shuffle (ratio 0.75). The rest of the slow set
is straight eighths.

#### Gemini notes, 2026-12-03 (unverified)

Zack asked Gemini about *The Ipcress File*. The text is generic and uncited, so these are
hypotheses to check against the files, not findings. Most of it was already in the plan.

1. **Lead 1 interval size.** Gemini says fragmented motifs with wide leaps (minor 6ths, tritones,
   octaves). Nothing measures this yet. Add an interval histogram to
   `tools/cinema_noir_measure.py` and let the files decide. The measured pitch vocabulary
   (degrees 1, 5, 2, b3, b6, 4) hints that wide leaps are rarer than claimed
2. **Slightly dry mix (Zack, 2026-12-03).** Gemini describes the 60s British sound as dry and close-miked,
   with spring or tight plate on a few instruments and drums and bass bone-dry. This conflicts
   with "reverb heavier than Soho" under Instruments. Zack wants to test a slightly dry mix as a
   way to sound different from the other Chill substyles. How dry is decided later by ear. A
   per-song dry or roomy draw is one option
3. **Bass-carried chromatic descent.** The bass walking down a semitone at a time (E, D#, D, C#)
   under a static chord, as a fourth variant for the Comping rule beside the three measured line
   clichés. Check against the corpus before building
4. **Harmonic minor and diminished 7th.** Natural 7 is 8 percent or less of measured lead notes, so
   harmonic minor belongs only on turnaround and V7b9 approach notes. A dim7 passing chord could
   join the Turnaround rule
5. **Instruments to check in `Zudio.sf2`.** Bass clarinet or low alto flute for the pensive lead;
   a tack or prepared piano as a cimbalom stand-in, possibly better than Koto

Not taken: a 12/8 core feel (the slow files measure straight eighths, and the proposed swing
option at ratio 0.66 already gives a 12/8 shuffle) and 5/4 or 6/8 meters.

---

## How it differs from base Chill, Chill Blues and Chill Soho

- **Rhythm section** — swung brushes and upright bass on the Cool half, sixteenth-note funk on
  the other; Soho's bossa reused as a minority colour
- **Form** — long holds on one minor chord with the inner line moving, against Soho's short
  cycle that turns over every bar or so
- **Tempo** — two bands, Cool 70–100 and Funk 88–110 (to be measured)
- **Bass** — an ostinato that repeats for a whole section, against Soho's melodic second voice
- **Texture** — MIDI brass stabs, harp and a low hit, rather than Soho's horn riffs
- **Ending** — a cold stop on a ringing minor-major chord, the first Chill-specific ending
- **Mix** — hard sixties panning instead of Chill's placed stereo image, and slightly drier
  than the other Chill forms (amount to be set by ear)

---

## The best first song

As with Soho, the first Cinema song a listener hears should be chosen, not drawn. The target is
a Cool song in a minor key around 80 BPM, with the minor line cliché in the first A section,
Flute or Tenor Sax on Lead 1, Acoustic Bass on an ostinato, brushes, strings entering late and a
cold ending. Seeds are picked by ear once Cool is built, on the `AppState.firstSohoSeeds` pattern.

---

## Activation and the groove

- A roll in `ChillMusicalFrameGenerator`, alongside the Blues and Soho rolls, with a
  `forceCinemaVariation` path for testing
- Two new `ChillBeatStyle` cases, `cinemaCool` and `cinemaFunk`, with an `isCinema` helper. One
  value per song, read by drums, bass and rhythm to pick their pools, so a funk bass line can
  never land under brushes
- Starting split Cool 60, Funk 40, to be checked against the corpus

### Swing (proposed 2026-12-03, not built)

Zack is open to a swung option if it fits the current architecture. It does.

- **Today.** `chillSwingFeel` exists in `SongState` but is hard-wired to `false` in
  `ChillMusicalFrameGenerator` ("requires sub-step timing"). Nothing in Chill swings
- **The mechanism already exists.** `BeatFixup` delays chosen notes by a few milliseconds at
  playback time, in `PlaybackEngine.beatDelay` and in `OfflineExport.buildEvents`, so export
  matches playback. It changes no stored note, seed or rule
- **Swing is one more delay of the same kind.** Every note whose step is the offbeat eighth
  (`step % 4 == 2`) is held back by `(ratio − 0.5) × one beat`. At ratio 0.62 and 90 BPM that is
  about 80 ms; at 0.66 about 107 ms. The delay is computed from tempo, not fixed in milliseconds
- **What it does not do.** Sixteenths on steps 1 and 3 stay put, which sounds wrong under swing, so
  only rules written in eighths may take it: brushes, ride, walking bass, comping, lead. Note
  ends stay on the grid, so a swung offbeat is slightly shorter, which is what a player does
- **Option for the Cool half:** a per-song draw, straight or swung, with straight in the majority,
  since only *Harlem Nocturne* in the slow set swings. Funk stays straight
- **Risk.** It is a playback change, so it needs the live-voice and `stepTimerQueue` checks, and
  the same code path in export. Logged as one line, like the Beat Fixup line

---

## Harmony

- Minor by default (Aeolian and Dorian, about 85%), with a major minority for the Legrand and
  bossa songs
- A sections hold one minor chord for two to eight bars, often with the minor line cliché moving
  inside it. B sections move to `bVI7`, `IVm7` or a chord a half step up, then back
- Colours: `m(maj7)`, `m6`, `m9`, `7#9`, `7b9`, half-diminished. Plain triads almost never
- Log: the Chords line shows the cliché when a section uses it
  (`D Aeolian Im – Im(maj7) – Im7 – Im6`)

### Turnaround

`bVI7 – V7#9`, or a tritone substitution into the A section. Played by bass and rhythm on the
last bar of a B section, marked `Turnaround` in the log as Soho's are.

---

## Song structure

Intro on the bass ostinato alone or with drums, A sections, a B section, A return, and a cold
ending: the band stops on a minor-major seventh or `m(maj9)` and lets it ring, with a low hit on
the downbeat. Lead 1 drops out for whole sections and lets the ostinato carry the cue, which is
how the scores themselves work.

### Breakdowns

- **Ostinato alone** — drums and bass only for four or eight bars, the cue-under-dialogue sound
- **Strings and vibes** — pads and a vibraphone line, no drums, before the last A section

---

## Rule catalog

IDs continue each Chill track's numbering. The next free numbers on 2026-12-03 are
`CHL-DRUM-015`, `CHL-BASS-018`, `CHL-RHY-010`, `CHL-LD1-016`, `CHL-LD2-007`, `CHL-PAD-009` and
`CHL-TEX-003`. Names follow the album-named convention once each rule's source score is measured.

**Homage, not carbon copy (Zack, 2026-12-03).** No rule copies a specific riff, theme or figure
from these works. Each one is transformed the way the Chill jazz solos are, with per-song
versions:
- Add notes, drop notes, shorten or lengthen them
- Invert or reverse the figure
- Displace it rhythmically, or move it to another scale degree
The result must still be musical, but heard as a nod to the source, not a quotation. This
matters most for the instantly recognisable themes: the *James Bond Theme* and its B, C, C#, C
line, *Peter Gunn*'s bass, *Mission: Impossible*, *Goldfinger*, *Shaft*. For those, take the
gesture (a chromatic line over a held minor chord, a repeated low ostinato) and never the
literal notes and rhythm. The measured skeletons above (bass onsets, line clichés, voicings) are
generic idiom and may be used as they are.

### Drums

- **Cool brushes** — swung brush snare, feathered kick, very rare fills
- **Cool ride** — light ride pattern with hi-hat on 2 and 4
- **Funk sixteenths** — tight low-velocity hi-hat sixteenths with accented offbeats, kick on 1
  and the "and" of 2, ghosted snare. May build on base Chill's neo-soul rule
- **Bossa** — Soho's `CHL-DRUM-009` reused on a minority of Cool songs
- **Percussion layer** — bongos or congas as an overlay on a minority of songs in both halves,
  the structure Soho measured

### Bass

- **Ostinato** — the main rule in both halves: a one- or two-bar figure from root, 5th, flat 7th
  and octave with one chromatic approach note, repeated through the A section. It moves with the
  chord but keeps its shape. Measured 2026-12-03: onsets 0, 6, 8 with an optional 12 or 14;
  shape kept about two times in three when the root moves
- **Walking** — quarters in Cool B sections
- **Staccato** — the Funk variant: short notes, rests between them, a sixteenth pickup into beat 1

### Rhythm — comping

- Cool: sparse comping on 2 and 4 or the "and" of 4, voicings with the major 7th or 9th on top;
  vibraphone or harpsichord on some songs
- Funk: guitar chank on 2 and 4 with sixteenth ghosts, electric piano holding the chord

### Lead 1 — the theme

- Two to three notes a bar, long notes and space, a phrase every two or four bars
- Chromatic approach into a held tension tone: 9th, 11th or flat 5th
- One theme stated, varied and restated, never developed far; these scores are monothematic

### Lead 2 — the answer

- Short answers in Lead 1's gaps (flute against sax, vibes against flute), the Soho answer
  model, one or two notes a bar
- A long-note counter-line under Lead 1 on a minority of songs, after the vibraphone counterpoint
  in the *Ipcress* jazz arrangement

### Pads

- Strings holding the chord, entering late and swelling into section changes
- A low French-horn tonic pedal through A sections on some songs

### Texture — stabs and colour

- **Brass stabs** — one or two hits at section starts and turnarounds, low brass on a tension
  chord, at most one per four bars. Overused stabs are what turn this music into parody
- **Harp glissando** into a B section, rare
- **Low hit** on the cold ending's downbeat

---

## Instruments

Everything is already in `Zudio.sf2` unless marked. All Chill forms share one pool per track, so
new voices join the shared Chill pools with zero odds in the other forms; the new-instruments
checklist applies.

- **Drums** — Brush Kit and Jazz Drums for Cool; Jazz Drums and Standard Drums for Funk. Bongos
  and congas from the kit's percussion keys
- **Bass** — Acoustic Bass for Cool, the sound of the period; Finger Bass and Elec Bass for Funk.
  No fretless, which is an 80s sound
- **Rhythm** — Jazz Guitar, Clean Guitar (the existing amp tremolo reads as 60s twang),
  Harpsichord, Vibraphone, Tine Electric Piano and Wurlitzer for Cool; Funk Guitar and Tine
  Electric Piano for Funk
- **Lead 1** — Flute (standing in for alto flute) and Tenor Sax carry most songs; Muted Trumpet,
  Vibraphone, Harpsichord, and the cimbalom once added
- **Lead 2** — Vibraphone, Flute, Trombone, French Horns, Muted Trumpet, never the same as Lead 1
- **Pads** — Stereo Strings Slow as the main bed, French Horns held low, Stereo Strings Fast for
  tremolo swells. Warm Pad at a low share in Funk for the early Moog colour; no synth pads in Cool
- **Texture** — Trombone, French Horns and Trumpet for stabs, Orchestral Harp, a low hit from the
  Orchestral kit

**Soundfont gaps:**

- **Cimbalom** — no dulcimer preset (GM 15). The most Barry-specific timbre; copy it from
  GeneralUser GS with `tools/sf2_copy_presets.py`, as Jazz and Funk Guitar were. Fallback
  Harpsichord or Koto, both weaker
- **Clavinet** (GM 7) for Funk rhythm; copy the same way or use Funk Guitar alone
- **Baritone Sax** (GM 67) for low ostinato doubling; optional, Trombone covers it

**Effects:** sixties panning, with bass and kick centre, Lead 1 and Rhythm hard to opposite
sides and Texture off to one side; reverb slightly drier than the other Chill forms (to test, how
dry decided by ear; supersedes the earlier "heavier than Soho"), dry bass and drums; vibrato on sax and muted trumpet leads on a minority of songs.

---

## Titles

A Cinema bank in `ChillTitleGenerator`: dossier, code-name, location and time-of-night forms
(Checkpoint, Dead Drop, Safe House, Night Ferry, Embassy Steps, Room 26, Four in the Morning), in
base Chill's wry register, without quoting film titles.

---

## How it fits into generation

- **Files:** `ChillMusicalFrameGenerator` (activation, groove, tempo, lead instrument), a new
  `ChillCinemaLeadGenerator` (Lead 1) and `ChillCinemaTextureGenerator` (stabs) on the Soho
  pattern, Cinema branches in `ChillDrumGenerator`, `ChillBassGenerator`, `ChillRhythmGenerator`,
  `ChillLeadGenerator` (Lead 2), `ChillPadsGenerator`, `ChillStructureGenerator` (cold ending,
  breakdowns), `ChillTitleGenerator`, `SongGenerator` and `AppState` (pools, odds, sanitiser,
  effect defaults)
- **Nothing outside Chill changes**, and base Chill, Blues and Soho should reproduce their songs
- **Log:** Form line names the groove and ending (`Cool groove - A/B - cold ending`)
- **Determinism:** no dictionary or set order into RNG draws; every new `SongState` field passed
  through every copy method; `ReplayFidelityTests` extended to Cinema

---

## Open items

1. **Mix share.** Chill is 45/30/25 across its forms; Cinema's share has to come from the others.
   Testing could skew it high while tuning, then rebalance before release
2. **Name.** Chill Cinema, Chill Dossier or Chill Agent
3. **Scope.** Build both halves, or ship Cool first and add Funk later
4. **Soundfont.** Copy in Dulcimer and Clavinet, a few hundred KB each
5. **Paid MIDI.** About 15 for the Geerdes and PaidTabs files if free sources come up short
6. **Parody risk.** Chromatic creep and Bond-style brass are each fine at a low share and
   ridiculous together; the shares need tuning by ear
7. **Release.** 3.5 is with the App Store; this is 3.6 or 4.0 work

## Verification

- `swift test --filter ChillCinemaTests`, a new behavioural suite on the `ChillSohoTests` pattern;
  `InstrumentPoolDriftTests` and `WeightedPickTests` pin the new pools and weights
- `bash tools/fpcheck.sh` only to confirm base Chill, Blues and Soho are unchanged
