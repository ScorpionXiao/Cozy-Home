import Foundation
import CoreGraphics
import UIKit

// The bouquet table's tables and drawing maths, ported from Shannon's café sim (`tools/cafe-sim.src.html`, 17 Nov:
// PRICE, RARE, FILLER, SZ, FAN, FILL, tiltMax, W2, layers(look, 'flowers'), art(), covers(), pickStem(),
// finishBouquet()'s naming). Everything is in the bouquet's own "sheet px": (0, 0) is the bottom centre of the paper,
// y goes up as negative; the table draws it at ×0.48 (BK) with that point at (187.5, 614.9) on the board.

// MARK: - A bouquet

/// One flower in an arranged bouquet: which flower, its tilt (degrees) and how far it's lifted (sheet px).
struct CafeStem: Codable, Hashable {
    var s: String
    var a: Double
    var h: Double
}

/// What a bouquet looks like (the sim's flowers look `{stems, arr, wrap, ribbon}`). Gifts and the gift nook draw
/// bouquets from this, so it's Codable. A look without `arr` (older data) is drawn as an even fan.
struct CafeBouquetLook: Codable, Hashable {
    var stems: [String] = []
    var arr: [CafeStem]? = nil
    var wrap: String? = "kraft"
    var ribbon: String? = "coral"
}

/// A bouquet you made (the sim's bag item `{id, kind:'flowers', name, look, by, cost, note}`).
struct CafeBouquet: Codable, Identifiable, Hashable {
    var id = UUID().uuidString
    var kind = "flowers"
    var name: String
    var look: CafeBouquetLook
    var by: String              // who made it (a player id)
    var cost: Int
    var note = ""
}

// MARK: - Tables (verbatim from the sim)

enum FL {
    static let flowers = ["tulip", "rose", "sunflower", "peony", "hydrangea", "lavender", "daisy", "babysbreath", "forgetmenot", "leaves"]
    static let names: [String: String] = ["tulip": "Tulip", "rose": "Rose", "sunflower": "Sunflower", "peony": "Peony", "hydrangea": "Hydrangea",
                                          "lavender": "Lavender", "daisy": "Daisy", "babysbreath": "Baby's breath", "forgetmenot": "Forget-me-not",
                                          "leaves": "Greenery"]
    /// Coins per stem; the rare ones cost more.
    static let price: [String: Int] = ["babysbreath": 2, "leaves": 3, "forgetmenot": 4, "daisy": 4, "tulip": 8, "lavender": 10,
                                       "sunflower": 12, "rose": 14, "hydrangea": 22, "peony": 28]
    static let rare: Set<String> = ["peony", "hydrangea"]
    /// Filler flowers are drawn smaller and land lower, between the main ones.
    static let filler: Set<String> = ["daisy", "babysbreath", "forgetmenot"]
    /// Each stem picture's size in the bouquet.
    static let size: [String: Double] = ["tulip": 0.7, "rose": 0.66, "sunflower": 0.68, "peony": 0.62, "hydrangea": 0.62, "lavender": 0.72,
                                         "leaves": 0.72, "daisy": 0.5, "babysbreath": 0.54, "forgetmenot": 0.5]
    static let maxStems = 12
    /// The bouquet's scale on the table.
    static let bk = 0.48
    /// Where new stems land [tilt a°, lift h]: main flowers fan out, fillers fill the gaps lower down.
    static let fan: [(Double, Double)] = [(0, 18), (-10, 8), (10, 8), (-16, 6), (16, 6), (-6, 32), (6, 32), (-16, 14), (16, 14)]
    static let fill: [(Double, Double)] = [(-7, 6), (7, 6), (-14, 2), (14, 2), (0, 16), (-16, 4), (16, 4), (-11, 12), (11, 12)]
    /// How far a stem may lean: a low flower only a little, a raised one up to 26°.
    static func tiltMax(_ h: Double) -> Double { max(16, min(26, 16 + 0.06 * h)) }

    // The double-layer wrap (W2): its scale, where the old stems stood, where the bow ties, the tie point every stem
    // runs down to, and a stem's usual distance from it.
    static let w2k = 0.92
    static let w2stem = 134.0
    static let w2bow = 30.0
    static let w2root = 70.0
    static let w2d0 = 64.0

    /// Station picture px (bouquet-table.png, 1024 x 1536) → board px, rounded like the sim (`toFixed(1)`).
    static func ax(_ v: Double) -> Double { r1(v * 375 / 1024) }
    static func ay(_ v: Double) -> Double { r1((v + 191) * 375 / 1024) }
    /// JS `+v.toFixed(1)`.
    static func r1(_ v: Double) -> Double { (v * 10).rounded() / 10 }

    /// One column of buckets on the rack: its tap box and where its price tag sits (station picture px).
    struct Column { let k: String; let x0, x1, y0, y1, tx, ty: Double
        /// The bucket's tap box on the board (heights use AX, like the sim).
        var box: CGRect { CGRect(x: FL.ax(x0), y: FL.ay(y0), width: FL.ax(x1 - x0), height: FL.ax(y1 - y0)) }
        var tag: CGPoint { CGPoint(x: FL.ax(tx), y: FL.ay(ty)) }
    }
    static let station: [Column] = {
        let t = CafeData.shared.table("station")
        let cols = (t["cols"] as? [[String: Any]] ?? []).compactMap { c -> Column? in
            func n(_ key: String) -> Double? { (c[key] as? NSNumber)?.doubleValue }
            guard let k = c["k"] as? String, let x0 = n("x0"), let x1 = n("x1"), let y0 = n("y0"), let y1 = n("y1"),
                  let tx = n("tx"), let ty = n("ty") else { return nil }
            return Column(k: k, x0: x0, x1: x1, y0: y0, y1: y1, tx: tx, ty: ty)
        }
        return cols.isEmpty ? fallbackStation : cols
    }()
    /// STATION from make_cafe_sim.py, in case the data table is missing.
    private static let fallbackStation: [Column] = {
        var out: [Column] = []
        let rows: [(Double, Double, Double)] = [(352, 602, 538), (630, 872, 806)]
        let keys = [["tulip", "rose", "sunflower", "peony", "hydrangea"], ["lavender", "daisy", "babysbreath", "forgetmenot", "leaves"]]
        let x0s: [Double] = [90, 262, 435, 615, 787], x1s: [Double] = [255, 427, 607, 780, 960]
        for (r, (y0, y1, ty)) in rows.enumerated() {
            for i in 0..<5 { out.append(Column(k: keys[r][i], x0: x0s[i], x1: x1s[i], y0: y0, y1: y1, tx: ((x0s[i] + x1s[i]) / 2).rounded(.down), ty: ty)) }
        }
        return out
    }()
    /// Where the bouquet stands on the table (the bottom of the paper): STATION px, py → (187.5, 614.9).
    static let origin: CGPoint = {
        let t = CafeData.shared.table("station")
        let px = (t["px"] as? NSNumber)?.doubleValue ?? 512, py = (t["py"] as? NSNumber)?.doubleValue ?? 1488
        return CGPoint(x: ax(px), y: ay(py))
    }()

    /// A stem's straight slice (D.seg): a 2 px slice of the stem picture, 30 px above its end, `x0..x0+w`.
    struct Seg { let src: String; let x0: Double; let w: Double; let top: Double }
    static let seg: [String: Seg] = {
        var out: [String: Seg] = [:]
        for (k, v) in CafeData.shared.table("seg") {
            guard let g = v as? [String: Any], let src = g["src"] as? String else { continue }
            func n(_ key: String) -> Double? { (g[key] as? NSNumber)?.doubleValue }
            out[k] = Seg(src: src, x0: n("x0") ?? 0, w: n("w") ?? 18, top: n("top") ?? 30)
        }
        return out
    }()

    static func pic(_ key: String) -> DKPic? { DK.pcs[key] }

    static func cost(_ arr: [CafeStem]) -> Int { arr.reduce(0) { $0 + (price[$1.s] ?? 0) } }

    /// The bouquet's name (finishBouquet): several kinds (greenery aside) → "Mixed bouquet"; else the most frequent
    /// stem (ties: the first in order): greenery → "Greenery bouquet", else "{Flower} bouquet".
    static func name(_ stems: [String]) -> String {
        let uniq = Set(stems.filter { $0 != "leaves" }).count
        if uniq > 1 { return "Mixed bouquet" }
        var best: String? = nil, bestN = 0
        for s in stems {
            let n = stems.filter { $0 == s }.count
            if n > bestN { best = s; bestN = n }
        }
        guard let main = best else { return "Bouquet" }
        return (main == "leaves" ? "Greenery" : (names[main] ?? main)) + " bouquet"
    }

    /// Where the nth new stem lands (addStem).
    static func place(_ k: String, after arr: [CafeStem]) -> (a: Double, h: Double) {
        let isF = filler.contains(k)
        let nth = arr.filter { filler.contains($0.s) == isF }.count
        return (isF ? fill : fan)[nth % 9]
    }

    /// A bouquet made before stems were arranged by hand: its stems get the table's usual places (vaseArr).
    static func arranged(_ stems: [String]) -> [CafeStem] {
        var out: [CafeStem] = []
        for (i, s) in stems.enumerated() {
            let isF = filler.contains(s)
            let nth = stems.prefix(i).filter { filler.contains($0) == isF }.count
            let p = (isF ? fill : fan)[nth % 9]
            out.append(CafeStem(s: s, a: p.0, h: p.1))
        }
        return out
    }
}

// MARK: - Layers

/// One picture of a bouquet, in its sheet px (the sim's layer `{k, x, y, w, h, r, origin, stem, of, out, clip}`).
struct FLLayer: Identifiable {
    enum Kind: Equatable {
        case piece(String)      // a picture from D.pc (wrap2_back, stem_rose, bow_coral…)
        case segment(String)    // a stem's 2 px slice, stretched (D.seg)
    }
    let id: String
    let kind: Kind
    let x, y, w, h: Double
    var r = 0.0                 // degrees, about the origin
    var ox = 0.5, oy = 0.5      // the origin, as fractions of the box
    var stem: Int? = nil        // a stem picture: its index in arr
    var of: Int? = nil          // a slice: its stem's index
    var out = false             // pulled past its top: it goes back (drawn faint)
    var clip = false            // the old cone's front, cut below its fold

    var key: String? { if case .piece(let k) = kind { return k }; return nil }
    var isStem: Bool { stem != nil }
    var isSegment: Bool { if case .segment = kind { return true }; return false }
    var asset: String? {
        switch kind {
        case .piece(let k): return FL.pic(k)?.name
        case .segment(let s): return FL.seg[s]?.src
        }
    }
}

extension FL {
    /// The sim's `layers(look, 'flowers')`, back to front. `hold`: the stem being dragged (drawn last, in front of the
    /// others but still inside the paper); `out`: that stem is pulled out (faint).
    static func layers(_ look: CafeBouquetLook, hold: Int? = nil, out: Bool = false) -> [FLLayer] {
        var L: [FLLayer] = []
        let st = look.stems, n = st.count, wrap = look.wrap
        let dbl = wrap == "kraft" && pic("wrap2_back") != nil
        let py = dbl ? -w2stem : (wrap != nil ? -140 : -6)
        let spread = min(46, 11 * Double(n - 1))
        if n == 0 && wrap == nil { return [] }

        func put(_ id: String, _ k: String, _ cx: Double, _ by: Double, _ sc: Double = 1, r: Double = 0, ox: Double = 0.5, oy: Double = 0.5,
                 stem: Int? = nil, out: Bool = false, clip: Bool = false) {
            guard let p = pic(k) else { return }
            let w = p.w * sc, h = p.h * sc
            L.append(FLLayer(id: id, kind: .piece(k), x: cx - w / 2, y: by - h, w: w, h: h, r: r, ox: ox, oy: oy, stem: stem, out: out, clip: clip))
        }

        // the paper is drawn twice: the whole cone behind the stems (its inside shows), then only its front flaps
        if dbl { put("back", "wrap2_back", 0, 0, w2k) } else if let wrap { put("back", "wrap_" + wrap, 0, 0, 1) }
        if let arr = look.arr {
            // arranged at the table: each stem has its own tilt and lift, back to front (the held one last)
            var order = Array(arr.indices).filter { $0 != hold }
            if let hold, arr.indices.contains(hold) { order.append(hold) }
            for i in order {
                let o = arr[i], sc = size[o.s] ?? 0.7, isOut = out && i == hold
                guard let p = pic("stem_" + o.s) else { continue }
                if dbl, let g = seg[o.s] {
                    // every stem runs down to the tie point (0, −70); the flower sits on a line from there at its tilt,
                    // its distance set by its lift. Its slice is stretched down to that point over the stem's end.
                    let ar = o.a * .pi / 180, d = w2d0 + o.h, qx = d * sin(ar), qy = -w2root - d * cos(ar)
                    let w = p.w * sc, hh = p.h * sc, ox = (g.x0 + g.w / 2) * sc, u = g.top * sc, sw = g.w * sc, eh = u + d + 3
                    L.append(FLLayer(id: "stem\(i)", kind: .piece("stem_" + o.s), x: qx - ox, y: qy - hh, w: w, h: hh, r: o.a,
                                     ox: pct(ox / w), oy: 1, stem: i, out: isOut))
                    L.append(FLLayer(id: "seg\(i)", kind: .segment(o.s), x: qx - sw / 2, y: qy - u, w: sw, h: eh, r: o.a,
                                     ox: 0.5, oy: pct(u / eh), of: i, out: isOut))
                    continue
                }
                // the old single cone: no stretched slices (the sim's are broken there)
                put("stem\(i)", "stem_" + o.s, o.a * 0.8, py - o.h, sc, r: o.a, ox: 0.5, oy: 1, stem: i, out: isOut)
            }
        } else {
            // an older bouquet: an even fan, the outermost first
            let order = st.enumerated().map { (i, s) in (s: s, i: i, a: n > 1 ? -spread / 2 + spread * Double(i) / Double(n - 1) : 0) }
            let sorted = order.enumerated().sorted { l, r in
                abs(l.element.a) != abs(r.element.a) ? abs(l.element.a) > abs(r.element.a) : l.offset < r.offset
            }.map(\.element)
            for o in sorted {
                put("fan\(o.i)", "stem_" + o.s, o.a * 0.8, py - (abs(o.a) < 8 ? 16 : 0), 0.92, r: o.a, ox: 0.5, oy: 1)
            }
        }
        if dbl { put("front", "wrap2_front", 0, 0, w2k) } else if let wrap { put("front", "wrap_" + wrap, 0, 0, 1, clip: true) }
        if let ribbon = look.ribbon { put("bow", "bow_" + ribbon, 0, dbl ? -w2bow : (wrap != nil ? -46 : py + 26), 0.55) }
        return L
    }

    /// JS `(v*100).toFixed(2)+'%'` read back as a fraction.
    private static func pct(_ v: Double) -> Double { (v * 10000).rounded() / 10000 }

    /// The sim's `art(look, 'flowers', W, H, standing)`: the scale and offset that fit a bouquet into a W x H box
    /// (centred, or standing on the box's bottom edge). Boxes are the layers' own (unrotated) boxes, like the sim.
    static func fit(_ L: [FLLayer], _ W: Double, _ H: Double, standing: Bool = false) -> (k: Double, ox: Double, oy: Double) {
        guard !L.isEmpty else { return (1, W / 2, H) }
        var x0 = Double.infinity, x1 = -Double.infinity, y0 = Double.infinity, y1 = -Double.infinity
        for l in L { x0 = min(x0, l.x); x1 = max(x1, l.x + l.w); y0 = min(y0, l.y); y1 = max(y1, l.y + l.h) }
        let k = min(W / (x1 - x0), H / (y1 - y0)) * 0.94
        let ox = W / 2 - (x0 + x1) / 2 * k
        let oy = standing ? H - y1 * k : H - (H - (y1 - y0) * k) / 2 - y1 * k
        return (k, ox, oy)
    }

    /// A layer drawn at scale k with the bouquet's (0, 0) at (ox, oy): its box, rounded like layHTML (`toFixed(1)`).
    static func rect(_ l: FLLayer, k: Double, ox: Double, oy: Double) -> CGRect {
        CGRect(x: r1(ox + l.x * k), y: r1(oy + l.y * k), width: r1(l.w * k), height: r1(l.h * k))
    }

    /// The axis-aligned box of a layer turned about its origin (what getBoundingClientRect gives).
    static func turnedBox(_ r: CGRect, _ l: FLLayer) -> CGRect {
        guard l.r != 0 else { return r }
        let p = CGPoint(x: r.minX + l.ox * r.width, y: r.minY + l.oy * r.height)
        let t = l.r * .pi / 180, c = cos(t), s = sin(t)
        let pts = [CGPoint(x: r.minX, y: r.minY), CGPoint(x: r.maxX, y: r.minY), CGPoint(x: r.minX, y: r.maxY), CGPoint(x: r.maxX, y: r.maxY)].map { q in
            CGPoint(x: p.x + (q.x - p.x) * c - (q.y - p.y) * s, y: p.y + (q.x - p.x) * s + (q.y - p.y) * c)
        }
        let xs = pts.map(\.x), ys = pts.map(\.y)
        return CGRect(x: xs.min()!, y: ys.min()!, width: xs.max()! - xs.min()!, height: ys.max()! - ys.min()!)
    }
}

// MARK: - Picking what's under the finger

/// Each picture's transparency, read once (the sim's HIT / hitMap).
enum FLHit {
    struct Map { let w: Int; let h: Int; let alpha: [UInt8] }
    private static var maps: [String: Map] = [:]
    private static var missing: Set<String> = []

    /// Read every stem picture and the paper's front flaps up front.
    static func preload() {
        for f in FL.flowers { _ = map("stem_" + f) }
        _ = map("wrap2_front")
    }

    static func map(_ key: String) -> Map? {
        if let m = maps[key] { return m }
        if missing.contains(key) { return nil }
        guard let name = FL.pic(key)?.name, let cg = UIImage(named: name)?.cgImage else { missing.insert(key); return nil }
        let w = cg.width, h = cg.height
        var px = [UInt8](repeating: 0, count: w * h * 4)
        let ok = px.withUnsafeMutableBytes { buf -> Bool in
            guard let ctx = CGContext(data: buf.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                                      space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
            ctx.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: h))
            return true
        }
        guard ok else { missing.insert(key); return nil }
        var alpha = [UInt8](repeating: 0, count: w * h)
        for i in 0..<(w * h) { alpha[i] = px[i * 4 + 3] }
        let m = Map(w: w, h: h, alpha: alpha)
        maps[key] = m
        return m
    }

    /// Is the point (sheet px) on this layer's visible picture? (the sim's covers)
    static func covers(_ l: FLLayer, _ px: Double, _ py: Double) -> Bool {
        let Ox = l.x + l.ox * l.w, Oy = l.y + l.oy * l.h, t = -l.r * .pi / 180
        let dx = px - Ox, dy = py - Oy
        let lx = Ox + dx * cos(t) - dy * sin(t) - l.x, ly = Oy + dx * sin(t) + dy * cos(t) - l.y
        if lx < 0 || ly < 0 || lx >= l.w || ly >= l.h { return false }
        if l.isSegment { return true }                  // the stretched stem is solid stem all the way
        guard let k = l.key, let m = map(k) else { return true }   // not read: fall back to its box
        let row = min(m.h - 1, Int(floor(ly / l.h * Double(m.h)))), col = min(m.w - 1, Int(floor(lx / l.w * Double(m.w))))
        return m.alpha[row * m.w + col] > 70
    }

    /// The topmost flower (its index in arr) whose petal, leaf or stem is under the point; touching the paper's front
    /// flaps picks nothing (the sim's pickStem).
    static func pick(_ L: [FLLayer], _ px: Double, _ py: Double) -> Int? {
        for l in L.reversed() {
            if l.key == "wrap2_front" {
                if covers(l, px, py) { return nil }
                continue
            }
            if l.isStem || l.isSegment, covers(l, px, py) { return l.stem ?? l.of }
        }
        return nil
    }
}
