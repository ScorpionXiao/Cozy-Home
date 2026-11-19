import Foundation

/// Every sound in the game, made in code: no audio files needed.
///
/// Instruments are a few decaying sine partials (pluck, music box, marimba, electric piano, harp,
/// bass, wood block) plus filtered noise (shaker, brush, swishes, thuds). Effects are short mixes of
/// those; music is played from a chord chart by `song(_:)` and rendered as a seamless loop.
///
/// Everything is mono at 22,050 Hz, which suits the soft lo-fi sound and keeps memory small.
/// Real recordings can replace any sound later: see `Sound` (a file with the same name wins).
enum Synth {
    static let rate: Double = 22_050

    // MARK: - Building blocks

    static func hz(_ midi: Int) -> Double { 440 * pow(2, Double(midi - 69) / 12) }

    /// One sine partial with an exponential decay, added into `out` from `start`.
    /// Uses the sine recurrence, so there's no sin() per sample.
    private static func addPartial(_ out: inout [Float], start: Int = 0, freq: Double, amp: Double,
                                   decay: Double, attack: Double) {
        guard freq > 0, freq < rate * 0.45, start < out.count else { return }
        let w = 2 * Double.pi * freq / rate
        let c = 2 * cos(w)
        var s1 = 0.0, s2 = -sin(w)
        let k = exp(-1 / (max(decay, 0.001) * rate))
        let atk = max(1, Int(attack * rate))
        var env = amp
        var i = 0
        while start + i < out.count {
            var a = env
            if i < atk { a *= Double(i) / Double(atk) }
            out[start + i] += Float(a * s1)
            let s0 = c * s1 - s2
            s2 = s1
            s1 = s0
            env *= k
            if env < 0.0002 { break }
            i += 1
        }
    }

    /// A struck or plucked note: partials as (frequency ratio, amplitude, decay seconds).
    static func struck(_ freq: Double, _ parts: [(Double, Double, Double)], attack: Double = 0.003) -> [Float] {
        let longest = parts.map(\.2).max() ?? 0.5
        var out = [Float](repeating: 0, count: Int(min(longest * 6, 4) * rate))
        for (ratio, amp, decay) in parts {
            addPartial(&out, freq: freq * ratio, amp: amp, decay: decay, attack: attack)
        }
        return out
    }

    /// A held note (whistle, flute) with soft attack, gentle vibrato and release.
    static func held(_ freq: Double, seconds: Double, vibrato: Double = 0.006) -> [Float] {
        let n = Int((seconds + 0.15) * rate)
        var out = [Float](repeating: 0, count: n)
        let attack = 0.05 * rate, hold = seconds * rate, release = 0.15 * rate
        var phase = 0.0
        for i in 0..<n {
            let t = Double(i)
            let env = t < attack ? t / attack : (t < hold ? 1 : max(0, 1 - (t - hold) / release))
            let f = freq * (1 + vibrato * sin(2 * Double.pi * 5 * t / rate) * min(1, t / (0.3 * rate)))
            phase += 2 * Double.pi * f / rate
            out[i] = Float(env * (sin(phase) + 0.12 * sin(2 * phase)))
        }
        return out
    }

    /// A pitch glide (pops, boops, thumps).
    static func sweep(from f0: Double, to f1: Double, seconds: Double, decay: Double, attack: Double = 0.002) -> [Float] {
        let n = Int(seconds * rate)
        var out = [Float](repeating: 0, count: n)
        var phase = 0.0
        let atk = attack * rate
        for i in 0..<n {
            let t = Double(i) / Double(max(n - 1, 1))
            let f = f0 * pow(f1 / f0, t)
            phase += 2 * Double.pi * f / rate
            let ti = Double(i)
            let env = (ti < atk ? ti / atk : 1) * exp(-ti / (decay * rate))
            out[i] = Float(env * sin(phase))
        }
        return out
    }

    /// Filtered noise. The low-pass cutoff can glide (swishes, zips); `high` removes rumble.
    static func noise(seconds: Double, low: (Double, Double) = (8000, 8000), high: Double = 0,
                      attack: Double = 0.002, decay: Double = 0.05, seed: UInt32 = 1) -> [Float] {
        let n = Int(seconds * rate)
        var out = [Float](repeating: 0, count: n)
        var x = seed &* 2_654_435_761 | 1
        var lp = 0.0, hp = 0.0
        let ah = high > 0 ? 1 - exp(-2 * Double.pi * high / rate) : 0
        let atk = attack * rate
        for i in 0..<n {
            x ^= x << 13; x ^= x >> 17; x ^= x << 5
            let white = Double(x) / Double(UInt32.max) * 2 - 1
            let t = Double(i) / Double(max(n - 1, 1))
            let cutoff = low.0 * pow(low.1 / low.0, t)
            lp += (1 - exp(-2 * Double.pi * cutoff / rate)) * (white - lp)
            hp += ah * (lp - hp)
            let ti = Double(i)
            let env = (ti < atk ? ti / atk : exp(-(ti - atk) / (decay * rate)))
            out[i] = Float((lp - (high > 0 ? hp : 0)) * env)
        }
        return out
    }

    /// Mixes sounds at times (seconds) with gains.
    static func mix(_ seconds: Double, _ parts: [([Float], Double, Float)]) -> [Float] {
        var out = [Float](repeating: 0, count: Int(seconds * rate))
        for (s, at, gain) in parts { add(s, into: &out, at: Int(at * rate), gain: gain) }
        return out
    }

    private static func add(_ s: [Float], into out: inout [Float], at start: Int, gain: Float) {
        guard start < out.count else { return }
        let n = min(s.count, out.count - start)
        for i in 0..<max(n, 0) { out[start + i] += s[i] * gain }
    }

    // MARK: - Instruments

    enum Instrument { case pluck, uke, musicBox, glock, marimba, ePiano, harp, bass, popBass, whistle }

    static func note(_ inst: Instrument, _ midi: Int, seconds: Double = 0.5) -> [Float] {
        let f = hz(midi)
        switch inst {
        case .pluck:    return struck(f, [(1, 1, 0.55), (2, 0.5, 0.3), (3, 0.28, 0.18), (4, 0.14, 0.12), (5, 0.07, 0.08)], attack: 0.002)
        case .uke:      return struck(f, [(1, 1, 0.3), (2, 0.6, 0.2), (3, 0.4, 0.12), (4, 0.22, 0.08), (6, 0.1, 0.05)], attack: 0.0015)
        case .glock:    return struck(f, [(1, 1, 0.7), (2.76, 0.35, 0.25), (5.4, 0.15, 0.1)], attack: 0.0008)
        case .musicBox: return struck(f, [(1, 1, 0.9), (2, 0.2, 0.4), (2.76, 0.3, 0.3), (5.4, 0.12, 0.12)], attack: 0.001)
        case .marimba:  return struck(f, [(1, 1, 0.35), (4, 0.25, 0.06), (10, 0.05, 0.02)], attack: 0.002)
        case .ePiano:   return struck(f, [(1, 1, 0.9), (2, 0.25, 0.45), (3, 0.08, 0.25), (7, 0.03, 0.05)], attack: 0.006)
        case .harp:     return struck(f, [(1, 1, 1.0), (2, 0.4, 0.5), (3, 0.2, 0.3), (4, 0.08, 0.2)], attack: 0.003)
        case .bass:     return struck(f, [(1, 1, 0.5), (2, 0.3, 0.25), (3, 0.1, 0.12)], attack: 0.006)
        case .popBass:  return struck(f, [(1, 1, 0.22), (2, 0.35, 0.12), (3, 0.12, 0.06)], attack: 0.004)
        case .whistle:  return held(f, seconds: seconds)
        }
    }

    static func bell(_ midi: Int, decay: Double = 1) -> [Float] {
        struck(hz(midi), [(1, 1, 1.1 * decay), (2, 0.25, 0.5 * decay), (2.76, 0.35, 0.4 * decay), (5.4, 0.15, 0.18 * decay)], attack: 0.001)
    }

    static func wood(_ freq: Double) -> [Float] {
        struck(freq, [(1, 1, 0.035), (2.7, 0.45, 0.018)], attack: 0.0005)
    }

    static func thump(_ freq: Double = 140) -> [Float] {
        let body = sweep(from: freq, to: freq * 0.6, seconds: 0.18, decay: 0.045)
        let click = noise(seconds: 0.04, low: (2500, 1200), decay: 0.008, seed: 7)
        return mix(0.2, [(body, 0, 1), (click, 0, 0.4)])
    }

    static func kick() -> [Float] { sweep(from: 110, to: 45, seconds: 0.25, decay: 0.08) }

    /// A soft hand clap: three quick bursts, the last one rings a little.
    static func clap(seed: UInt32 = 5) -> [Float] {
        func burst(_ s: UInt32, _ d: Double) -> [Float] { noise(seconds: 0.12, low: (5000, 2500), high: 900, attack: 0.001, decay: d, seed: s) }
        return mix(0.14, [(burst(seed, 0.006), 0, 0.8), (burst(seed &+ 1, 0.006), 0.009, 0.8), (burst(seed &+ 2, 0.035), 0.018, 1)])
    }

    static func shaker(_ gain: Float = 1, seed: UInt32 = 3) -> [Float] {
        noise(seconds: 0.07, low: (9500, 9500), high: 4500, attack: 0.004, decay: 0.018, seed: seed).map { $0 * gain }
    }

    // MARK: - Effects (ids match the audio plan doc)

    /// `id` may end in "#1"…"#2" for a slightly different take of the same sound.
    /// Loudness is capped: jingles at 0.6, everything else at 0.45 (music sits under both).
    static func effect(_ id: String) -> [Float]? {
        guard let s = rawEffect(id) else { return nil }
        let cap: Float = id.hasPrefix("jg_") ? 0.6 : 0.45
        let peak = s.reduce(Float(0)) { max($0, abs($1)) }
        return peak > cap ? s.map { $0 * cap / peak } : s
    }

    private static func rawEffect(_ id: String) -> [Float]? {
        let parts = id.split(separator: "#")
        let name = String(parts[0])
        let take = parts.count > 1 ? Int(parts[1]) ?? 0 : 0
        let p = [1.0, 1.06, 0.94][take % 3]        // pitch of this take

        switch name {
        // Interface
        case "ui_tab":
            return mix(0.08, [(noise(seconds: 0.04, low: (7000, 5000), high: 2500, decay: 0.01), 0, 0.25),
                              (wood(2200 * p), 0, 0.08)])
        case "ui_pop":
            return mix(0.1, [(sweep(from: 380 * p, to: 900 * p, seconds: 0.08, decay: 0.03), 0, 0.3)])
        case "ui_back":
            return mix(0.1, [(sweep(from: 700, to: 380, seconds: 0.09, decay: 0.035), 0, 0.25)])
        case "ui_enter":
            return mix(1.2, [(wood(520), 0, 0.25), (bell(79), 0.04, 0.22), (bell(84), 0.12, 0.25)])
        case "ui_confirm":
            return mix(1.4, [(bell(76), 0, 0.2), (note(.pluck, 76), 0, 0.25),
                             (bell(79), 0.07, 0.2), (note(.pluck, 79), 0.07, 0.25),
                             (bell(84), 0.14, 0.25), (note(.pluck, 84), 0.14, 0.3)])
        case "ui_card":
            return mix(0.15, [(wood(440), 0, 0.4), (noise(seconds: 0.03, low: (5000, 3000), high: 1500, decay: 0.008), 0, 0.15)])
        case "ui_copy":
            return mix(0.14, [(noise(seconds: 0.12, low: (9000, 6000), high: 3000, attack: 0.02, decay: 0.03), 0, 0.3)])
        case "ui_digit1", "ui_digit2", "ui_digit3", "ui_digit4":
            let step = Int(name.suffix(1)) ?? 1
            return mix(0.15, [(wood(hz([84, 86, 88, 91][step - 1])), 0, 0.35)])
        case "ui_found":
            return mix(1.3, [(bell(84), 0, 0.25), (bell(91), 0.1, 0.28)])
        case "ui_error":
            return mix(0.7, [(note(.marimba, 64), 0, 0.45), (note(.marimba, 60), 0.12, 0.45)])
        case "ui_warn":
            return mix(0.5, [(note(.marimba, 57), 0, 0.5)])
        case "ui_coach":
            return mix(1.0, [(bell(81, decay: 0.7), 0, 0.18)])
        case "ui_sheet_up":
            return mix(0.22, [(noise(seconds: 0.2, low: (1500, 6000), high: 300, attack: 0.07, decay: 0.06), 0, 0.22)])
        case "ui_sheet_down":
            return mix(0.22, [(noise(seconds: 0.2, low: (6000, 1500), high: 300, attack: 0.03, decay: 0.07), 0, 0.22)])
        case "ui_swipe":
            return mix(0.26, [(noise(seconds: 0.25, low: (1200, 5000), high: 500, attack: 0.09, decay: 0.07, seed: 11), 0, 0.22)])
        case "ui_dice":         // a little rattle for the "surprise me" dice
            return mix(0.3, [(wood(1500 * p), 0, 0.3), (wood(1900 * p), 0.05, 0.25), (wood(1300 * p), 0.11, 0.3), (wood(1700 * p), 0.19, 0.2)])
        case "ui_save":         // a small "kept": a name saved, the guide finished
            return mix(0.9, [(note(.marimba, 79), 0, 0.3), (bell(84, decay: 0.5), 0.08, 0.18)])

        // Short jingles (the E–G–C motif)
        case "jg_planted":
            var s: [([Float], Double, Float)] = []
            for (i, m) in [72, 76, 79, 84].enumerated() {
                s.append((note(.pluck, m), Double(i) * 0.12, 0.3)); s.append((bell(m + 12), Double(i) * 0.12, 0.12))
            }
            for (i, m) in [60, 64, 67, 72].enumerated() { s.append((note(.pluck, m), 0.5 + Double(i) * 0.015, 0.25)) }
            for (i, m) in [88, 91, 96].enumerated() { s.append((bell(m, decay: 0.8), 0.62 + Double(i) * 0.08, 0.12)) }
            s.append((shaker(0.6), 0.5, 1)); s.append((shaker(0.4, seed: 5), 0.62, 1))
            return mix(3, s)
        case "jg_movein":
            var s: [([Float], Double, Float)] = []
            for (i, m) in [72, 76, 79, 84].enumerated() { s.append((bell(m), Double(i) * 0.1, 0.2)) }
            s.append((bell(88), 0.55, 0.28)); s.append((bell(84), 0.85, 0.28))      // ding-dong
            return mix(2.6, s)
        case "jg_buy":
            var s: [([Float], Double, Float)] = [(bell(79), 0, 0.24), (bell(84), 0.1, 0.28)]
            for (i, f) in [2900.0, 3400, 3100, 3700].enumerated() {
                s.append((struck(f, [(1, 1, 0.12), (1.5, 0.4, 0.06)]), 0.22 + Double(i) * 0.06, 0.12))
            }
            return mix(1.4, s)
        case "jg_win":
            var s: [([Float], Double, Float)] = []
            for (i, m) in [76, 79, 84].enumerated() {
                s.append((note(.pluck, m), Double(i) * 0.14, 0.3)); s.append((bell(m), Double(i) * 0.14, 0.18))
            }
            for (i, f) in [3000.0, 3500, 3200, 3800, 3300].enumerated() {
                s.append((struck(f, [(1, 1, 0.12), (1.5, 0.4, 0.06)]), 0.45 + Double(i) * 0.06, 0.1))
            }
            return mix(2, s)

        // World
        case "sfx_plant":
            return mix(0.9, [(noise(seconds: 0.12, low: (900, 600), decay: 0.05, seed: 21), 0, 0.5),
                             (noise(seconds: 0.12, low: (900, 600), decay: 0.05, seed: 22), 0.16, 0.45),
                             (sweep(from: 300, to: 900, seconds: 0.5, decay: 0.3, attack: 0.08), 0.3, 0.18)])
        case "sfx_ladder":
            return mix(0.9, (0..<4).map { (thump(150 + Double($0 % 2) * 25), Double($0) * 0.18, Float(0.5)) })
        case "sfx_door_open":
            return mix(0.7, [(wood(1300), 0, 0.15),
                             (noise(seconds: 0.25, low: (800, 2500), high: 200, attack: 0.06, decay: 0.08, seed: 31), 0.03, 0.18),
                             (thump(120), 0.28, 0.35), (thump(130), 0.46, 0.3)])
        case "sfx_door_close":
            return mix(0.3, [(thump(105), 0, 0.5), (wood(950), 0.02, 0.15)])
        case "sfx_knock":
            return mix(0.4, [(thump(190), 0, 0.45), (thump(200), 0.16, 0.45)])

        // Decorating
        case "deco_on":
            return mix(0.32, [(noise(seconds: 0.25, low: (2000, 8000), high: 1500, attack: 0.02, decay: 0.12, seed: 41), 0, 0.22),
                              (wood(1600), 0.25, 0.15)])
        case "deco_off":
            return mix(0.3, [(noise(seconds: 0.22, low: (8000, 2000), high: 1500, attack: 0.01, decay: 0.08, seed: 42), 0, 0.2)])
        case "deco_lift":
            return mix(0.08, [(sweep(from: 300 * p, to: 620 * p, seconds: 0.07, decay: 0.03), 0, 0.28)])
        case "deco_tick":
            return mix(0.05, [(wood(1400 * p), 0, 0.14)])
        case "deco_blocked":
            return mix(0.25, [(struck(170, [(1, 1, 0.08), (2, 0.3, 0.04)], attack: 0.01), 0, 0.42)])
        case "deco_place":
            return mix(0.25, [(struck(230 * p, [(1, 1, 0.07), (2, 0.4, 0.04), (3.1, 0.15, 0.02)], attack: 0.001), 0, 0.5),
                              (noise(seconds: 0.03, low: (3000, 1500), decay: 0.008, seed: UInt32(take + 51)), 0, 0.2)])
        case "deco_return":
            return mix(0.2, [(sweep(from: 600, to: 300, seconds: 0.12, decay: 0.05), 0, 0.15),
                             (noise(seconds: 0.15, low: (5000, 1500), high: 600, attack: 0.03, decay: 0.05, seed: 61), 0, 0.15)])
        case "deco_flip":
            return mix(0.14, [(noise(seconds: 0.04, low: (8000, 5000), high: 3000, decay: 0.015, seed: 71), 0, 0.3),
                              (noise(seconds: 0.04, low: (8000, 5000), high: 3000, decay: 0.015, seed: 72), 0.06, 0.25)])
        case "deco_putaway":
            return mix(0.25, [(noise(seconds: 0.15, low: (600, 300), decay: 0.06, seed: 81), 0, 0.6),
                              (sweep(from: 120, to: 70, seconds: 0.14, decay: 0.05), 0, 0.4)])
        case "deco_space":
            return mix(1.4, [84, 86, 88, 91, 93, 96].enumerated().map { (bell($0.element, decay: 0.7), Double($0.offset) * 0.06, Float(0.16)) })

        // Store
        case "shop_open":
            let ring = mix(0.6, [(struck(2093, [(1, 1, 0.35), (1.34, 0.6, 0.25), (2.1, 0.3, 0.12)]), 0, 1)])
            return mix(1, [(ring, 0, 0.2), (ring, 0.09, 0.15), (ring, 0.18, 0.1)])

        default:                // the mini-games and the café (SynthActivities.swift)
            return activityEffect(name, take: take, p: p)
        }
    }

    // MARK: - Music

    struct Chord {
        var root: Int           // semitones above the key
        var tones: [Int]        // semitones above the root
        static func maj(_ r: Int) -> Chord { Chord(root: r, tones: [0, 4, 7]) }
        static func min(_ r: Int) -> Chord { Chord(root: r, tones: [0, 3, 7]) }
        static func maj7(_ r: Int) -> Chord { Chord(root: r, tones: [0, 4, 7, 11]) }
        static func min7(_ r: Int) -> Chord { Chord(root: r, tones: [0, 3, 7, 10]) }
        static func dom7(_ r: Int) -> Chord { Chord(root: r, tones: [0, 4, 7, 10]) }
    }

    enum Comp { case arpeggio, strum, oomPah, offbeat }
    enum Bass { case roots, bounce, walking }
    enum Drums { case none, shaker, pop, brush }

    struct Song {
        var bpm: Double
        var key: Int                    // MIDI note of the tonic, around C4 (60)
        var chords: [Chord]             // one per bar, repeated
        var comp: Comp
        var compSound: Instrument
        var compUp = 0                  // octaves above the key for the accompaniment
        var lead: Instrument
        var leadDensity: Double         // 0…1, how busy the tune is
        var swing = 0.0                 // 0 = straight eighths, 1 = full shuffle (the bouncy feel)
        var bass: Bass = .bounce
        var drums: Drums = .none
        var sparkle: Instrument? = nil  // doubles the tune an octave up the second time round
        var birds = false
        var seed: UInt64
    }

    /// The chord charts, one per track. All major-key, bouncy and light: cheerful, never pushy.
    static func chart(_ name: String) -> Song? {
        switch name {
        case "title":   return Song(bpm: 108, key: 60, chords: [.maj(0), .maj(7), .min(9), .maj(5)],
                                    comp: .oomPah, compSound: .pluck, lead: .glock, leadDensity: 0.45, swing: 0.35,
                                    drums: .shaker, sparkle: .musicBox, seed: 11)
        case "tree":    return Song(bpm: 112, key: 67, chords: [.maj(0), .maj(5), .maj(0), .maj(7)],
                                    comp: .strum, compSound: .uke, lead: .whistle, leadDensity: 0.5, swing: 0.5,
                                    drums: .pop, sparkle: .glock, birds: true, seed: 23)
        case "deck":    return Song(bpm: 118, key: 62, chords: [.maj(0), .maj(7), .min(9), .maj(5)],
                                    comp: .strum, compSound: .uke, lead: .marimba, leadDensity: 0.55, swing: 0.25,
                                    drums: .pop, sparkle: .glock, seed: 37)
        case "cafe":    return Song(bpm: 104, key: 65, chords: [.maj7(0), .min7(9), .min7(2), .dom7(7)],
                                    comp: .oomPah, compSound: .ePiano, lead: .musicBox, leadDensity: 0.45, swing: 0.6,
                                    bass: .walking, drums: .brush, sparkle: .glock, seed: 41)
        case "nook":    return Song(bpm: 96, key: 60, chords: [.maj(5), .maj(7), .maj(0), .min(9)],
                                    comp: .arpeggio, compSound: .harp, lead: .musicBox, leadDensity: 0.35, swing: 0.3,
                                    bass: .roots, drums: .shaker, seed: 53)
        case "bedroom": return Song(bpm: 100, key: 65, chords: [.maj(0), .min(9), .maj(5), .maj(7)],
                                    comp: .arpeggio, compSound: .pluck, lead: .glock, leadDensity: 0.4, swing: 0.4,
                                    drums: .shaker, sparkle: .musicBox, seed: 67)
        case "store":   return Song(bpm: 124, key: 60, chords: [.maj(0), .maj(5), .maj(7), .maj(0)],
                                    comp: .offbeat, compSound: .marimba, lead: .glock, leadDensity: 0.55, swing: 0.25,
                                    drums: .pop, sparkle: .marimba, seed: 79)
        default:        return nil
        }
    }

    /// Small seeded random numbers, so a track sounds the same every time.
    private struct Dice {
        var state: UInt64
        mutating func next() -> Double {
            state &+= 0x9E37_79B9_7F4A_7C15
            var z = state
            z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
            z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
            return Double((z ^ (z >> 31)) >> 11) / Double(1 << 53)
        }
        mutating func chance(_ p: Double) -> Bool { next() < p }
        mutating func pick<T>(_ options: [T]) -> T { options[min(Int(next() * Double(options.count)), options.count - 1)] }
    }

    /// Plays a chart for 16 bars and returns a loop whose end flows into its start.
    static func song(_ name: String) -> [Float]? {
        guard let song = chart(name) else { return nil }
        let beat = 60 / song.bpm, bars = 16
        let loop = Int(Double(bars * 4) * beat * rate)
        var out = [Float](repeating: 0, count: loop + Int(4 * rate))     // + tail, folded back below
        var dice = Dice(state: song.seed)
        var cache: [String: [Float]] = [:]
        // Swing pushes every off-beat eighth a little late: the skip in a happy tune.
        func swung(_ beats: Double) -> Double {
            let f = beats - beats.rounded(.down)
            return abs(f - 0.5) < 0.01 ? beats + song.swing / 6 : beats
        }
        func hit(_ s: [Float], at beats: Double, gain: Float) {
            add(s, into: &out, at: Int(swung(beats) * beat * rate), gain: gain)
        }
        func play(_ inst: Instrument, _ midi: Int, at beats: Double, gain: Float, length: Double = 0.5) {
            let key = "\(inst)\(midi)\(inst == .whistle ? "-\(Int(length * 8))" : "")"
            let s = cache[key] ?? note(inst, midi, seconds: length)
            cache[key] = s
            hit(s, at: beats, gain: gain)
        }
        func place(_ semis: Int, from low: Int) -> Int {         // the pitch class at or just above `low`
            var m = low + ((semis - low) % 12 + 12) % 12
            if m < low { m += 12 }
            return m
        }
        func chordAt(_ bar: Int) -> Chord { song.chords[bar % song.chords.count] }

        // The tune: major pentatonic, built from a one-bar rhythm that keeps coming back so it's
        // catchy. 8 bars: A A B (rest) | A A B' (home), played twice.
        let scale = (0..<3).flatMap { o in [0, 2, 4, 7, 9].map { song.key + 12 + o * 12 + $0 } }.filter { $0 <= song.key + 31 }
        let d = song.leadDensity
        var rhythm = [0]
        for slot in 1..<8 where dice.chance(slot % 2 == 0 ? 0.4 + d * 0.4 : 0.1 + d * 0.45) { rhythm.append(slot) }
        if rhythm.count < 3 { rhythm = [0, 3, 4, 6] }
        let steps = [-1, 1, 1, 2, -2, 1, -1, 2]                       // leans upwards: it sounds brighter
        let contourA = (0..<8).map { _ in dice.pick(steps) }
        let contourB = (0..<8).map { _ in dice.pick(steps) }
        var phrase: [(Double, Int, Double)] = []          // (beat, midi, length in beats)
        var at = 3                                        // index into scale
        func nearest(_ bar: Int, to index: Int) -> Int {
            let chord = chordAt(bar)
            let pcs = Set(chord.tones.map { (song.key + chord.root + $0) % 12 })
            return scale.indices.filter { pcs.contains(scale[$0] % 12) }.min { abs($0 - index) < abs($1 - index) } ?? index
        }
        let home = scale.firstIndex { $0 % 12 == song.key % 12 && $0 > song.key + 12 } ?? 0
        for bar in 0..<8 {
            let part = bar % 4
            let slots = part == 3 ? [0, 2, 4] : rhythm
            let contour = part == 2 ? contourB : contourA
            at = nearest(bar, to: part == 0 ? 4 : at)                 // each A starts from the same place
            for (n, slot) in slots.enumerated() {
                if n > 0 { at = max(0, min(scale.count - 1, at + contour[(n - 1) % contour.count])) }
                if part == 3 && n == 2 { at = bar == 7 ? home : nearest(bar, to: at) }   // the phrase lands
                let next = n + 1 < slots.count ? slots[n + 1] : 8
                let length = part == 3 && n == 2 ? 2.0 : Double(next - slot) / 2
                phrase.append((Double(bar * 4) + Double(slot) / 2, scale[at], length))
            }
        }
        if name == "title" || name == "bedroom" {         // open with the E–G–C motif
            let third = song.key + 16, fifth = song.key + 19, top = song.key + 24
            phrase.removeAll { $0.0 < 2 }
            phrase.insert(contentsOf: [(0, third, 0.5), (0.5, fifth, 0.5), (1, top, 1)], at: 0)
        }
        let leadGain: Float = song.lead == .whistle ? 0.15 : 0.2
        for half in 0..<2 {
            for n in phrase {
                play(song.lead, n.1, at: Double(half * 32) + n.0, gain: leadGain, length: n.2 * beat)
                if half == 1, let sparkle = song.sparkle {
                    play(sparkle, n.1 + 12, at: Double(half * 32) + n.0, gain: 0.06)
                }
            }
        }

        // Accompaniment, bass and drums, bar by bar.
        for bar in 0..<bars {
            let chord = chordAt(bar)
            let low = song.key + 12 * song.compUp
            let tones = chord.tones.map { place(song.key + chord.root + $0, from: low) }.sorted()
            let b0 = Double(bar * 4)
            switch song.comp {
            case .arpeggio:
                let notes = tones + [tones[0] + 12]
                for (i, k) in [0, 1, 2, 3, 2, 1, 2, 3].enumerated() {
                    play(song.compSound, notes[min(k, notes.count - 1)], at: b0 + Double(i) / 2, gain: 0.1)
                }
            case .strum:                                      // down, down-up, up-down-up
                let pattern: [(Int, Bool, Float)] = [(0, false, 0.1), (2, false, 0.08), (3, true, 0.05), (5, true, 0.06), (6, false, 0.08), (7, true, 0.05)]
                for (slot, up, g) in pattern {
                    for (i, m) in (up ? tones.reversed() : tones).enumerated() {
                        play(song.compSound, m, at: b0 + Double(slot) / 2 + Double(i) * 0.02, gain: g)
                    }
                }
            case .oomPah:                                     // bass on 1 and 3, short chords on 2 and 4
                let stabs: [(Double, Float)] = [(1, 0.08), (3, 0.08), (3.5, 0.04)]
                for (t, g) in stabs { for m in tones { play(song.compSound, m, at: b0 + t, gain: g) } }
            case .offbeat:
                for t in [0.5, 1.5, 2.5, 3.5] { for m in tones { play(song.compSound, m, at: b0 + t, gain: 0.07) } }
            }

            let root = place(song.key + chord.root, from: song.key - 15)
            switch song.bass {
            case .roots:
                play(.bass, root, at: b0, gain: 0.3)
                play(.bass, root + 7, at: b0 + 2, gain: 0.2)
            case .bounce:
                let line: [(Double, Int, Float)] = [(0, root, 0.34), (1.5, root, 0.16), (2, root + 7, 0.26), (3, root + 12, 0.14)]
                for (t, m, g) in line { play(.popBass, m, at: b0 + t, gain: g) }
            case .walking:
                let nextRoot = place(song.key + chordAt(bar + 1).root, from: song.key - 15)
                for (i, m) in [root, root + chord.tones[1], root + 7, nextRoot + (nextRoot > root ? -1 : 1)].enumerated() {
                    play(.popBass, m, at: b0 + Double(i), gain: 0.3)
                }
            }

            switch song.drums {
            case .none: break
            case .shaker, .pop:
                for e in 0..<8 { hit(shaker(e % 2 == 1 ? 0.11 : 0.06, seed: UInt32(bar * 8 + e + 1)), at: b0 + Double(e) / 2, gain: 1) }
                if song.drums == .pop {
                    for t in bar % 2 == 1 ? [0.0, 2.0, 2.5] : [0.0, 2.0] { hit(kick(), at: b0 + t, gain: 0.32) }
                    for t in [1.0, 3.0] { hit(clap(seed: UInt32(bar * 2 + Int(t))), at: b0 + t, gain: 0.13) }
                }
            case .brush:
                hit(kick(), at: b0, gain: 0.22)
                for t in [1.0, 3.0] {
                    hit(noise(seconds: 0.25, low: (6000, 3000), high: 1500, attack: 0.02, decay: 0.07, seed: UInt32(bar * 4 + Int(t))), at: b0 + t, gain: 0.12)
                }
                for e in 0..<8 where e % 2 == 1 { hit(shaker(0.06, seed: UInt32(bar * 9 + e)), at: b0 + Double(e) / 2, gain: 1) }
            }
        }

        // A few birds for the tree.
        if song.birds {
            for k in 0..<8 {
                let t = (dice.next() * Double(bars * 4 - 2)) * beat
                let f = 2600 + dice.next() * 1400
                for c in 0..<(2 + Int(dice.next() * 2)) {
                    add(sweep(from: f, to: f * 1.4, seconds: 0.07, decay: 0.04, attack: 0.01), into: &out,
                        at: Int((t + Double(c) * 0.1) * rate), gain: 0.05 + Float(k % 2) * 0.02)
                }
            }
        }

        // Fold the tail into the start so the loop is seamless, then a soft circular echo for room.
        var loopBuf = Array(out[0..<loop])
        for i in loop..<out.count { loopBuf[(i - loop) % loop] += out[i] }
        let delay = Int(beat * 0.75 * rate)
        var wet = loopBuf
        for _ in 0..<2 { for i in 0..<loop { wet[i] = loopBuf[i] + 0.18 * wet[(i - delay + loop) % loop] } }
        let peak = wet.reduce(Float(0)) { max($0, abs($1)) }
        let level: Float = peak > 0 ? 0.55 / peak : 1
        return wet.map { tanh($0 * level * 1.2) / 1.2 }
    }
}
