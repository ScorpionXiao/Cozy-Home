import Foundation
import CoreGraphics

// The drinks hut's tables and drink maths, ported from Shannon's café sim (`tools/cafe-sim.src.html`, 17 Nov:
// DKT, DKI, DKSECRET, dkPieces, dkColour, dkArt, dkAutoName). Plain Foundation, so it can be checked on its own
// against the sim's own output (scratchpad `drinks-render-fixtures.json`, 292 drinks).
// Everything is in the glass picture's own pixels (G.w x G.h, origin top-left), like the sim.

// MARK: - A drink

/// What a drink looks like: the drink, its glass, the ingredients in the order they went in, and the straw or ribbon
/// colour. Gifts and the gift nook draw drinks from this, so it's Codable.
struct CafeDrinkLook: Codable, Hashable {
    var dk: String              // tea | boba | juice | fizz
    var cup: String             // the glass (a key of `dk.g`, e.g. "boba_round")
    var adds: [String] = []     // ingredient keys, in tap order (order changes the picture, never the colour or name)
    var touch: String? = nil    // coral | sage | butter | blue (a straw or a ribbon), nil: none
}

/// A drink you made (the sim's bag item `{id, kind:'drink', name, look, by, cost, secret}`).
struct CafeDrink: Codable, Identifiable, Hashable {
    var id = UUID().uuidString
    var kind = "drink"
    var name: String
    var look: CafeDrinkLook
    var by: String              // who made it (a player id)
    var cost: Int
    var secret: Bool
    var note = ""
}

// MARK: - Tables (verbatim from the sim)

struct DKCup { let key: String; let name: String; let price: Int }

/// A drink on the sampler tray (the sim's `DKT[x]`).
struct DKType {
    let key: String
    let n: String               // its name: "Bubble tea"
    let need: String            // what "Make it" waits for
    let noun: String            // "bubble tea"
    let straw: Bool             // the free touch: a straw (juice, bubble tea) or a ribbon (tea, fizz)
    let cups: [DKCup]
    let shop: [String]
    let demo: CafeDrinkLook
}

/// Where an ingredient's piece goes, and which piece (nil, nil: it draws nothing in that drink).
struct DKPlace { var pc: String?; var at: String? }

/// An ingredient (the sim's `DKI[k]`).
struct DKIng {
    var n: String
    var cn: String? = nil       // a shorter name for the shop card
    var s: String? = nil        // the word used in a drink's name
    var p: Int                  // price in coins
    var c: [Double]? = nil      // colour in the mix: hue, saturation %, lightness %
    var w: Double? = nil        // how much it counts in the mix
    var pc: String? = nil       // its piece
    var at: String? = nil       // where the piece goes
    var one = false             // one piece only
    var base: String? = nil     // a tea base (its name in a tea's name)
    var bbase = false           // a bubble tea base (taro, matcha, brown sugar)
    var lt = false              // a milk: lightens, doesn't pull the hue
    var pour = false            // a syrup: it pours in
    var tiger = false           // brown sugar: tiger stripes
    var ic: String? = nil       // its shop icon (dk.i)
    var pcic: String? = nil     // or a PC icon
    var by: [String: DKPlace] = [:]   // a drink's own placement (juice / fizz / tea / boba)

    var cardName: String { cn ?? n }
}

enum DK {
    static let order = ["tea", "boba", "juice", "fizz"]

    static let types: [String: DKType] = [
        "juice": DKType(key: "juice", n: "Fresh juice", need: "fruit or veg", noun: "juice", straw: true,
                        cups: [DKCup(key: "juice_plain", name: "Plain juice glass", price: 0), DKCup(key: "juice_mason", name: "Mason jar", price: 3),
                               DKCup(key: "juice_ribbed", name: "Ribbed footed glass", price: 4), DKCup(key: "juice_tulip", name: "Tulip glass", price: 5)],
                        shop: ["carrot", "celery", "kale", "orange", "apple", "strawberry", "pineapple", "watermelon", "peach", "lemon", "mint"],
                        demo: CafeDrinkLook(dk: "juice", cup: "juice_plain", adds: ["orange", "strawberry", "peach"], touch: "coral")),
        "fizz": DKType(key: "fizz", n: "Fruit fizz", need: "sparkling water", noun: "fizz", straw: false,
                       cups: [DKCup(key: "fizz_tall", name: "Tall bubble glass", price: 0), DKCup(key: "fizz_flute", name: "Plain flute", price: 3),
                              DKCup(key: "fizz_coupe", name: "Rounded fizz glass", price: 4), DKCup(key: "fizz_pink", name: "Pink-stem coupe", price: 6)],
                       shop: ["sparkling", "cucumber", "blueflower", "orange", "peach", "strawberry", "raspberry", "lemon", "elderflower", "rose"],
                       demo: CafeDrinkLook(dk: "fizz", cup: "fizz_flute", adds: ["sparkling", "peach", "strawberry", "orange"])),
        "tea": DKType(key: "tea", n: "Tea", need: "tea leaves", noun: "tea", straw: false,
                      cups: [DKCup(key: "tea_plain", name: "Glass teacup", price: 0), DKCup(key: "tea_flower", name: "Flower teacup", price: 3),
                             DKCup(key: "tea_gold", name: "Gold-rim teacup", price: 4), DKCup(key: "tea_round", name: "Round glass cup", price: 5)],
                      shop: ["blacktea", "greentea", "chamomile", "honey", "lemon", "mint", "peach", "rosepetal"],
                      demo: CafeDrinkLook(dk: "tea", cup: "tea_plain", adds: ["blacktea", "lemon", "honey"])),
        "boba": DKType(key: "boba", n: "Bubble tea", need: "tea, taro or matcha", noun: "bubble tea", straw: true,
                       cups: [DKCup(key: "boba_tall", name: "Tall glass", price: 0), DKCup(key: "boba_round", name: "Round glass on a gold foot", price: 3),
                              DKCup(key: "boba_bulb", name: "Lightbulb glass", price: 4), DKCup(key: "boba_lace", name: "Lace and bow glass", price: 6)],
                       // no brown sugar for now (Shannon, 19 Nov): its swirly tiger stripes look wrong and there's no time to
                       // redo the effect. Its data, and the Tiger Milk Tea recipe, stay for when it comes back.
                       shop: ["blacktea", "greentea", "taro", "matcha", "milk", "oatmilk", "pearls", "popstraw", "popmango",
                              "lychee", "rainbow", "mochi", "pudding", "mango", "strawberry", "ice"],
                       demo: CafeDrinkLook(dk: "boba", cup: "boba_tall", adds: ["blacktea", "milk", "pearls"], touch: "butter")),
    ]

    static let ings: [String: DKIng] = [
        "orange": DKIng(n: "Orange", p: 3, c: [32, 96, 56], w: 3, by: ["juice": DKPlace(pc: "orange_half", at: "wall"), "fizz": DKPlace(pc: "orange_wheel", at: "rim")]),
        "apple": DKIng(n: "Apple", p: 2, c: [52, 85, 82], w: 1, pc: "apple_cube", at: "floor", ic: "apple"),
        "strawberry": DKIng(n: "Strawberry", p: 4, c: [352, 82, 60], w: 2, pc: "strawberry_half", at: "floor"),
        "pineapple": DKIng(n: "Pineapple", p: 4, c: [47, 96, 58], w: 2, pc: "pineapple_chunk", at: "floor"),
        "watermelon": DKIng(n: "Watermelon", p: 3, c: [356, 85, 66], w: 2, pc: "watermelon_wedge", at: "floor", one: true),
        "peach": DKIng(n: "Peach", p: 4, c: [24, 92, 70], w: 2, pc: "peach_crescent", at: "floor"),
        "lemon": DKIng(n: "Lemon", p: 2, c: [54, 95, 70], w: 1, one: true,
                       by: ["juice": DKPlace(pc: "lemon_wheel", at: "float"), "fizz": DKPlace(pc: "lemon_twist", at: "top"), "tea": DKPlace(pc: "lemon_wheel", at: "wall")]),
        "mint": DKIng(n: "Mint", p: 2, pc: "mint_sprig", at: "float", one: true),
        "carrot": DKIng(n: "Carrot", p: 3, c: [27, 96, 54], w: 3, pc: "carrot_coin", at: "floor"),
        "celery": DKIng(n: "Celery", p: 2, c: [82, 55, 68], w: 1, pc: "celery_stick", at: "lean", one: true),
        "kale": DKIng(n: "Kale", p: 4, c: [105, 55, 42], w: 3, pc: "kale_leaf", at: "side", one: true),
        "sparkling": DKIng(n: "Sparkling water", cn: "Sparkling", p: 3, at: "fill", ic: "sparkling"),
        "raspberry": DKIng(n: "Raspberry", p: 5, c: [340, 78, 64], w: 2, pc: "raspberry_half", at: "float"),
        "elderflower": DKIng(n: "Elderflower syrup", cn: "Elderflower", s: "elderflower", p: 5, c: [46, 70, 80], w: 1, pc: "elderflower", at: "float",
                             one: true, pour: true, ic: "elderflower"),
        "rose": DKIng(n: "Rose syrup", s: "rose", p: 5, c: [338, 75, 78], w: 2, pc: "rose_petal", at: "float", pour: true, ic: "rose"),
        "cucumber": DKIng(n: "Cucumber", p: 2, c: [92, 50, 80], w: 1, pc: "cucumber_wheel", at: "mid"),
        "blueflower": DKIng(n: "Blue flower", p: 5, c: [214, 75, 62], w: 4, pc: "blue_flower", at: "float", one: true),
        "blacktea": DKIng(n: "Black tea", p: 2, c: [24, 80, 40], w: 4, pc: "tea_leaf_black", at: "floor", one: true, base: "black tea",
                          by: ["boba": DKPlace(pc: nil, at: nil)]),
        "greentea": DKIng(n: "Green tea", p: 3, c: [68, 55, 58], w: 4, pc: "tea_leaf_green", at: "float", one: true, base: "green tea",
                          by: ["boba": DKPlace(pc: nil, at: nil)]),
        "chamomile": DKIng(n: "Chamomile", p: 3, c: [46, 85, 62], w: 4, pc: "chamomile", at: "float", base: "chamomile tea"),
        "honey": DKIng(n: "Honey", p: 3, c: [42, 88, 60], w: 1, one: true, ic: "honeyjar", pcic: "ic_honey",
                       by: ["tea": DKPlace(pc: "honey_dipper", at: "dip")]),
        "rosepetal": DKIng(n: "Rose petals", s: "rose", p: 4, c: [345, 60, 82], w: 1, pc: "rose_petal", at: "float"),
        "milk": DKIng(n: "Milk", p: 2, c: [34, 40, 86], w: 6, lt: true, pcic: "ic_milk"),
        "oatmilk": DKIng(n: "Oat milk", s: "oat", p: 3, c: [36, 45, 82], w: 6, lt: true, ic: "oatmilk"),
        "taro": DKIng(n: "Taro", p: 3, c: [272, 44, 60], w: 4, bbase: true, ic: "taro"),
        "matcha": DKIng(n: "Matcha", p: 4, c: [92, 58, 44], w: 4, bbase: true, ic: "matcha"),
        "brownsugar": DKIng(n: "Brown sugar", p: 3, c: [26, 70, 40], w: 2, bbase: true, tiger: true, ic: "brownsugar"),
        "pearls": DKIng(n: "Tapioca pearls", cn: "Pearls", s: "bubble", p: 3, pc: "boba_pearls", at: "pearls", one: true),
        "popstraw": DKIng(n: "Strawberry popping boba", cn: "Berry pops", s: "strawberry pop", p: 4, pc: "pop_strawberry", at: "floor"),
        "popmango": DKIng(n: "Mango popping boba", cn: "Mango pops", s: "mango pop", p: 4, pc: "pop_mango", at: "floor"),
        "lychee": DKIng(n: "Lychee jelly", cn: "Lychee", s: "lychee", p: 3, pc: "lychee_jelly", at: "mid"),
        "rainbow": DKIng(n: "Rainbow jelly", cn: "Rainbow", s: "rainbow", p: 3, pc: "rainbow_jelly", at: "mid"),
        "mochi": DKIng(n: "Mochi", p: 4, pc: "mochi", at: "floor", one: true),
        "pudding": DKIng(n: "Pudding", p: 4, pc: "pudding", at: "floor", one: true),
        "mango": DKIng(n: "Mango", p: 3, c: [40, 95, 58], w: 2, pc: "mango_cubes", at: "floor"),
        "ice": DKIng(n: "Ice", s: "iced", p: 1, pc: "ice_d", at: "ice", one: true),
    ]

    /// Secret recipes: exactly these ingredients (any order, any touch) → this name and colour.
    static let secrets: [(dk: String, name: String, set: [String], colour: [Double])] = [
        ("juice", "Sunrise Splash", ["orange", "strawberry", "peach"], [14, 90, 62]),
        ("juice", "Summer Garden", ["watermelon", "apple", "lemon", "mint"], [356, 75, 72]),
        ("juice", "Green Garden Glow", ["apple", "celery", "kale", "lemon"], [86, 62, 52]),
        ("juice", "Golden Bunny", ["carrot", "orange", "peach"], [28, 96, 56]),
        ("fizz", "Peach Celebration", ["sparkling", "orange", "peach"], [30, 92, 74]),
        ("fizz", "Blushing Bubbles", ["sparkling", "raspberry", "rose", "lemon"], [340, 75, 76]),
        ("fizz", "Garden Sparkle", ["sparkling", "cucumber", "lemon", "elderflower"], [78, 52, 80]),
        ("fizz", "Twilight Fizz", ["sparkling", "blueflower", "lemon", "peach"], [266, 55, 70]),
        ("tea", "Sunshine Tea", ["chamomile", "honey", "lemon"], [46, 90, 62]),
        ("tea", "Rose Garden Tea", ["blacktea", "rosepetal", "peach"], [12, 70, 52]),
        ("boba", "Tiger Milk Tea", ["brownsugar", "blacktea", "milk", "pearls"], [30, 50, 64]),
        ("boba", "Taro Cloud", ["taro", "milk", "pearls", "pudding"], [272, 38, 76]),
        ("boba", "Matcha Mochi Dream", ["matcha", "oatmilk", "mochi"], [94, 44, 66]),
        ("boba", "Strawberry Sparkle Tea", ["greentea", "strawberry", "popstraw", "lychee"], [352, 70, 74]),
    ]

    static let strawColours: [String: String] = ["coral": "#E8705A", "sage": "#86B06A", "butter": "#F0BE45", "blue": "#6FA8DC"]
    /// The touch step's options, in order (after "None").
    static let strawOrder = ["coral", "sage", "butter", "blue"]
    static let bowOrder = ["coral", "butter", "blue", "sage"]

    static let alpha: [String: Double] = ["juice": 0.86, "fizz": 0.5, "tea": 0.7, "boba": 0.88]          // DKA
    static let level: [String: Double] = ["juice": 0.17, "fizz": 0.13, "tea": 0.2, "boba": 0.14]         // DKLIQ
    static let levelByGlass: [String: Double] = ["boba_bulb": 0.25]                                     // DKLIQG

    // MARK: Pictures and glasses (filled by DKLoader: the app's from cafe_data.json)

    static let glasses: [String: DKGlass] = DKLoader.glasses()
    static let pieces: [String: DKPic] = DKLoader.pieces()
    static let icons: [String: DKPic] = DKLoader.icons()
    static let pcs: [String: DKPic] = DKLoader.pcs()

    // MARK: Rules

    static func ing(_ k: String) -> DKIng { ings[k] ?? DKIng(n: k, p: 0) }

    /// dkPlace: the drink's own placement, else the ingredient's.
    static func place(_ type: String, _ k: String) -> DKPlace {
        let d = ing(k)
        return d.by[type] ?? DKPlace(pc: d.pc, at: d.at)
    }

    static func secret(_ look: CafeDrinkLook) -> (dk: String, name: String, set: [String], colour: [Double])? {
        secrets.first { $0.dk == look.dk && $0.set.count == look.adds.count && $0.set.allSatisfy(look.adds.contains) }
    }

    static func cost(_ adds: [String]) -> Int { adds.reduce(0) { $0 + ing($1).p } }

    /// dkReady: what "Make it" waits for.
    static func ready(_ type: String, _ a: [String]) -> Bool {
        switch type {
        case "fizz": return a.contains("sparkling")
        case "tea": return a.contains { ing($0).base != nil }
        case "boba": return a.contains { ing($0).base != nil || ing($0).bbase }
        default: return a.contains { ing($0).c != nil }
        }
    }

    /// dkHasLiquid (milk alone counts in a bubble tea, unlike for "ready").
    static func hasLiquid(_ look: CafeDrinkLook) -> Bool {
        let a = look.adds
        switch look.dk {
        case "fizz": return a.contains("sparkling")
        case "tea": return a.contains { ing($0).base != nil }
        case "boba": return a.contains { ing($0).base != nil || ing($0).bbase || ing($0).lt }
        default: return a.contains { ing($0).c != nil }
        }
    }

    static func jsRound(_ v: Double) -> Double { (v + 0.5).rounded(.down) }

    /// dkColour: [hue, sat, light], or nil (no colour).
    static func colour(_ look: CafeDrinkLook) -> [Double]? {
        if let s = secret(look) { return s.colour }
        let cs = look.adds.map(ing).filter { $0.c != nil }
        if cs.isEmpty { return nil }
        if look.adds.contains("blueflower") && look.adds.contains("lemon") { return [272, 55, 66] }
        var x = 0.0, y = 0.0, s = 0.0, l = 0.0, W = 0.0
        let allLt = cs.allSatisfy(\.lt)
        for d in cs {
            let c = d.c!, w = d.w ?? 1, a = c[0] * .pi / 180
            if !d.lt || allLt { x += cos(a) * w; y += sin(a) * w }
            s += c[1] * w; l += c[2] * w; W += w
        }
        let hue = (atan2(y, x) * 180 / .pi + 360).truncatingRemainder(dividingBy: 360)
        return [jsRound(hue), jsRound(s / W), jsRound(l / W)]
    }

    /// dkHsla: a colour at an alpha; no colour: a fizz is pale blue (whatever alpha was asked), others clear.
    static func hsla(_ c: [Double]?, fizz: Bool, _ a: Double) -> DKColour {
        if let c { return DKColour(h: c[0], s: c[1], l: c[2], a: a) }
        return fizz ? DKColour(h: 195, s: 60, l: 92, a: 0.42) : DKColour(h: 0, s: 0, l: 0, a: 0)
    }

    static func liquidColour(_ look: CafeDrinkLook) -> DKColour {
        hsla(colour(look), fizz: look.dk == "fizz", alpha[look.dk] ?? 0.86)
    }

    static func overlayColour(_ look: CafeDrinkLook) -> DKColour {
        hsla(colour(look), fizz: look.dk == "fizz", look.dk == "fizz" ? 0.07 : look.dk == "boba" ? 0.1 : 0.15)
    }

    /// The surface oval's colour.
    static func surfaceColour(_ look: CafeDrinkLook) -> DKColour {
        guard let c = colour(look) else { return DKColour(h: 195, s: 60, l: 96, a: 0.5) }
        return DKColour(h: c[0], s: c[1], l: min(95, c[2] + (look.dk == "boba" ? 8 : 11)), a: look.dk == "fizz" ? 0.55 : 0.94)
    }

    /// dkAutoName (when it isn't a secret recipe).
    static func autoName(_ look: CafeDrinkLook) -> String {
        let t = look.dk, a = look.adds
        func lc(_ k: String) -> String { (ing(k).s ?? ing(k).n).lowercased() }
        func cap(_ s: String) -> String { s.prefix(1).uppercased() + s.dropFirst() }
        if t == "tea" {
            let b = a.first { ing($0).base != nil }, ex = a.first { ing($0).base == nil }
            return cap((ex.map { lc($0) + " " } ?? "") + (b.flatMap { ing($0).base } ?? "tea"))
        }
        if t == "boba" {
            let milky = a.contains { ing($0).lt }
            let b = ["taro", "matcha", "blacktea", "greentea", "brownsugar"].first(where: a.contains)
            let base: String
            switch b {
            case "taro": base = "taro milk tea"
            case "matcha": base = milky ? "matcha milk tea" : "matcha tea"
            case "blacktea": base = milky ? "milk tea" : "black tea"
            case "greentea": base = milky ? "green milk tea" : "green tea"
            case "brownsugar": base = "brown sugar milk"
            default: base = "bubble tea"
            }
            let ex = a.first { ing($0).base == nil && !ing($0).bbase && !ing($0).lt && $0 != "ice" }
            return cap((ex.map { lc($0) + " " } ?? "") + base)
        }
        let ks = a.filter { !["sparkling", "mint", "lemon"].contains($0) }.prefix(2).map(lc)
        let n = (ks.isEmpty ? (t == "fizz" ? "sparkling " : "") : ks.joined(separator: " & ") + " ") + (types[t]?.noun ?? "drink")
        return cap(n)
    }

    /// A drink's name: its secret recipe's, else dkAutoName.
    static func name(_ look: CafeDrinkLook) -> String { secret(look)?.name ?? autoName(look) }

    static func cupName(_ look: CafeDrinkLook) -> String {
        types[look.dk]?.cups.first { $0.key == look.cup }?.name ?? "glass"
    }

    /// dkIconSrc: the shop icon's picture (dk.i, else a PC icon, else the juice / fizz / own piece).
    static func icon(_ k: String) -> DKPic? {
        let d = ing(k)
        if let ic = d.ic, let p = icons[ic] { return p }
        if let pc = d.pcic, let p = pcs[pc] { return p }
        let pc = d.by["juice"]?.pc ?? d.by["fizz"]?.pc ?? d.pc
        return pc.flatMap { pieces[$0] }
    }
}

// MARK: - Glasses, pictures, colours

/// A picture: its asset name and size (px).
struct DKPic: Equatable { let name: String; let w: Double; let h: Double }

/// A glass from glasses.json: its picture, the inside's box, its outline every 4 rows, the front edge of its opening and
/// (bubble tea) the front edge of its floor.
struct DKGlass {
    let key: String
    let w, h, top, bottom, left, right: Double
    let rows: [[Double]]        // [y, left, right] every 4th row of the inside, top down
    let front: Double?
    let floor: Double?
    let src: String             // the see-through glass picture
    let inm: String             // the inside's shape (black + alpha)

    var H: Double { bottom - top }
    var iw: Double { right - left }
    var wide: Bool { iw / H > 1.1 }
    /// `G.front || G.top`
    var frontOrTop: Double { (front ?? 0) != 0 ? front! : top }

    /// dkRow: the measured row nearest y (ties keep the upper one) → (left, right).
    func row(_ y: Double) -> (Double, Double) {
        var b = rows[0]
        for r in rows where abs(r[0] - y) < abs(b[0] - y) { b = r }
        return (b[1], b[2])
    }
}

/// hsla(h, s%, l%, a).
struct DKColour: Equatable {
    var h, s, l, a: Double

    /// CSS hsl → sRGB, 0...1.
    var rgb: (r: Double, g: Double, b: Double) {
        let s = self.s / 100, l = self.l / 100
        let hh = (h.truncatingRemainder(dividingBy: 360) + 360).truncatingRemainder(dividingBy: 360)
        func f(_ n: Double) -> Double {
            let k = (n + hh / 30).truncatingRemainder(dividingBy: 12)
            let a = s * min(l, 1 - l)
            return l - a * max(-1, min(k - 3, 9 - k, 1))
        }
        return (f(0), f(8), f(4))
    }

    var css: String {
        func n(_ v: Double) -> String { v == v.rounded() ? String(Int(v)) : String(v) }
        return "hsla(\(n(h)),\(n(s))%,\(n(l))%,\(n(a)))"
    }
}

// MARK: - The pieces (dkPieces)

struct DKPiece: Equatable {
    enum Layer: String { case inside = "in", over, under, dip }
    let k: String               // the ingredient
    let pc: String              // the piece picture
    let x, y, w, h: Double      // centre and size (glass px)
    let r: Double               // turn, degrees clockwise
    var flip = false            // mirrored first
    let lay: Layer
    var fl = false              // floats (bobs)
    var op = 0.0                // 0: opaque, else this opacity
    var j = 0                   // which of this ingredient's pieces
}

struct DKLayout {
    let pieces: [DKPiece]
    let liq: Bool
    let liqY: Double
}

extension DK {
    /// The liquid's top (glass px).
    static func liquidTop(_ look: CafeDrinkLook, _ G: DKGlass) -> Double {
        let a = G.top + G.H * (levelByGlass[look.cup] ?? level[look.dk] ?? 0.17)
        let b = (look.dk == "juice" || look.dk == "boba") && (G.front ?? 0) != 0 ? G.front! + G.H * 0.1 : 0
        return max(a, b)
    }

    static func clamp(_ v: Double, _ lo: Double, _ hi: Double) -> Double { max(lo, min(hi, v)) }

    /// Where every piece goes, in the glass's own px (the sim's dkPieces).
    static func layout(_ look: CafeDrinkLook, _ G: DKGlass) -> DKLayout {
        var out: [DKPiece] = []
        let H = G.H, iw = G.iw, fizz = look.dk == "fizz", boba = look.dk == "boba", liq = hasLiquid(look)
        let liqY = liquidTop(look, G)
        func sz(_ pc: String, _ f: Double) -> (w: Double, h: Double)? {
            guard let p = pieces[pc] else { return nil }
            let w = iw * f
            return (w, w * p.h / p.w)
        }
        let wide = G.wide
        let floorKs = look.adds.filter { place(look.dk, $0).at == "floor" }, two = floorKs.count <= 2
        let pk = look.adds.first { place(look.dk, $0).at == "pearls" }
        let pS = pk.flatMap { k in place(look.dk, k).pc.flatMap { sz($0, 0.3) } }
        let lift = pS.map { $0.h * 1.15 } ?? 0
        let FB = (G.floor ?? 0) != 0 ? G.floor! : G.bottom
        let FL: [(Double, Double)] = [(0.3, 0), (0.7, 0), (0.5, 0.72), (0.24, 0.85), (0.76, 0.85), (0.5, 1.45)]
        let FLOATX = [0.36, 0.64, 0.5, 0.25, 0.75]
        var fi = 0, fo = 0
        for (ii, k) in look.adds.enumerated() {
            let pl = place(look.dk, k)
            guard let pc = pl.pc, let pic = pieces[pc] else { continue }
            let seed = Double(((ii + 1) * 37 + k.count * 13) % 100) / 100
            let d = ing(k)
            switch pl.at {
            case "floor":
                let n = (d.one || !two) ? 1 : 2
                let s = sz(pc, fizz ? 0.4 : wide ? 0.22 : boba ? 0.27 : 0.31)!
                var j = 0
                while j < n && fi < FL.count {
                    let (fx, lv) = FL[fi]
                    let y = FB - lift - s.h * 0.48 - lv * s.h * 0.72
                    let (x0, x1) = G.row(y)
                    out.append(DKPiece(k: k, pc: pc, x: clamp(x0 + (x1 - x0) * fx, x0 + s.w * 0.3, x1 - s.w * 0.3), y: y, w: s.w, h: s.h,
                                       r: seed * 50 - 25 + (j > 0 ? 35 : 0), flip: j % 2 == 1, lay: .inside, j: j))
                    j += 1; fi += 1
                }
            case "pearls":
                guard let pS else { continue }
                for (j, (fx, lv)) in [(0.2, 0.0), (0.5, 0), (0.8, 0), (0.35, 0.62), (0.65, 0.62)].enumerated() {
                    let y = FB - pS.h * 0.5 - lv * pS.h
                    let (x0, x1) = G.row(y)
                    out.append(DKPiece(k: k, pc: pc, x: clamp(x0 + (x1 - x0) * fx, x0 + pS.w * 0.34, x1 - pS.w * 0.34), y: y, w: pS.w, h: pS.h,
                                       r: Double((j * 47) % 40 - 20), flip: j % 2 == 1, lay: .inside, j: j))
                }
            case "wall":
                let s = sz(pc, wide ? 0.3 : 0.46)!, y = G.top + H * (wide ? 0.55 : 0.52)
                let (x0, _) = G.row(y)
                out.append(DKPiece(k: k, pc: pc, x: x0 + s.w * 0.42, y: y, w: s.w, h: s.h, r: -6, lay: .inside))
            case "side":
                let s = sz(pc, 0.44)!, y = G.top + H * 0.4
                let (_, x1) = G.row(y)
                out.append(DKPiece(k: k, pc: pc, x: x1 - s.w * 0.4, y: y, w: s.w, h: s.h, r: 14, lay: .inside))
            case "mid":
                let s = sz(pc, fizz ? 0.36 : 0.3)!
                for (j, fx) in [0.32, 0.68].enumerated() {
                    let y = G.top + H * (0.48 + Double(j) * 0.1)
                    let (x0, x1) = G.row(y)
                    out.append(DKPiece(k: k, pc: pc, x: x0 + (x1 - x0) * fx, y: y, w: s.w, h: s.h, r: j > 0 ? 18 : -12, lay: .inside, j: j))
                }
            case "float":
                let n = d.one ? 1 : 2
                let s = sz(pc, fizz ? 0.34 : boba ? 0.36 : wide ? 0.2 : 0.27)!
                for j in 0..<n {
                    let fx = FLOATX[fo % 5]; fo += 1
                    let y = liq ? liqY + s.h * 0.1 : G.bottom - s.h * 0.5
                    let (x0, x1) = G.row(y)
                    out.append(DKPiece(k: k, pc: pc, x: clamp(x0 + (x1 - x0) * fx, x0 + s.w * 0.3, x1 - s.w * 0.3), y: y, w: s.w, h: s.h,
                                       r: seed * 40 - 20 + Double(j) * 28, lay: .inside, fl: liq, j: j))
                }
            case "top":
                let s = sz(pc, 0.4)!, y = G.top + H * 0.07 + s.h * 0.5
                let (_, x1) = G.row(y)
                out.append(DKPiece(k: k, pc: pc, x: x1 - s.w * 0.42, y: y, w: s.w, h: s.h, r: 8, lay: .inside))
            case "rim":
                let w = min(G.w * (fizz ? 0.62 : 0.46), G.h * 0.27), h = w * pic.h / pic.w
                let (_, x1) = G.row(G.top)
                out.append(DKPiece(k: k, pc: pc, x: x1 - w * 0.06, y: G.top - h * 0.12, w: w, h: h, r: 10, lay: .over))
            case "lean":
                let h = H * (wide ? 1 : 0.64), w = h * pic.w / pic.h
                out.append(DKPiece(k: k, pc: pc, x: G.left + iw * 0.4, y: G.bottom - h * 0.5 - H * (wide ? 0.02 : 0.12), w: w, h: h, r: -10, lay: .under))
            case "ice":
                let C = ["ice_a", "ice_b", "ice_c", "ice_d"]
                let L: [(Double, Double, Double, Double)] = [(0.18, -0.2, 0.27, -8), (0.46, -0.3, 0.29, 6), (0.76, -0.16, 0.27, 14),
                                                            (0.3, 0.38, 0.25, -18), (0.6, 0.42, 0.24, 10), (0.85, 0.5, 0.22, -4)]
                for (j, (fx, dy, f, r)) in L.enumerated() {
                    let ipc = C[j % 4]
                    guard let p = pieces[ipc] else { continue }
                    let w = iw * f, h = w * p.h / p.w
                    let y = (liq ? liqY : G.bottom - h * 0.6) + dy * h
                    let (x0, x1) = G.row(y)
                    out.append(DKPiece(k: k, pc: ipc, x: clamp(x0 + (x1 - x0) * fx, x0 + w * 0.34, x1 - w * 0.34), y: y, w: w, h: h, r: r,
                                       flip: j == 4, lay: .inside, fl: liq, op: j > 2 ? 0.72 : 0, j: j))
                }
            case "dip":
                let w = iw * 0.58, h = w * pic.h / pic.w
                out.append(DKPiece(k: k, pc: pc, x: G.left + iw * 0.6, y: G.top + H * 0.4, w: w, h: h, r: 4, lay: .dip))
            default:
                break
            }
        }
        return DKLayout(pieces: out, liq: liq, liqY: liqY)
    }

    /// The room above the glass for a rim slice, a straw (.17) or a honey dipper (.1).
    static func headroom(_ look: CafeDrinkLook) -> Double {
        let at = look.adds.map { place(look.dk, $0).at }
        if at.contains("rim") || (look.touch != nil && types[look.dk]?.straw == true) { return 0.17 }
        if at.contains("dip") { return 0.1 }
        return 0.03
    }

    /// dkArt: where the glass box goes in a W x H box (standing: its bottom on the box's bottom), and its scale k.
    static func fit(_ look: CafeDrinkLook, _ G: DKGlass, _ W: Double, _ H: Double, standing: Bool) -> (x: Double, y: Double, gw: Double, gh: Double, k: Double) {
        let up = headroom(look)
        let k = min(W / G.w, H / (G.h * (1 + up))) * 0.94
        let gw = G.w * k, gh = G.h * k
        let x = (W - gw) / 2 + (G.w / 2 - (G.left + G.right) / 2) * k
        let y = standing ? H - gh : (H - gh * (1 + up)) / 2 + gh * up
        return (x, y, gw, gh, k)
    }

    /// The straw's box before its 10° turn about its bottom centre (top is above the picture).
    static func strawBox(_ look: CafeDrinkLook, _ G: DKGlass) -> CGRect {
        let yb = G.bottom - G.H * 0.05, len = yb + G.h * 0.12
        let w = look.dk == "boba" ? G.iw * 0.2 : G.w * 0.07, x = G.left + G.iw * 0.42
        return CGRect(x: x - w / 2, y: yb - len, width: w, height: len)
    }

    /// The ribbon's box (round a stemmed fizz glass's stem, else on the front).
    static func bowBox(_ look: CafeDrinkLook, _ G: DKGlass, bow: DKPic) -> CGRect {
        let fizz = look.dk == "fizz"
        let w = G.w * (fizz ? 0.5 : 0.3), h = w * bow.h / bow.w
        let stem = fizz && G.bottom < G.h * 0.8
        let y = stem ? G.bottom + h * 0.15 : G.top + G.H * 0.62
        return CGRect(x: G.left + G.iw / 2 - w / 2, y: y - h / 2, width: w, height: h)
    }

    /// The surface oval (juice, fizz, bubble tea below the rim's front edge): left, width, centre y, height.
    static func surface(_ look: CafeDrinkLook, _ G: DKGlass, liqY: Double) -> CGRect? {
        guard ["juice", "fizz", "boba"].contains(look.dk), liqY > G.frontOrTop + 2 else { return nil }
        let (x0, x1) = G.row(liqY), sw = x1 - x0
        return CGRect(x: x0, y: liqY - sw * 0.15 / 2, width: sw, height: sw * 0.15)
    }
}
