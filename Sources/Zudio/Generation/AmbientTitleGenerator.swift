// AmbientTitleGenerator.swift — Satirical ambient song title generator
// Copyright (c) 2026 Zack Urlocker
//
// Targets the specific pomposity of generative ambient music naming conventions:
//   1. Music for [mundane place]       — parodies Eno "Music for Airports"
//   2. An Ending ([parenthetical])     — parodies Eno "An Ending (Ascent)"
//   3. Weather + UK drab geography     — Damp Pavement at Slough
//   4. The [abstraction] of [tepid]    — The Thermodynamic Properties of Tepid Tea
//   5. Technical adj + mundane context — Stochastic Patterns for a Slow Elevator
//   6. Day + mundane event             — parodies Eno "Thursday Afternoon"
//   7. A [pretentious adj] [banal noun]— A Discreet Humming → A Persistent Fan Noise
//   8. Ambient N: subtitle             — parodies Eno Ambient 1/2/3/4 series
//   9. Through/In/Above [drab setting] — Through Translucent Curtains
//  10. Fake French / faux-European     — Deuxieme part deux
//  11. Loscil-style corrupted neologism— Stagnata, Blandeur, Drizzlement
//  12. Light + mundane surface         — Light Reflected in a Puddle of Oil
//  13. Philosophical observation       — A Meaningful Meeting About Quarterly Targets

struct AmbientTitleGenerator {

    static func generate(rng: inout SeededRNG) -> String {
        let pattern = patterns[rng.nextInt(upperBound: patterns.count)]
        return pattern(&rng)
    }

    // MARK: - Word banks

    private static let functionWords = [
        "Music", "Audio", "Sounds", "Tones", "Textures",
        "Soundscapes", "Ambience", "Studies", "Variations"
    ]

    private static let mundanePlaces = [
        "Dentist Waiting Rooms", "a Drafty Hallway", "the Lower Deck of a Ferry",
        "a Locked Conference Room", "the Queue at Boots",
        "Browsing IKEA on a Sunday", "a Cancelled Train",
        "the Tyre Centre Queue",
        "the Bus That Was Full", "Supermarket Self-Checkout",
        "an Uneventful Tuesday", "a Too Long Meeting",
        "the Unused Changing Room", "a Business Park in January",
        "the Post-Lunch Deadzone", "a Bad Gear Review",
        "the NCP Car Park at Dusk", "a Mildly Warm Office",
        "a Data Centre", "the Hold Music",
        "a Slow Loading Web Page", "a Broken Printer",
        "the Petrol Station", "Reconsidering Life Choices",
        "Returning Without Receipt"
    ]

    private static let endingParentheticals = [
        "That Never Ends", "Possibly", "Eventually",
        "Where Nothing Happens", "Awaiting Confirmation",
        "TBC", "Already Happened", "Subject to Availability",
        "Pending", "More or Less", "See Previous Notes",
        "Under Review", "Not Really", "Gradually All at Once",
        "To Be Rescheduled", "Which Was the Middle",
        "Descending Slowly", "When the Tape Runs Out",
        "Pt. II of I", "Do Not Distribute", "Final Version (3)",
        "Where Nothing Resolves", "Which Crashes"
    ]

    private static let weatherConditions = [
        "Damp Pavement", "Mist", "Drizzle", "Light Rain",
        "A Persistent Drizzle", "Low Cloud", "Grey Skies",
        "Morning Fog", "The Smell of Rain on Tarmac",
        "Unremarkable Haze", "Fine Mist", "Intermittent Rain",
        "Overcast Conditions", "Residual Dampness",
        "Mild Weather", "Patchy Fog"
    ]

    private static let weatherPrepositions = ["at", "over", "near", "above", "outside", "beyond"]

    private static let drabLocations = [
        "Slough", "Stevenage", "the Retail Park", "Milton Keynes", "Luton",
        "the Industrial Estate", "the Business Park", "a Roundabout", "Bristol",
        "the Lower Car Park", "a Disused Underpass", "Basingstoke", "Guilford",
        "the Ring Road", "a Gravel Pit", "the Trading Estate",
        "Hemel Hempstead", "the NCP Car Park", "a Cul-de-Sac",
        "the Service Station", "the B2047", "the Car Park",
        "an Industrial Unit", "the Carriageway",
        "the Goods Entrance", "a Medium-Sized Mall"
    ]

    private static let abstractNouns = [
        "The Memory", "The Properties", "The Persistence",
        "The Thermodynamics", "The Geometry",
        "The Topology", "The Absence", "The Curvature",
        "The Integrity", "The Gradual Decay",
        "The Fading Echo", "The Quiet Insistence",
        "The Essence", "The Density",
        "The Bearing Load", "The Half-Life"
    ]

    private static let tepidSubjects = [
        "a Beige Wall", "Tepid Tea", "the Waiting Room",
        "a Damp Coat", "Cold Coffee",
        "an Unread Email", "a Lost Password", "the Under-Secretary",
        "a Cold Sandwich", "the Suspended Ceiling","WOOC(P)", "MI5",
        "a Persistent Hum", "a Cold Radiator", "a Dangling Participle",
        "the Beige Carpet", "a Receding Hairline", "a Bass Solo",
        "a Deleted Voicemail", "the Fire Exit", "a Bad Investment", "the Reign of Zorvaak",
        "an Empty Stapler", "Disappointment", "the Forrest Connection"
    ]

    private static let technicalAdjectives = [
        "Stochastic", "Recursive", "Systemic", "Bayesian",
        "Kinetic", "Entropic", "Parametric", "Chaotic",
        "Emergent", "Iterative", "Tautological", "Circular",
        "Asymptotic", "Hyperbolic", "Heuristic", "Brownian"
    ]

    private static let technicalNouns = [
        "Patterns", "Textures", "Fragments", "Functions",
        "Oscillations", "Drifts", "Sequences", "Feedback",
        "Processes", "Variants", "Data", "Entropy",
        "Error Rates", "Decay", "Signal Loss", "Connection"
    ]

    private static let mundaneActivities = [
        "a Slow Elevator", "the Monday Commute",
        "a Career Rethink", "a Slow Tuesday",
        "a Clerical Error", "a Missed Meeting",
        "Paperwork", "a Warm Room", "a Clashing Bass",
        "the Suburbs", "a Change of Plans", "a Bad Solo",
        "a Long Meeting", "a Delayed Reply",
        "a Busy Friday", "an Expired Permit",
        "a Slow Download", "an Broken App"
    ]

    private static let weekdays = ["Monday", "Tuesday", "Wednesday", "Thursday", "Sunday"]

    private static let mundaneEvents = [
        "Afternoon", "Lunch", "Morning", "Evening",
        "the 3pm Meeting", "a Dental Checkup",
        "a Mild Disagreement", "a Brief Drizzle", "Persistent Drizzle",
        "a Slight Delay", "a Tepid Coffee", "a Cancelled Meeting",
        "Nothing in Particular", "the Usual", "a Light Lunch",
        "a Too Long Queue", "an Awkward Silence", "a Morning Flight",
        "a Missed Connection", "an Inconvenience"
    ]

    private static let pretentiousAdjectives = [
        "Discreet", "Mild", "Brief", "Persistent", "Gentle",
        "Lukewarm", "Quiet", "Gradual", "Negligible", "Worn", "Out of Sync",
        "Faint", "Vague", "Flat", "Hollow", "Damp", "Off-Key", "Meandering"
    ]

    private static let mundaneSounds = [
        "Humming", "Droning", "Hiss", "Ticking", "Background Noise",
        "Fan Noise", "Rattling", "Gurgling", "Beeping", "Whirring",
        "Air Conditioning", "Distant Traffic", "Lift Music",
        "Building Sounds", "Printer Noise", "Clanging",
        "Fluorescent Flickering", "Tap Dripping",
        "Boiler Noise"
    ]

    private static let ambientSubtitles = [
        "Music for Spreadsheets", "Day of Moderate Rain",
        "On the Ring Road", "The Plateaux of the Car Park",
        "On Beige", "Bland Music III", "Mild Weather", "Endless Loop",
        "Thursday Afternoon (Revised)", "On Hold", "Infinite Notes",
        "Music for the DMV", "Studies in Low Effort",
        "Atmospheres of the M25", "On Tepid", "Day of Low Motivation"
    ]

    private static let drabSettings = [
        "Translucent Curtains", "a Net Curtain", "a Frosted Window",
        "the Gap Under the Door", "a Stairwell",
        "a Dim Corridor", "a Closed Office Door",
        "a Fogged Car Window", "the Suspended Ceiling",
        "a Venetian Blind", "a Fire Door (Ajar)",
        "the Window of a Conference Room",
        "a Stuck Revolving Door"
    ]

    private static let frenchWords   = ["Deuxieme", "Troisieme", "Quatrieme", "Fragment", "Suite", "Reprise"]
    private static let frenchTargets = [
        "Part Deux", "Pensees", "Pour le Car Park", "Numero Trois", "Oy Vay", "Merde",
        "Pour la Salle d'Attente", "Studies", "Encore Un Fois (Reluctant)",
        "Interlude (Unnecessary)", "Coda (Unresolved)", "Zut Alors!"
    ]

    // Craven Faults style — terse obscure geological/topographical single words
    private static let cravenFaultsTerms = [
        "Drumlins", "Grykes", "Zorvaak", "Shakeholes", "Erratics", "Zacks",
        "Soughs", "Rakes", "Screes", "Swales", "Kettle Holes",
        "Alluvium", "Corries", "Runnels", "Lowess", "Ghylls", "Tikkenboxes",
        "Moraines", "Eskers", "Tarns", "Kames", "Outwash",
        "Unconformities", "Striations", "Pavements", "Drumlins"
    ]

    // Craven Faults "X & Y" compound — geological term + mundane administrative noun
    private static let cravenAdminNouns = [
        "Spreadsheets", "Overpayments", "Pending Items", "Resubmissions",
        "Amendments", "Carryovers", "Adjustments", "Shortfalls",
        "Outstanding Actions", "Deferrals", "Reconciliations", "Variance Reports"
    ]

    // JMJ-style French concept words (parody of Oxygene, Equinoxe, etc.)
    private static let jmjConcepts = [
        "Oxydoze", "Nokturn", "Magnevibe", "Kronologie", "Morphique",
        "Metamorphoze", "Electronoze", "Atmosphyre", "Crezendo",
        "Cozmique", "Solstice", "Anthropique", "Lumineux", "Galactique",
        "Telephonie", "Zenith", "Isotrope", "Maladoxe", "Zut Alors"
    ]

    // JMJ mundane deflating suffixes
    private static let jmjDeflators = [
        "Part 47", "Part 23 (Revised)", "For One Person",
        "In a Slightly Stuffy Office", "Without the Synth",
        "Pt. II (The Sad One)", "En Route to the Car Park",
        "Suite for Overhead Projector", "Live from Basildon",
        "The Director's Cut (Too Long)", "Pour le Ring Road",
        "Version 3 (Almost Final)", "Performed on a Broken Keyboard",
        "With Reduced Funding", "For an Empty Arena"
    ]

    // Loscil-style neologisms: sounds profound, is subtly damp
    private static let neologisms = [
        "Stagnata", "Blandeur", "Ambiguance", "Tepidity", "Greyscape",
        "Beigenoise", "Dullitude", "Drizzlement", "Ambivalance",
        "Middlespace", "Nullscape", "Voidance", "Blankture",
        "Stagnance", "Residuum", "Overhang", "Flatline Studies",
        "Mildura", "Muted", "Overcast", "Plateau", "Droning",
        "Inertia Studies", "Tepidness", "Carpeting",
        "Substagna", "Greyform", "Dampworks", "Sedimentia",
        "Murkling", "Fogware", "Drearscape", "Blankwave",
        "Hazura", "Stillence", "Tidemarks", "Vapourings",
        "Mistform", "Pallor", "Residua", "Zorvaakian"
    ]

    private static let lightConditions = [
        "Light Reflected", "Grey Light Falling", "Refracted Light",
        "Diffuse Light Pooling", "Pale Light Flickering",
        "Light Scattering Across", "Pale Light Resting On",
        "Failing Light"
    ]

    private static let mundaneSurfaces = [
        "a Puddle of Oil", "the Car Park Tarmac", "a Polished Floor",
        "the Office Partition", "a Cheap Laminate Surface",
        "a Fogged Mirror", "the Beige Ceiling Tiles",
        "an Off-White Wall", "a Lukewarm Cup of Tea",
        "the Back of a Bus Seat", "a Fire Door",
        "Damp Pavement"
    ]

    private static let philosophicalOpeners = [
        "A Meaningful", "An Important", "A Significant", "A Decisive",
        "A Transformative", "A Pivotal", "A Nuanced", "A Lengthy", "A Short"
    ]

    private static let philosophicalEvents = [
        "Meeting About Quarterly Goals", "Moment in a Pointless Process",
        "Car Park Discussion", "Pause Before Next Slide", "Zoom Call",
        "Reflection on the Cake Selection", "Contribution to Team Day",
        "Response to the Previous Email", "Consideration of the New Policy",
        "Situation Acknowledgement", "Ongoing Situation Review"
    ]

    // Fake scale names — either plausible-sounding corruptions or
    // openly absurd combinations of real theory jargon with mundane life
    private static let fakeScaleNames = [
        // User's examples (selected good ones)
        "Hyper-Hypo-Lydian", "Pseudo-Phrygian Dominant", "Locrian-Shmocrian",
        "Neapolitan Major", "Aeroplanian", "Mixerlydian",
        "Tres-Chromatic", "Espressolydian", "Lasagnian Minor",
        "Pentacostal-Major", "Possibly-Pentatonic",
        "Existential-Dread-Dim.", "3:00 AM Ionian",
        "Pre-Coffee Minor", "Synthesized Regret Major",
        "Quantum-Minor-C",
        // Originals
        "Vaguely Phrygian", "Accidental Octatonic", "Ionian w/ Mistakes",
        "Dorian Mode (The Sad One)", "Bebop Diminished",
        "Ukrainian Dorian", "Reverse-Polish Approx.",
        "Partly Pentatonic", "Post-Lydian (Flat 7)",
        "Hypo-Mixolydian-Adjacent", "Sub-Lydian (Nearly)",
        "B-Flat Existential", "Augmented Disappointment",
        "Double-Harmonic-ish", "Byzantine (Probably)",
        "Chromatic but Sad", "Slightly Sharp Ionian",
        "Dim. Self-Esteem Scale", "Whole Tone (Not Remembered)",
        "Octatonic (Maybe)", "Altered (Barely)"
    ]

    // Classical music forms — used in tech-grief pattern
    private static let classicalForms = [
        "Suite", "Nocturne", "Requiem", "Etude", "Notes",
        "Elegy", "Lament", "Prelude", "Dirge", "Concert",
        "Interlude", "Fugue", "Variations", "Aria", "Coda"
    ]

    // Tech/SaaS/midlife tragedies — "for/from a ___"
    private static let techTragedies = [
        "Sad Funeral", "Failed Pivot", "Midlife Crisis",
        "Forced Restructuring", "Dying Startup", "Canceled Project",
        "Redundancy Notice", "Failed MVP", "Blue Screen of Death",
        "Missing Roadmap", "Post-Acquisition Reorg",
        "Bankruptcy", "Product Failure", "Pivot That Wasn't",
        "Resignation", "Disruption", "Strategic Reset",
        "Quiet Layoff", "Vision Misalignment", "Crashed App"
    ]

    // People who are suffering — "Tears/Lament of a ___"
    private static let techVictims = [
        "Lead Investor", "Product Manager",
        "Burned-Out Founder", "Pivoting CEO",
        "Bootstrapped Developer", "Laid-Off Engineer",
        "Venture Partner", "Thought Leader",
        "Pre-Revenue Startup", "Disruptive Innovator",
        "Chief AI Officer", "Lonely Intern",
        "First-Time Investor", "Solo Founder",
        "Senior VP (Redundant)", "Absent Programmer",
        "Technical Co-Founder", "Obsolete Developer",
        "Series A Optimist", "Retired Exec"
    ]

    // Tech grief emotions — "Tears/Lament/Requiem of ___"
    private static let techGriefNouns = [
        "Tears", "Regrets", "Lament", "Dirge",
        "Elegy", "Eulogy", "Last Words", "Notes", "Loop"
    ]

    // AI entities — for "The ___ Arrangements" style
    private static let aiEntities = [
        "Claude", "Akron", "Anthropic", "Gemini", "Model",
        "Code", "Frontier", "Transformer", "AI", "Agentic",
        "Router", "Software", "Instinct", "Agent"
    ]

    // Words that follow an AI entity name
    private static let aiArrangementWords = [
        "Arrangements", "Sessions", "Variations", "Studies",
        "Meditations", "Transcriptions", "Improvisations",
        "Sketches", "Compositions", "Directives", "Loops"
    ]

    // AI-specific tragedies and concepts
    private static let aiTragedies = [
        "a Failed Pivot", "a Hallucinated Roadmap",
        "a Deprecated Model", "a Failed Proposal",
        "a CPU Limit", "the Closed Window",
        "Fine-Tuned Anger", "a Vibe-Coded Startup",
        "the Alignment Problem", "an AI Bubble",
        "a Feature That Never Shipped",
        "Weak Architecture", "a Missed Inference",
        "a Confident Wrong Answer", "Latency"
    ]

    // Places where tech grief occurs
    private static let techPlaces = [
        "Silicon Valley", "Palo Alto", "San Francisco",
        "Shoreditch", "a WeWork", "a Hot-Desk",
        "a Pitch Deck", "a Pre-Seed Round", "a Tech Incubator",
        "the Catered Office", "the Off-Site", "a Music Studio",
        "an Unconference", "the Open Plan",
        "a Meeting", "the All-Hands"
    ]

    // Fake musical terms — corruptions of Italian/Spanish performance directions
    // that sound plausible until you think about them
    private static let fakeMusicalTerms = [
        // User's examples (selected good ones)
        "Chinotto", "Birreria", "Trattoria", "Taverna",
        "Cannolo", "Pomodoro", "Meringa", "Finestra",
        "Crostino", "Limone", "Panicatto", "Polenta",
        "Snorato", "Allora", "Farfalla", "Zucchero",
        // Originals
        "Crescendo", "Glissando", "Forte", "Very Forte",
        "Drifting", "Calimari", "Mazerati", "Ostinado",
        "Allegro", "Tepidissimo", "Piano Forte",
        "Adagio", "Al Dente", "Presto", "Hocus Pocus",
        "Pianissimo", "Fortissimo", "Legato", "Dolce",
        "Fermata", "Bruschetta", "Tutti-Frutti",
        "Senza", "Credenza", "Largo", "Solo"
    ]

    // MARK: - Patterns
    // Pattern appears multiple times in the array to weight it higher.

    typealias PatternFn = @Sendable (inout SeededRNG) -> String

    private static let patterns: [PatternFn] = [

        // 1a. Music for [mundane place]  (weight ×3)
        { rng in
            let fn = functionWords[rng.nextInt(upperBound: functionWords.count)]
            let pl = mundanePlaces[rng.nextInt(upperBound: mundanePlaces.count)]
            return "\(fn) for \(pl)"
        },
        { rng in
            let fn = functionWords[rng.nextInt(upperBound: functionWords.count)]
            let pl = mundanePlaces[rng.nextInt(upperBound: mundanePlaces.count)]
            return "\(fn) for \(pl)"
        },
        { rng in
            let fn = functionWords[rng.nextInt(upperBound: functionWords.count)]
            let pl = mundanePlaces[rng.nextInt(upperBound: mundanePlaces.count)]
            return "\(fn) for \(pl)"
        },

        // 2. An Ending ([parenthetical])  (weight ×2)
        { rng in
            let p = endingParentheticals[rng.nextInt(upperBound: endingParentheticals.count)]
            return "An Ending (\(p))"
        },
        { rng in
            let p = endingParentheticals[rng.nextInt(upperBound: endingParentheticals.count)]
            return "An Ending (\(p))"
        },

        // 3. Weather + UK drab geography  (weight ×2)
        { rng in
            let w  = weatherConditions[rng.nextInt(upperBound: weatherConditions.count)]
            let pr = weatherPrepositions[rng.nextInt(upperBound: weatherPrepositions.count)]
            let l  = drabLocations[rng.nextInt(upperBound: drabLocations.count)]
            return "\(w) \(pr) \(l)"
        },
        { rng in
            let w  = weatherConditions[rng.nextInt(upperBound: weatherConditions.count)]
            let pr = weatherPrepositions[rng.nextInt(upperBound: weatherPrepositions.count)]
            let l  = drabLocations[rng.nextInt(upperBound: drabLocations.count)]
            return "\(w) \(pr) \(l)"
        },

        // 4. The [abstraction] of [tepid subject]  (weight ×2)
        { rng in
            let a = abstractNouns[rng.nextInt(upperBound: abstractNouns.count)]
            let t = tepidSubjects[rng.nextInt(upperBound: tepidSubjects.count)]
            return "\(a) of \(t)"
        },
        { rng in
            let a = abstractNouns[rng.nextInt(upperBound: abstractNouns.count)]
            let t = tepidSubjects[rng.nextInt(upperBound: tepidSubjects.count)]
            return "\(a) of \(t)"
        },

        // 5. [Technical adj] [noun] for/in [mundane activity]  (weight ×2)
        { rng in
            let adj  = technicalAdjectives[rng.nextInt(upperBound: technicalAdjectives.count)]
            let noun = technicalNouns[rng.nextInt(upperBound: technicalNouns.count)]
            let act  = mundaneActivities[rng.nextInt(upperBound: mundaneActivities.count)]
            let prep = rng.nextInt(upperBound: 2) == 0 ? "for" : "in"
            return "\(adj) \(noun) \(prep) \(act)"
        },
        { rng in
            let adj  = technicalAdjectives[rng.nextInt(upperBound: technicalAdjectives.count)]
            let noun = technicalNouns[rng.nextInt(upperBound: technicalNouns.count)]
            let act  = mundaneActivities[rng.nextInt(upperBound: mundaneActivities.count)]
            let prep = rng.nextInt(upperBound: 2) == 0 ? "for" : "in"
            return "\(adj) \(noun) \(prep) \(act)"
        },

        // 6. [Day]'s [mundane event]  (weight ×2)
        { rng in
            let d = weekdays[rng.nextInt(upperBound: weekdays.count)]
            let e = mundaneEvents[rng.nextInt(upperBound: mundaneEvents.count)]
            let fmt = rng.nextInt(upperBound: 3)
            switch fmt {
            case 0:  return "\(d)'s \(e)"
            case 1:  return "\(d) \(e)"
            default: return "\(d), \(e)"
            }
        },
        { rng in
            let d = weekdays[rng.nextInt(upperBound: weekdays.count)]
            let e = mundaneEvents[rng.nextInt(upperBound: mundaneEvents.count)]
            let fmt = rng.nextInt(upperBound: 3)
            switch fmt {
            case 0:  return "\(d)'s \(e)"
            case 1:  return "\(d) \(e)"
            default: return "\(d), \(e)"
            }
        },

        // 7. A [pretentious adj] [banal sound/noun]  (weight ×1)
        { rng in
            let adj  = pretentiousAdjectives[rng.nextInt(upperBound: pretentiousAdjectives.count)]
            let noun = mundaneSounds[rng.nextInt(upperBound: mundaneSounds.count)]
            return "A \(adj) \(noun)"
        },

        // 8. Ambient N: [subtitle]  (weight ×1)
        { rng in
            let n  = rng.nextInt(upperBound: 7) + 1
            let st = ambientSubtitles[rng.nextInt(upperBound: ambientSubtitles.count)]
            return "Ambient \(n): \(st)"
        },

        // 9. Through/In/Near [drab setting]  (weight ×1)
        { rng in
            let preps = ["Through", "In", "Above", "Beyond", "Near", "Outside", "Beside"]
            let prep  = preps[rng.nextInt(upperBound: preps.count)]
            let s     = drabSettings[rng.nextInt(upperBound: drabSettings.count)]
            return "\(prep) \(s)"
        },

        // 10. Fake French / faux-European  (weight ×1)
        { rng in
            let fr = frenchWords[rng.nextInt(upperBound: frenchWords.count)]
            let tg = frenchTargets[rng.nextInt(upperBound: frenchTargets.count)]
            return "\(fr) \(tg)"
        },

        // 11. Loscil-style neologism  (weight ×1)
        { rng in neologisms[rng.nextInt(upperBound: neologisms.count)] },

        // 12. Light + mundane surface  (weight ×1)
        { rng in
            let lc = lightConditions[rng.nextInt(upperBound: lightConditions.count)]
            let ms = mundaneSurfaces[rng.nextInt(upperBound: mundaneSurfaces.count)]
            return "\(lc) \(ms)"
        },

        // 13. Philosophical opening + deflating event  (weight ×1)
        { rng in
            let op = philosophicalOpeners[rng.nextInt(upperBound: philosophicalOpeners.count)]
            let ev = philosophicalEvents[rng.nextInt(upperBound: philosophicalEvents.count)]
            return "\(op) \(ev)"
        },

        // 14a. Craven Faults — terse geological single word (±roman numeral)  (weight ×2)
        { rng in
            let term = cravenFaultsTerms[rng.nextInt(upperBound: cravenFaultsTerms.count)]
            if rng.nextInt(upperBound: 3) == 0 {
                let numerals = ["II", "III", "IV", "V", "VI"]
                return "\(term) \(numerals[rng.nextInt(upperBound: numerals.count)])"
            }
            return term
        },
        { rng in
            let term = cravenFaultsTerms[rng.nextInt(upperBound: cravenFaultsTerms.count)]
            if rng.nextInt(upperBound: 3) == 0 {
                let numerals = ["II", "III", "IV", "V", "VI"]
                return "\(term) \(numerals[rng.nextInt(upperBound: numerals.count)])"
            }
            return term
        },

        // 14b. Craven Faults "X & Y" compound  (weight ×1)
        { rng in
            let geo   = cravenFaultsTerms[rng.nextInt(upperBound: cravenFaultsTerms.count)]
            let admin = cravenAdminNouns[rng.nextInt(upperBound: cravenAdminNouns.count)]
            return "\(geo) & \(admin)"
        },

        // 15. JMJ concept + mundane deflator  (weight ×3)
        { rng in
            let concept  = jmjConcepts[rng.nextInt(upperBound: jmjConcepts.count)]
            let deflator = jmjDeflators[rng.nextInt(upperBound: jmjDeflators.count)]
            return "\(concept) \(deflator)"
        },
        { rng in
            let concept  = jmjConcepts[rng.nextInt(upperBound: jmjConcepts.count)]
            let deflator = jmjDeflators[rng.nextInt(upperBound: jmjDeflators.count)]
            return "\(concept) \(deflator)"
        },
        { rng in
            let concept  = jmjConcepts[rng.nextInt(upperBound: jmjConcepts.count)]
            let deflator = jmjDeflators[rng.nextInt(upperBound: jmjDeflators.count)]
            return "\(concept) \(deflator)"
        },

        // 16. Fake scale name + fake musical term  (weight ×3)
        { rng in
            let scale = fakeScaleNames[rng.nextInt(upperBound: fakeScaleNames.count)]
            let term  = fakeMusicalTerms[rng.nextInt(upperBound: fakeMusicalTerms.count)]
            return "\(scale) \(term)"
        },
        { rng in
            let scale = fakeScaleNames[rng.nextInt(upperBound: fakeScaleNames.count)]
            let term  = fakeMusicalTerms[rng.nextInt(upperBound: fakeMusicalTerms.count)]
            return "\(scale) \(term)"
        },
        { rng in
            let scale = fakeScaleNames[rng.nextInt(upperBound: fakeScaleNames.count)]
            let term  = fakeMusicalTerms[rng.nextInt(upperBound: fakeMusicalTerms.count)]
            return "\(scale) \(term)"
        },

        // 17. Tech/SaaS grief — three sub-formats  (weight ×3)

        // 17a. [Classical form] for/from [tech tragedy] — "Suite for a SaaS Funeral"
        { rng in
            let form   = classicalForms[rng.nextInt(upperBound: classicalForms.count)]
            let trag   = techTragedies[rng.nextInt(upperBound: techTragedies.count)]
            let prep   = rng.nextInt(upperBound: 3) == 0 ? "from" : "for"
            return "\(form) for \(prep == "for" ? "a" : "the") \(trag)"
        },

        // 17b. [Emotion] of a [tech victim] — "Tears of a SaaS Investor"
        { rng in
            let grief  = techGriefNouns[rng.nextInt(upperBound: techGriefNouns.count)]
            let victim = techVictims[rng.nextInt(upperBound: techVictims.count)]
            return "\(grief) of a \(victim)"
        },

        // 17c. [Event] in [tech place] — "Funeral in Silicon Valley"
        { rng in
            let events = ["Funeral", "Wake", "Merger", "Pivot", "Reorg", "Down Round",
                          "Liquidation Event", "Soft Landing", "Strategic Reset"]
            let event  = events[rng.nextInt(upperBound: events.count)]
            let place  = techPlaces[rng.nextInt(upperBound: techPlaces.count)]
            return "\(event) in \(place)"
        },

        // 17d. "The [AI entity] [arrangement word]" — "The Claude Arrangements"  (weight ×1)
        { rng in
            let entity = aiEntities[rng.nextInt(upperBound: aiEntities.count)]
            let word   = aiArrangementWords[rng.nextInt(upperBound: aiArrangementWords.count)]
            return "The \(entity) \(word)"
        },

        // 17e. "[Classical form] for [AI entity or tragedy]"  (weight ×2)
        // — "Arias for ChatGPT", "Sonata for a Failed AI Pivot"
        { rng in
            let form = classicalForms[rng.nextInt(upperBound: classicalForms.count)]
            if rng.nextInt(upperBound: 2) == 0 {
                let entity = aiEntities[rng.nextInt(upperBound: aiEntities.count)]
                return "\(form) for \(entity)"
            } else {
                let trag = aiTragedies[rng.nextInt(upperBound: aiTragedies.count)]
                return "\(form) for \(trag)"
            }
        },
        { rng in
            let form = classicalForms[rng.nextInt(upperBound: classicalForms.count)]
            if rng.nextInt(upperBound: 2) == 0 {
                let entity = aiEntities[rng.nextInt(upperBound: aiEntities.count)]
                return "\(form) for \(entity)"
            } else {
                let trag = aiTragedies[rng.nextInt(upperBound: aiTragedies.count)]
                return "\(form) for \(trag)"
            }
        },
    ]
}

// MARK: - Ambient Zen titles

/// Ambient Zen's own titles: gentle jokes on Brian Eno's ambient work, with extra airport humour
/// because Zack often plays Zudio while travelling (2026-11-21). Four families:
///   1. Music for [somewhere]  — Music for Layovers, Music for Rebooking
///   2. Eno spoofs             — Thursday Nap, Another Beige Room, Neroli Ravioli
///   3. Place + fraction       — Gate 1/1, United Delay 2/1, 1/1 (Decaf), after Airports' 1/1
///   4. Oblique Strategies     — Honor Thy Nap, Gardening, Not Art
/// Every title is at most `maxLength` characters so it isn't truncated. The title is the last
/// draw on the song's main stream, so no note depends on it.
struct AmbientZenTitleGenerator {

    static let maxLength = 19

    static func generate(rng: inout SeededRNG) -> String {
        let roll = rng.nextDouble()
        let title: String
        if roll < 0.30 {
            title = "Music for " + pick(musicForPlaces, &rng)
        } else if roll < 0.65 {
            title = pick(spoofs, &rng)
        } else if roll < 0.85 {
            if rng.nextDouble() < 0.12 {
                title = pick(fractionSpecials, &rng)
            } else {
                // A quarter of the time an odd number in place of Airports' fractions (Zack,
                // 2026-11-21), only one that fits after the place.
                let place = pick(fractionPlaces, &rng)
                let room  = maxLength - place.count - 1
                let odd   = oddFractions.filter { $0.count <= room }
                let useOdd = rng.nextDouble() < 0.25 && !odd.isEmpty
                title = place + " " + (useOdd ? pick(odd, &rng) : pick(fractions, &rng))
            }
        } else {
            title = pick(obliqueTwists, &rng)
        }
        return title.count <= maxLength ? title : "Music for Layovers"
    }

    private static func pick(_ list: [String], _ rng: inout SeededRNG) -> String {
        list[rng.nextInt(upperBound: list.count)]
    }

    // 1. After Music for Airports. Each fits "Music for " + place in 19 characters (place <= 9).
    static let musicForPlaces = [
        "Carports", "USB Ports", "Layovers", "Lobbies", "Gate 23", "Elevators", "Dentists", "Baggage",
        "Naps", "Hold", "Parking", "Delays", "Rebooking", "Standby", "Upgrades", "Gate C17",
        "Seat 23C", "Seat 37E", "Boarding", "Tarmacs", "Red-Eyes", "TSA Lines", "Jet Lag",
        "Group 6", "Customs", "Carousels", "Gate B12", "Group 5", "Pre-Check",
    ]

    // 2. One Eno title bent each, then Eno-ish jokes that bend no title (Zack, 2026-11-22).
    static let spoofs = [
        "Discreet Snacks",      // Discreet Music
        "Thursday Nap",         // Thursday Afternoon
        "Another Beige Room",   // Another Green World
        "Before & After Tea",   // Before and After Science
        "On Hold",              // On Land
        "Taking Tiger Naps",    // Taking Tiger Mountain
        "Here Come the Snooze", // Here Come the Warm Jets
        "Plateaux of Mild",     // The Plateaux of Mirror
        "Luxolite",             // Lux
        "Apollo Snooze",        // Apollo
        "Oat Milk Soup",        // Small Craft on a Milk Sea
        "Ascent (Escalator)",   // An Ending (Ascent)
        "Dunwich Beach Towel",  // Dunwich Beach, Autumn, 1960
        "Ambient 1½",           // Ambient 1
        "Reflection (Glare)",   // Reflection
        "By The Luggage Carousel",   // By This River
        "Under Fluorescents",   // Under Stars
        "Lantern Mall",         // Lantern Marsh
        "Fickle Wi-Fi",         // Fickle Sun
        "Music for Thinkpads",  // Music for Thinking
        "4th World Problems",
        "Mild Ambient Peril",
        "Another Day in Notting Hill",
        "Another Week in Stroud",
        "And Then So Loud",
        "Slow Release Tablet",
        "Low Battery Hymn",
        "Nothing Much Occurs",
        "Done With Lunch",
        "Another Damp Day",
        "Another Green Tea",
        "Generative Nap",
        "Fog Machine Repair",
        "Bloom In Hell"
    ].filter { $0.count <= maxLength }

    // 3. After Music for Airports' 1/1, 1/2, 2/1 and 2/2.
    static let fractionPlaces = [
        "Gate", "Lounge", "Carport", "Terminal", "Car Wash", "Baggage", "Security", "Layover",
        "Tarmac", "Jet Bridge", "Concourse B", "Seat 23C", "FAA Shutdown", "United Delay",
        "Delta Delay", "Premier 1K", "Cancelled", "Rebooked", "Gate Change", "Standby",
        "Boarding", "Red-Eye", "Upgrade List", "Diverted", "Holding",
    ]
    static let fractions = ["1/1", "1/2", "2/1", "2/2"]
    static let oddFractions = [
        "1/37", "42/634", "1.31459", "7/11", "24/7", "1/0", "0/0", "2/3.5", "π/2", "1/∞", "13/8", "7/8",
        "86/1", "1.0001", "3/1-ish", "9¾", "0.999…", "10/6", "221B", "867-5309",
    ]
    static let fractionSpecials = [
        "1/1 (Decaf)", "2/1 (Oat Milk)", "1/2 (Half-Caf)", "2/2 (Dry)", "1/1 (Delayed)",
    ]

    // 4. Oblique Strategies, Eno and Peter Schmidt's card deck, and Eno's sayings.
    static let obliqueTwists = [
        "Honor Thy Nap", "Use an Old Idea", "Do Nothing Longer", "Gardening, Not Art",
        "Emphasise the Naps", "Repetition Is Fine", "Ask Your Mother", "Eschew Obfuscation", "Add All The Things", "None Of The Above", "Melody As Rhythm", "Rhythm As Melody", "Chords As Knowledge", "Code Is Music", "Love Is Not Random", "Loops Are Not Music", "Scales Not Needed", "Add More Drones","Add Sus4♭9 Chords",
        "Only One Element", "Water Flowing", "Discard an Axiom", "Go Slowly All Over",
    ].filter { $0.count <= maxLength }
}

// MARK: - Ambient Zen Tomba titles

/// Titles for songs on AMB-PADS-017 Tomba Drone, so they read apart from the other Zen songs
/// (Zack, 2026-12-09). The Zen title shapes with "drone" in the joke:
///   1. Drones for [place]  — Drones for Dentists, Drones for Layovers (reuses Zen's places)
///   2. Drone spoofs        — Discreet Drones, Another Beige Hum, Taking Tiger Drones
///   3. Place + fraction    — Gate 1/1 or Gate Drone 1/1
///   4. Oblique Strategies  — Add More Drones, Only One Element
/// Every title is at most `maxLength` characters. The title is the last draw on the song's main
/// stream, so no note depends on it.
struct AmbientZenTombaTitleGenerator {

    static let maxLength = AmbientZenTitleGenerator.maxLength

    static func generate(rng: inout SeededRNG) -> String {
        let roll = rng.nextDouble()
        let title: String
        if roll < 0.45 {
            title = "Drones for " + pick(dronePlaces, &rng)
        } else if roll < 0.70 {
            title = pick(spoofs, &rng)
        } else if roll < 0.90 {
            let place = pick(AmbientZenTitleGenerator.fractionPlaces, &rng)
            let fraction = pick(AmbientZenTitleGenerator.fractions, &rng)
            let withDrone = place + " Drone " + fraction
            title = (rng.nextDouble() < 0.5 && withDrone.count <= maxLength) ? withDrone : place + " " + fraction
        } else {
            title = pick(obliqueTwists, &rng)
        }
        return title.count <= maxLength ? title : "Drones for Layovers"
    }

    private static func pick(_ list: [String], _ rng: inout SeededRNG) -> String {
        list[rng.nextInt(upperBound: list.count)]
    }

    // "Drones for " is 11 characters, so a place is at most 8.
    static let dronePlaces = AmbientZenTitleGenerator.musicForPlaces.filter { "Drones for ".count + $0.count <= maxLength }

    static let spoofs = [
        "Discreet Drones",       // Discreet Music
        "Another Beige Hum",     // Another Green World
        "Here Come the Hum",     // Here Come the Warm Jets
        "Plateaux of Drone",     // The Plateaux of Mirror
        "Lux Drone",             // Lux
        "Oat Milk Tone",        // Small Craft on a Milk Sea
        "Dunwich Drone",         // Dunwich Beach, Autumn, 1960
        "Drone 1½",              // Ambient 1
        "Another Green Drone",   // Another Green World
        "Low Battery Drone",
        "Slow Release Drone",
        "Fog Machine Hum",
        "Hold That Note",
        "Nothing Much Drones",
        "Plead the Fifth",       // open fifths; also a joke
        "A Hard Day's Drone",    // A Hard Day's Night
        "Drone Sweet Drone",     // Home Sweet Home
        "Stairway to Hum",       // Stairway to Heaven
        "Hotel Droneifornia",    // Hotel California
        "Wish You Were Hum",     // Wish You Were Here
        "Drone Ranger",          // The Lone Ranger
        "Drones on a Plane",     // Snakes on a Plane
        "Space Droneity",        // Space Oddity
        "Paint It Beige",        // Paint It Black
        "Riders on the Drone",   // Riders on the Storm
        "Whole Lotta Hum",       // Whole Lotta Love
        "Ziggy Stardrone",       // Ziggy Stardust
        "Let It Drone",          // Let It Be
        "Hey Drone",             // Hey Jude
        "Sweet Drone Alabama",   // Sweet Home Alabama
        "Hum Is All You Need",   // All You Need Is Love
    ].filter { $0.count <= maxLength }

    static let obliqueTwists = [
        "Add More Drones", "Only One Element", "Do Nothing Longer", "Drone Slowly All Over",
        "Repetition Is Fine", "Coffee Flowing", "Honor Thy Drone", "One Note Is Plenty",
        "Hold the Note",
    ].filter { $0.count <= maxLength }
}
