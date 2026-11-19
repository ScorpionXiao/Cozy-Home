import Foundation

/// The sounds of the Activities mini-games (`mg_…`) and the café sim (`cf_…`), made in code like the rest (see `Synth`).
/// The web pages ask for them by name through `WebSounds`; `minigame-sounds.js` and `cafe-sounds.js` say when.
///
/// They're built from a few more pieces than the interface sounds: water droplets (the "bloop" of a drop, a sine
/// whose pitch jumps up), glass rings, crackle (fizz, wicker, crumbs), paper crinkle, and pours (rushing noise with
/// bubbles in it).
extension Synth {
    // MARK: - More building blocks

    /// A small seeded random source, so every take of a sound comes out the same each time.
    struct FxDice {
        private var s: UInt32
        init(_ seed: UInt32) { s = seed &* 747_796_405 &+ 2_891_336_453 | 1 }
        mutating func next() -> Double {
            s ^= s << 13; s ^= s >> 17; s ^= s << 5
            return Double(s) / Double(UInt32.max)
        }
        mutating func range(_ a: Double, _ b: Double) -> Double { a + (b - a) * next() }
    }

    /// A drop of water: a short sine whose pitch rises as the bubble closes.
    static func droplet(_ f: Double, rise: Double = 2.2, seconds: Double = 0.07) -> [Float] {
        sweep(from: f, to: f * rise, seconds: seconds, decay: seconds * 0.35, attack: 0.001)
    }

    /// Glass or a coin: a bright, inharmonic ring.
    static func glass(_ f: Double, decay: Double = 0.25) -> [Float] {
        struck(f, [(1, 1, decay), (2.32, 0.5, decay * 0.5), (4.25, 0.25, decay * 0.25), (6.63, 0.12, decay * 0.12)], attack: 0.0004)
    }

    /// `count` tiny clicks spread over `seconds` (fizz, wicker, crumbs, rustling leaves); `bias` above 1 crowds them
    /// towards the start.
    static func crackle(seconds: Double, count: Int, low: Double = 6000, high: Double = 1500, bias: Double = 1.4, seed: UInt32) -> [Float] {
        var dice = FxDice(seed)
        var parts: [([Float], Double, Float)] = []
        for i in 0..<count {
            let at = pow(dice.next(), bias) * seconds * 0.92
            let click = noise(seconds: 0.014, low: (low, low), high: high, attack: 0.0004, decay: 0.0025,
                              seed: seed &+ UInt32(i) &* 7919)
            parts.append((click, at, Float(dice.range(0.35, 1))))
        }
        return mix(seconds, parts)
    }

    /// Paper: crisp crackles over a soft rustle.
    static func crinkle(seconds: Double, count: Int, seed: UInt32) -> [Float] {
        mix(seconds, [(noise(seconds: seconds, low: (4500, 2500), high: 1500, attack: seconds * 0.25, decay: seconds * 0.35, seed: seed), 0, 0.3),
                      (crackle(seconds: seconds, count: count, low: 8500, high: 2500, seed: seed &+ 99), 0, 0.9)])
    }

    /// Fades a sound in over `attack` and out over its last `release` seconds.
    static func shape(_ s: [Float], attack: Double, release: Double) -> [Float] {
        var out = s
        let n = out.count, a = max(1, Int(attack * rate)), r = max(1, Int(release * rate))
        for i in 0..<min(a, n) { out[i] *= Float(i) / Float(a) }
        for i in 0..<min(r, n) { out[n - 1 - i] *= Float(i) / Float(r) }
        return out
    }

    /// Pouring: a steady rush (`bright`: how high it reaches, milk low, tea and water higher) with bubbles.
    static func pour(_ seconds: Double, bright: Double, bubbles: Int, seed: UInt32) -> [Float] {
        var dice = FxDice(seed)
        let rush = shape(noise(seconds: seconds, low: (bright * 0.75, bright), high: 220, attack: 0.001, decay: 99, seed: seed),
                         attack: 0.05, release: seconds * 0.35)
        var parts: [([Float], Double, Float)] = [(rush, 0, 0.6)]
        for _ in 0..<bubbles {
            parts.append((droplet(dice.range(450, 1300), rise: dice.range(1.5, 2.2), seconds: 0.05),
                          dice.range(0.03, seconds * 0.85), Float(dice.range(0.12, 0.3))))
        }
        return mix(seconds + 0.08, parts)
    }

    /// A few droplets at random over `seconds`.
    private static func drops(_ n: Int, over seconds: Double, low: Double, high: Double, gain: Float, seed: UInt32) -> [([Float], Double, Float)] {
        var dice = FxDice(seed)
        return (0..<n).map { _ in (droplet(dice.range(low, high), rise: dice.range(1.6, 2.3), seconds: 0.05),
                                   dice.range(0, seconds), gain * Float(dice.range(0.5, 1))) }
    }

    // MARK: - Mini-games and café

    /// The `mg_…` and `cf_…` effects (`Synth.effect` asks here for names it doesn't know). `take` and `p` (its pitch)
    /// come from the "#n" ending, for sounds with a few takes (see `Sound.takes`).
    static func activityEffect(_ name: String, take: Int, p: Double) -> [Float]? {
        let t = UInt32(take)
        // The fairy lights: a music-box note at any pitch ("mg_fairy_72").
        if name.hasPrefix("mg_fairy_"), let m = Int(name.dropFirst(9)) {
            return mix(1.3, [(note(.musicBox, m), 0, 0.35), (note(.glock, m), 0, 0.12), (bell(m + 12, decay: 0.6), 0, 0.1)])
        }
        switch name {
        // Mop the deck
        case "mg_mop":              // one stroke of a wet mop over the planks
            return mix(0.3, [(noise(seconds: 0.22, low: (900 * p, 2200 * p), high: 350, attack: 0.05, decay: 0.07, seed: 300 + t), 0, 0.5),
                             (noise(seconds: 0.18, low: (500, 300), high: 120, attack: 0.02, decay: 0.06, seed: 310 + t), 0.02, 0.35),
                             (droplet(900 * p), 0.1, 0.08)])
        case "mg_mop_down":         // the mop slaps down
            return mix(0.3, [(thump(110), 0, 0.4),
                             (noise(seconds: 0.15, low: (2500, 900), high: 300, attack: 0.002, decay: 0.04, seed: 320), 0, 0.45),
                             (droplet(700), 0.05, 0.15), (droplet(1100), 0.09, 0.1)])

        // Catch the falling leaves
        case "mg_leaf_basket", "mg_leaf_gold":    // a leaf lands in the wicker basket (a gold one chimes)
            var s: [([Float], Double, Float)] = [
                (crinkle(seconds: 0.14, count: 5, seed: 400 + t), 0, 0.5),
                (noise(seconds: 0.08, low: (1800, 900), high: 200, attack: 0.003, decay: 0.025, seed: 410 + t), 0.01, 0.35),
                (wood(720 * p), 0.015, 0.45), (wood(1150 * p), 0.027, 0.27)]
            if name == "mg_leaf_gold" { s += [(bell(91, decay: 0.6), 0.02, 0.16), (bell(96, decay: 0.5), 0.09, 0.12)] }
            return mix(name == "mg_leaf_gold" ? 1.0 : 0.3, s)
        case "mg_leaf_floor":       // a missed leaf settles on the deck
            return mix(0.12, [(crinkle(seconds: 0.07, count: 2, seed: 420 + t), 0, 0.4),
                              (noise(seconds: 0.05, low: (1500, 800), high: 300, decay: 0.015, seed: 425 + t), 0, 0.25)])
        case "mg_leaf_rustle":      // the tree lets a leaf go
            return mix(0.45, [(noise(seconds: 0.4, low: (3000, 6000), high: 1800, attack: 0.15, decay: 0.12, seed: 430 + t), 0, 0.25),
                              (crackle(seconds: 0.35, count: 6, low: 7000, high: 2500, seed: 440 + t), 0.05, 0.25)])

        // Fix the fairy lights (the notes are mg_fairy_<midi>, above)
        case "mg_lights_wrong":     // a bulb fizzles
            return mix(0.5, [(crackle(seconds: 0.25, count: 10, low: 4000, high: 800, seed: 450), 0, 0.5),
                             (sweep(from: 240, to: 120, seconds: 0.3, decay: 0.12), 0.02, 0.25),
                             (note(.marimba, 55), 0.05, 0.25)])
        case "mg_lights_round":     // a round done
            return mix(0.9, [(bell(84, decay: 0.6), 0, 0.18), (bell(91, decay: 0.6), 0.08, 0.16)])
        case "mg_lights_on":        // the whole string glows
            var s: [([Float], Double, Float)] = [(noise(seconds: 1.2, low: (1500, 7000), high: 1200, attack: 0.5, decay: 0.3, seed: 455), 0, 0.12)]
            for (i, m) in [72, 76, 79, 84, 88].enumerated() {
                s.append((note(.musicBox, m), Double(i) * 0.08, 0.22)); s.append((bell(m + 12, decay: 0.8), Double(i) * 0.08 + 0.02, 0.1))
            }
            s.append((crackle(seconds: 1.0, count: 12, low: 9500, high: 5000, seed: 456), 0.4, 0.18))
            return mix(2.4, s)

        // Make the bed
        case "mg_cloth":            // the quilt dragged a little further
            return mix(0.25, [(noise(seconds: 0.2, low: (1200 * p, 3200 * p), high: 500, attack: 0.07, decay: 0.06, seed: 460 + t), 0, 0.5)])
        case "mg_quilt":            // the quilt flaps up to the pillow
            return mix(0.4, [(noise(seconds: 0.25, low: (3500, 900), high: 250, attack: 0.01, decay: 0.07, seed: 470), 0, 0.5),
                             (thump(95), 0.05, 0.4)])
        case "mg_pillow":           // a pat on the pillow, with a little puff
            return mix(0.3, [(noise(seconds: 0.2, low: (700 * p, 350 * p), high: 80, attack: 0.004, decay: 0.05, seed: 480 + t), 0, 0.8),
                             (sweep(from: 140 * p, to: 90 * p, seconds: 0.15, decay: 0.04), 0, 0.35),
                             (noise(seconds: 0.15, low: (2500, 1500), high: 900, attack: 0.02, decay: 0.04, seed: 485 + t), 0.03, 0.15)])
        case "mg_plush":            // the bunny plops onto the bed
            return mix(0.35, [(thump(170), 0, 0.35),
                              (noise(seconds: 0.18, low: (1200, 500), high: 150, attack: 0.005, decay: 0.05, seed: 490), 0, 0.5),
                              (sweep(from: 500, to: 900, seconds: 0.08, decay: 0.03), 0.04, 0.12)])
        case "mg_pick":             // picked up
            return mix(0.15, [(sweep(from: 320, to: 600, seconds: 0.08, decay: 0.03), 0, 0.25),
                              (noise(seconds: 0.1, low: (2000, 4000), high: 800, attack: 0.02, decay: 0.03, seed: 495), 0, 0.15)])

        // Water the plant (the pouring itself is a loop, see `loop(_:)`)
        case "mg_can":              // the watering can lifts, its water sloshes
            return mix(0.4, [(struck(1250, [(1, 1, 0.12), (2.7, 0.5, 0.06), (5.1, 0.25, 0.03)], attack: 0.0005), 0, 0.25),
                             (wood(380), 0, 0.2),
                             (noise(seconds: 0.25, low: (700, 1400), high: 200, attack: 0.05, decay: 0.07, seed: 500), 0.03, 0.25)])
        case "mg_perk1", "mg_perk2", "mg_perk3":   // the leaves lift a little more (rising)
            let m = [72, 76, 79][(Int(name.suffix(1)) ?? 1) - 1]
            return mix(1.0, [(note(.glock, m), 0, 0.25), (note(.musicBox, m + 12), 0.02, 0.1),
                             (noise(seconds: 0.2, low: (2500, 5000), high: 1500, attack: 0.05, decay: 0.05, seed: 510), 0, 0.15)])

        // Fold the laundry
        case "mg_cloth_in":         // a shirt slides in
            return mix(0.4, [(noise(seconds: 0.35, low: (900, 2600), high: 300, attack: 0.12, decay: 0.08, seed: 520), 0, 0.4),
                             (thump(130), 0.28, 0.15)])
        case "mg_fold":             // a sleeve folds in
            return mix(0.2, [(noise(seconds: 0.12, low: (2500 * p, 5000 * p), high: 900, attack: 0.025, decay: 0.03, seed: 530 + t), 0, 0.5),
                             (noise(seconds: 0.1, low: (900, 500), high: 150, attack: 0.004, decay: 0.03, seed: 535 + t), 0.06, 0.4)])
        case "mg_fold_half":        // folded in half
            return mix(0.3, [(noise(seconds: 0.16, low: (2000, 4000), high: 600, attack: 0.03, decay: 0.04, seed: 540), 0, 0.5),
                             (thump(120), 0.09, 0.3),
                             (noise(seconds: 0.12, low: (800, 400), high: 100, attack: 0.004, decay: 0.04, seed: 541), 0.09, 0.4)])
        case "mg_stack":            // onto the folded pile
            return mix(0.3, [(thump(150), 0, 0.3), (noise(seconds: 0.14, low: (1000, 500), high: 120, attack: 0.005, decay: 0.04, seed: 545), 0, 0.45)])
        case "mg_nope":             // not that way: a soft double knock
            return mix(0.3, [(wood(330), 0, 0.5), (wood(290), 0.1, 0.45)])

        // Wash the dishes
        case "mg_scrub":            // the sponge, squeaking a little, with suds
            return mix(0.2, [(noise(seconds: 0.14, low: (3200 * p, 5200 * p), high: 1200, attack: 0.02, decay: 0.04, seed: 550 + t), 0, 0.5),
                             (sweep(from: 1700 * p, to: 2300 * p, seconds: 0.07, decay: 0.04, attack: 0.01), 0.02, 0.07),
                             (crackle(seconds: 0.12, count: 4, low: 8000, high: 3000, seed: 555 + t), 0, 0.3)])
        case "mg_bubble":           // a soap bubble pops
            return mix(0.06, [(droplet(1400 * p, rise: 1.8, seconds: 0.03), 0, 0.4)])
        case "mg_squeaky":          // squeaky clean!
            return mix(0.9, [(sweep(from: 1900, to: 2700, seconds: 0.12, decay: 0.08, attack: 0.01), 0, 0.12),
                             (sweep(from: 2100, to: 2900, seconds: 0.1, decay: 0.07, attack: 0.01), 0.13, 0.1),
                             (glass(3300, decay: 0.4), 0.22, 0.25), (glass(4400, decay: 0.3), 0.28, 0.15)])
        case "mg_rack":             // a clean dish clinks onto the drying rack
            return mix(0.4, [(struck(1850, [(1, 1, 0.09), (2.76, 0.45, 0.05), (5.2, 0.2, 0.02)], attack: 0.0005), 0, 0.4),
                             (struck(2400, [(1, 1, 0.07), (2.3, 0.4, 0.03)], attack: 0.0005), 0.05, 0.25),
                             (wood(900), 0, 0.2)])
        case "mg_slosh":            // the next dish comes up out of the water
            return mix(0.6, [(noise(seconds: 0.5, low: (500, 1600), high: 150, attack: 0.15, decay: 0.12, seed: 560), 0, 0.5)]
                       + drops(3, over: 0.25, low: 600, high: 950, gain: 0.15, seed: 561).map { ($0.0, $0.1 + 0.18, $0.2) })

        // Make Lisa's usual
        case "mg_espresso":
            return mix(0.8, [(pour(0.65, bright: 1700, bubbles: 5, seed: 570), 0, 0.5), (droplet(800), 0.68, 0.15)])
        case "mg_milk":
            return mix(0.85, [(pour(0.7, bright: 1100, bubbles: 3, seed: 575), 0, 0.5),
                              (noise(seconds: 0.4, low: (6000, 6000), high: 3500, attack: 0.15, decay: 0.12, seed: 576), 0.35, 0.08)])
        case "mg_honey":            // a slow, sticky drizzle
            return mix(0.9, [(sweep(from: 210, to: 150, seconds: 0.5, decay: 0.3, attack: 0.08), 0, 0.18),
                             (noise(seconds: 0.6, low: (500, 300), high: 80, attack: 0.1, decay: 0.25, seed: 580), 0, 0.35),
                             (droplet(420, rise: 1.6, seconds: 0.09), 0.55, 0.25)])
        case "mg_sprinkle":         // a shake of cinnamon
            return mix(0.45, [0, 0.07, 0.13, 0.2, 0.26].enumerated().map { (shaker(0.6, seed: 585 + UInt32($0.offset)), $0.element, Float(1 - 0.12 * Double($0.offset))) }
                       + [(crackle(seconds: 0.35, count: 8, low: 9000, high: 4000, seed: 586), 0.04, 0.25)])
        case "mg_bell":             // the service bell
            return mix(1.6, [(struck(2350, [(1, 1, 1.1), (2.42, 0.45, 0.6), (4.1, 0.2, 0.3), (5.8, 0.1, 0.15)], attack: 0.0004), 0, 0.35),
                             (wood(3000), 0, 0.1)])
        case "mg_stamp":            // SERVED
            return mix(0.3, [(thump(120), 0, 0.5), (noise(seconds: 0.08, low: (3000, 1200), high: 400, attack: 0.001, decay: 0.015, seed: 590), 0, 0.4)])

        // Put the books back
        case "mg_book_lift":
            return mix(0.18, [(noise(seconds: 0.12, low: (1500, 3500), high: 500, attack: 0.03, decay: 0.03, seed: 600), 0, 0.35), (wood(1250), 0, 0.15)])
        case "mg_book_in":          // slides into its gap: shh-thock
            return mix(0.35, [(noise(seconds: 0.16, low: (3000 * p, 1500 * p), high: 400, attack: 0.03, decay: 0.04, seed: 610 + t), 0, 0.4),
                              (wood(520 * p), 0.11, 0.5), (thump(190 * p), 0.11, 0.3)])
        case "mg_book_back":        // slides back to the floor
            return mix(0.3, [(noise(seconds: 0.25, low: (2500, 900), high: 300, attack: 0.04, decay: 0.07, seed: 620), 0, 0.35), (wood(700), 0.24, 0.15)])

        // Shoo the dust bunnies
        case "mg_peek":             // a dust bunny pops up
            return mix(0.15, [(sweep(from: 420 * p, to: 780 * p, seconds: 0.12, decay: 0.05, attack: 0.004), 0, 0.22),
                              (noise(seconds: 0.06, low: (2500, 1500), high: 600, decay: 0.015, seed: 625 + t), 0, 0.1)])
        case "mg_poof":             // and puffs away
            return mix(0.4, [(noise(seconds: 0.3, low: (2200, 500), high: 150, attack: 0.004, decay: 0.08, seed: 630 + t), 0, 0.6),
                             (sweep(from: 500 * p, to: 1300 * p, seconds: 0.07, decay: 0.03), 0, 0.18),
                             (crackle(seconds: 0.2, count: 4, low: 7000, high: 3000, seed: 635 + t), 0.05, 0.2)])

        // Every game
        case "mg_twinkle", "cf_twinkle":    // the little sparkles
            return mix(0.5, [(struck(3200 * p, [(1, 1, 0.15), (1.5, 0.3, 0.08)], attack: 0.0005), 0, 0.15),
                             (struck(3800 * p, [(1, 1, 0.12), (1.5, 0.3, 0.06)], attack: 0.0005), 0.06, 0.12),
                             (struck(3500 * p, [(1, 1, 0.12), (1.5, 0.3, 0.06)], attack: 0.0005), 0.13, 0.1)])
        case "mg_clear":            // a game is done
            var s: [([Float], Double, Float)] = []
            for (i, m) in [72, 76, 79, 84].enumerated() {
                s.append((note(.pluck, m), Double(i) * 0.09, 0.28)); s.append((bell(m + 12, decay: 0.6), Double(i) * 0.09, 0.08))
            }
            return mix(1.6, s)
        case "mg_card":             // the done card pops up
            return mix(0.8, [(wood(700), 0, 0.3), (sweep(from: 400, to: 900, seconds: 0.08, decay: 0.03), 0, 0.2), (bell(91, decay: 0.5), 0.05, 0.12)])

        // Café: getting around
        case "cf_step":             // a soft footstep on the deck
            return mix(0.18, [(thump(95 * p), 0, 0.35), (noise(seconds: 0.08, low: (1400, 700), high: 200, attack: 0.004, decay: 0.02, seed: 700 + t), 0, 0.4)])
        case "cf_zoom_in":
            return mix(0.7, [(noise(seconds: 0.6, low: (500, 2400), high: 200, attack: 0.35, decay: 0.1, seed: 710), 0, 0.3)])
        case "cf_zoom_out":
            return mix(0.6, [(noise(seconds: 0.5, low: (2400, 500), high: 200, attack: 0.08, decay: 0.15, seed: 711), 0, 0.28)])
        case "cf_blind_up", "cf_blind_down":    // the gift nook's striped blind rolls up (or down), ratcheting
            let up = name == "cf_blind_up"
            var s: [([Float], Double, Float)] = [(noise(seconds: 1.1, low: up ? (1500, 3000) : (3000, 1500), high: 600, attack: 0.3, decay: 0.4, seed: 715), 0, 0.2)]
            for i in 0..<14 {
                let k = Double(i) / 13
                s.append((wood(1900 + Double(i % 3) * 120), (k < 0.5 ? 2 * k * k : 1 - pow(-2 * k + 2, 2) / 2) * 1.05, 0.12))
            }
            s += up ? [(wood(900), 1.12, 0.3), (wood(1300), 1.14, 0.2)] : [(thump(140), 1.15, 0.35), (wood(800), 1.15, 0.15)]
            return mix(1.4, s)
        case "cf_hammock":          // the hammock's ropes creak as it swings
            return mix(1.4, [(crackle(seconds: 0.5, count: 9, low: 1500, high: 300, seed: 718), 0, 0.5),
                             (sweep(from: 320, to: 260, seconds: 0.45, decay: 0.3, attack: 0.1), 0, 0.06),
                             (crackle(seconds: 0.5, count: 8, low: 1400, high: 300, seed: 719), 0.7, 0.4),
                             (sweep(from: 300, to: 250, seconds: 0.45, decay: 0.3, attack: 0.1), 0.7, 0.05)])

        // Café: gifts, sips and bites
        case "cf_gift_open":        // a gift rises into its glow, and the note unfolds
            var s: [([Float], Double, Float)] = [(noise(seconds: 0.6, low: (2000, 7000), high: 1500, attack: 0.4, decay: 0.12, seed: 720), 0, 0.15)]
            for (i, m) in [84, 88, 91, 96].enumerated() { s.append((bell(m, decay: 0.7), Double(i) * 0.09, 0.13)) }
            s.append((crinkle(seconds: 0.3, count: 7, seed: 721), 0.55, 0.4))
            return mix(1.6, s)
        case "cf_sip":              // a slurp, then a gulp
            return mix(0.55, [(noise(seconds: 0.35, low: (500, 1600), high: 250, attack: 0.1, decay: 0.1, seed: 725), 0, 0.45),
                              (sweep(from: 300, to: 200, seconds: 0.12, decay: 0.05), 0.36, 0.25)])
        case "cf_bite":             // a crunchy bite
            return mix(0.3, [(crackle(seconds: 0.15, count: 7, low: 3500, high: 400, seed: 730 + t), 0, 0.7),
                             (thump(150), 0, 0.2),
                             (noise(seconds: 0.12, low: (1200, 600), high: 150, attack: 0.002, decay: 0.03, seed: 735 + t), 0, 0.3)])
        case "cf_heart":            // a little heart floats up
            return mix(0.15, [(sweep(from: 700, to: 1350, seconds: 0.07, decay: 0.03), 0, 0.2)])
        case "cf_ahh":              // "Ahh ♡"
            return mix(1.4, [(note(.ePiano, 72), 0, 0.15), (note(.ePiano, 76), 0.05, 0.12),
                             (bell(79, decay: 0.9), 0, 0.14), (bell(84, decay: 0.9), 0.1, 0.14)])

        // Café: the drinks hut
        case "cf_glass":            // a glass slides over the wooden counter and settles with a tink
            return mix(0.7, [(noise(seconds: 0.3, low: (900, 1600), high: 200, attack: 0.08, decay: 0.08, seed: 740), 0, 0.3),
                             (glass(2700, decay: 0.3), 0.26, 0.25), (wood(800), 0.26, 0.15)])
        case "cf_ing_out":          // an ingredient comes back out
            return mix(0.3, [(sweep(from: 1300, to: 450, seconds: 0.1, decay: 0.05), 0, 0.25),
                             (noise(seconds: 0.2, low: (1500, 4000), high: 600, attack: 0.05, decay: 0.05, seed: 745), 0, 0.2)])
        case "cf_ice":              // ice cubes clink into the glass
            return mix(0.6, [(glass(2900 * p, decay: 0.18), 0, 0.3), (glass(3500 * p, decay: 0.15), 0.07, 0.22), (glass(2600 * p, decay: 0.2), 0.16, 0.18),
                             (noise(seconds: 0.05, low: (6000, 4000), high: 2500, decay: 0.01, seed: 750), 0, 0.2),
                             (droplet(1100, rise: 1.8, seconds: 0.04), 0.03, 0.1)])
        case "cf_pearls":           // tapioca pearls: plip-plip-plip
            var dice = FxDice(755)
            var s: [([Float], Double, Float)] = [(thump(200), 0, 0.15)]
            for i in 0..<7 {
                s.append((droplet(dice.range(650, 1100), rise: 1.7, seconds: 0.05), Double(i) * 0.045 + dice.range(0, 0.02), Float(0.32 * (1 - Double(i) * 0.08))))
            }
            return mix(0.5, s)
        case "cf_pops":             // popping boba
            return mix(0.5, drops(4, over: 0.2, low: 800, high: 1300, gain: 0.3, seed: 757)
                       + [(sweep(from: 900, to: 1800, seconds: 0.04, decay: 0.015), 0.22, 0.15), (sweep(from: 1000, to: 2000, seconds: 0.04, decay: 0.015), 0.3, 0.12)])
        case "cf_jelly":            // a wobbly, squishy blop (jelly, mochi, pudding)
            return mix(0.35, [(sweep(from: 260, to: 520, seconds: 0.12, decay: 0.05, attack: 0.005), 0, 0.3),
                              (sweep(from: 330, to: 600, seconds: 0.1, decay: 0.04), 0.09, 0.2),
                              (noise(seconds: 0.12, low: (800, 400), high: 150, attack: 0.005, decay: 0.04, seed: 760), 0, 0.25)])
        case "cf_fizz":             // sparkling water: a pour, then the fizz
            return mix(1.5, [(pour(0.5, bright: 2600, bubbles: 4, seed: 765), 0, 0.4),
                             (crackle(seconds: 1.3, count: 40, low: 9000, high: 3500, seed: 766), 0.15, 0.35)])
        case "cf_syrup":            // a thick syrup drizzle
            return mix(0.7, [(noise(seconds: 0.45, low: (700, 400), high: 100, attack: 0.06, decay: 0.2, seed: 770), 0, 0.35),
                             (sweep(from: 230, to: 170, seconds: 0.35, decay: 0.2, attack: 0.06), 0, 0.15),
                             (droplet(480, rise: 1.6, seconds: 0.08), 0.42, 0.22)])
        case "cf_milk":
            return mix(0.7, [(pour(0.6, bright: 1100, bubbles: 3, seed: 775), 0, 0.45)])
        case "cf_pour":             // tea, taro or matcha poured in
            return mix(0.65, [(pour(0.55, bright: 1600, bubbles: 5, seed: 780), 0, 0.45)])
        case "cf_tealeaf":          // dry tea leaves into the cup
            return mix(0.35, [(crinkle(seconds: 0.2, count: 6, seed: 785), 0, 0.4), (droplet(900, rise: 1.8, seconds: 0.05), 0.15, 0.15)])
        case "cf_dipper":           // the honey dipper leans in the cup
            return mix(0.6, [(glass(2400, decay: 0.25), 0, 0.2), (wood(950), 0, 0.25),
                             (sweep(from: 220, to: 160, seconds: 0.3, decay: 0.15, attack: 0.04), 0.05, 0.12)])
        case "cf_float":            // something light settles on top
            return mix(0.2, [(droplet(1200 * p, rise: 1.5, seconds: 0.04), 0, 0.25),
                             (noise(seconds: 0.06, low: (3000, 1500), high: 800, attack: 0.003, decay: 0.015, seed: 790), 0, 0.15)])
        case "cf_plop":             // fruit drops in and sinks
            return mix(0.35, [(droplet(420 * p, rise: 2.4, seconds: 0.08), 0, 0.4),
                              (noise(seconds: 0.12, low: (2200, 700), high: 200, attack: 0.002, decay: 0.035, seed: 795 + t), 0, 0.3),
                              (droplet(1000 * p, rise: 1.8, seconds: 0.04), 0.08, 0.12)])
        case "cf_plop_light":       // a slice or a petal, smaller
            return mix(0.25, [(droplet(800 * p, rise: 2, seconds: 0.05), 0, 0.3),
                              (noise(seconds: 0.07, low: (2500, 1200), high: 400, attack: 0.002, decay: 0.02, seed: 800 + t), 0, 0.2)])
        case "cf_stick":            // a celery stick leans on the glass
            return mix(0.45, [(droplet(500, rise: 2.2, seconds: 0.07), 0, 0.3), (glass(2200, decay: 0.2), 0.06, 0.25), (wood(1000), 0.06, 0.1)])
        case "cf_leafy":            // a kale leaf
            return mix(0.35, [(noise(seconds: 0.15, low: (2500, 1500), high: 600, attack: 0.02, decay: 0.05, seed: 805), 0, 0.3),
                              (droplet(600, rise: 2, seconds: 0.07), 0.08, 0.25)])
        case "cf_squeeze":          // a juicy squeeze of orange
            return mix(0.45, [(noise(seconds: 0.25, low: (1500, 700), high: 300, attack: 0.03, decay: 0.08, seed: 808), 0, 0.45),
                              (crackle(seconds: 0.2, count: 6, low: 5000, high: 1500, seed: 809), 0, 0.25),
                              (droplet(700), 0.18, 0.15), (droplet(950), 0.24, 0.12)])
        case "cf_rim":              // a slice set on the rim
            return mix(0.4, [(glass(3000, decay: 0.15), 0, 0.2),
                             (noise(seconds: 0.1, low: (1200, 600), high: 200, attack: 0.003, decay: 0.03, seed: 812), 0, 0.3)])
        case "cf_straw":            // a straw slides in
            return mix(0.45, [(sweep(from: 700, to: 1050, seconds: 0.25, decay: 0.2, attack: 0.03), 0, 0.08),
                              (noise(seconds: 0.3, low: (2000, 3500), high: 900, attack: 0.08, decay: 0.08, seed: 815), 0, 0.3),
                              (glass(2600, decay: 0.12), 0.26, 0.15)])
        case "cf_ribbon":           // a ribbon swishes on and ties
            return mix(0.45, [(noise(seconds: 0.25, low: (3000, 6000), high: 1800, attack: 0.06, decay: 0.07, seed: 820), 0, 0.35),
                              (crinkle(seconds: 0.12, count: 3, seed: 821), 0.22, 0.3)])
        case "cf_coin":             // a coin hops into the glass
            return mix(0.5, [(struck(3300 * p, [(1, 1, 0.18), (1.48, 0.5, 0.1), (2.3, 0.3, 0.05)], attack: 0.0004), 0, 0.25),
                             (glass(2500 * p, decay: 0.25), 0, 0.12)])
        case "cf_tray":             // the serving tray slides in
            return mix(0.6, [(noise(seconds: 0.45, low: (700, 1100), high: 120, attack: 0.12, decay: 0.12, seed: 830), 0, 0.45),
                             (thump(140), 0.42, 0.3), (wood(600), 0.42, 0.15)])
        case "cf_set":              // the drink set down on it
            return mix(0.6, [(thump(170), 0, 0.25), (glass(2600, decay: 0.25), 0.01, 0.2)])
        case "cf_ready":            // a drink (or a bouquet) is done
            return mix(1.4, [(note(.musicBox, 79), 0, 0.25), (note(.musicBox, 84), 0.1, 0.25), (bell(91, decay: 0.7), 0.2, 0.12)])
        case "cf_card_flip":        // the recipe card flips over
            return mix(0.3, [(noise(seconds: 0.12, low: (4000, 2000), high: 900, attack: 0.01, decay: 0.03, seed: 840), 0, 0.4),
                             (noise(seconds: 0.12, low: (2000, 4000), high: 900, attack: 0.02, decay: 0.03, seed: 841), 0.1, 0.35)])
        case "cf_basket":           // into the woven basket
            return mix(0.4, [(thump(160), 0, 0.3), (crackle(seconds: 0.25, count: 7, low: 2500, high: 500, seed: 845), 0, 0.45), (wood(650), 0.01, 0.2)])
        case "cf_basket_open":      // the basket creaks open
            return mix(0.4, [(crackle(seconds: 0.3, count: 10, low: 2000, high: 400, seed: 848), 0, 0.5),
                             (noise(seconds: 0.3, low: (600, 900), high: 150, attack: 0.05, decay: 0.1, seed: 849), 0, 0.2)])

        // Café: the flower table
        case "cf_stem":             // a flower flies from its bucket into the paper
            return mix(0.5, [(noise(seconds: 0.25, low: (1500, 4000), high: 600, attack: 0.1, decay: 0.05, seed: 850 + t), 0, 0.25),
                             (crinkle(seconds: 0.18, count: 5, seed: 855 + t), 0.22, 0.45)])
        case "cf_rustle":           // flowers and leaves rustle
            return mix(0.3, [(noise(seconds: 0.22, low: (2500, 4500), high: 1200, attack: 0.05, decay: 0.06, seed: 860 + t), 0, 0.3),
                             (crackle(seconds: 0.2, count: 4, low: 7000, high: 2500, seed: 865 + t), 0, 0.25)])
        case "cf_wrap":             // the paper wraps round, the ribbon ties
            return mix(0.85, [(crinkle(seconds: 0.6, count: 14, seed: 870), 0, 0.45),
                              (noise(seconds: 0.25, low: (3000, 6000), high: 1800, attack: 0.06, decay: 0.07, seed: 871), 0.5, 0.3)])
        case "cf_bouquet":          // the bouquet lands on its board
            return mix(1.6, [(crinkle(seconds: 0.25, count: 6, seed: 875), 0, 0.3),
                             (note(.harp, 72), 0.15, 0.25), (note(.harp, 76), 0.22, 0.25), (note(.harp, 79), 0.29, 0.25),
                             (bell(84), 0.36, 0.18)])
        case "cf_paper":            // a note card unfolds
            return mix(0.4, [(crinkle(seconds: 0.3, count: 7, seed: 878), 0, 0.45),
                             (noise(seconds: 0.2, low: (1500, 3500), high: 500, attack: 0.06, decay: 0.06, seed: 879), 0, 0.15)])
        case "cf_pencil":           // writing the note
            return mix(0.12, [(noise(seconds: 0.08, low: (5000, 3500), high: 2200, attack: 0.01, decay: 0.02, seed: 880 + t), 0, 0.25),
                              (crackle(seconds: 0.07, count: 3, low: 9000, high: 4000, seed: 885 + t), 0, 0.25)])
        case "cf_vase":             // stems go into the vase's water
            return mix(0.7, drops(3, over: 0.18, low: 700, high: 1000, gain: 0.25, seed: 890)
                       + [(noise(seconds: 0.3, low: (2500, 4500), high: 1200, attack: 0.05, decay: 0.08, seed: 891), 0, 0.25),
                          (glass(1900, decay: 0.3), 0.02, 0.12)])

        // Café: giving
        case "cf_give":             // off it goes, to a friend
            return mix(1.0, [(noise(seconds: 0.4, low: (800, 3500), high: 300, attack: 0.2, decay: 0.1, seed: 895), 0, 0.3),
                             (bell(84, decay: 0.6), 0.25, 0.14), (bell(88, decay: 0.6), 0.33, 0.12)])
        case "cf_place":            // a gift settles in a friend's gift nook
            return mix(0.5, [(thump(150), 0, 0.3), (wood(780), 0, 0.2), (crinkle(seconds: 0.12, count: 3, seed: 900), 0.02, 0.25)])
        case "cf_toast":            // a little message
            return mix(0.6, [(wood(1500), 0, 0.15), (bell(88, decay: 0.5), 0, 0.1)])

        default:
            return nil
        }
    }

    /// Sounds that keep going while something happens (pouring), as seamless 2-second loops. See `Sound.loop`.
    static func loop(_ id: String) -> [Float]? {
        let total = 2.4, n = Int(2.0 * rate), x = Int(0.3 * rate)
        let s: [Float]
        switch id {
        case "mg_pour_soil":        // water running onto the plant's soil: soft and low, with a patter
            s = mix(total, [(noise(seconds: total, low: (1100, 1100), high: 200, attack: 0.001, decay: 99, seed: 950), 0, 0.5),
                            (crackle(seconds: total, count: 60, low: 1500, high: 300, bias: 1, seed: 951), 0, 0.35)]
                    + drops(18, over: total - 0.1, low: 450, high: 900, gain: 0.18, seed: 952))
        case "mg_pour_splash":      // water splashing on the floorboards: brighter, splashier
            s = mix(total, [(noise(seconds: total, low: (2400, 2400), high: 300, attack: 0.001, decay: 99, seed: 955), 0, 0.5),
                            (crackle(seconds: total, count: 90, low: 5000, high: 1200, bias: 1, seed: 956), 0, 0.35)]
                    + drops(30, over: total - 0.1, low: 700, high: 1500, gain: 0.2, seed: 957))
        default:
            return nil
        }
        // seamless: the start fades in under the end that runs past the loop
        var out = Array(s[0..<n])
        for i in 0..<x {
            let k = Float(i) / Float(x)
            out[i] = s[i] * k + s[n + i] * (1 - k)
        }
        let peak = out.reduce(Float(0)) { max($0, abs($1)) }
        return peak > 0.4 ? out.map { $0 * 0.4 / peak } : out
    }
}
