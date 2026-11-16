import Foundation
import CoreGraphics

/// The character a player made in the character creator (onboarding).
///
/// A character is a stack of pictures from the original character sheet, all in
/// Assets.xcassets/Onboarding: an outfit, a head (skin), eyes, a mouth, hair in one of three
/// colours, and up to three accessories. The numbers below index those pictures, e.g.
/// `ob_hair_<hair>_<hairColor>`, `ob_outfit_<outfit + 1>`.
///
/// It's saved on the phone (one character for all your treehouses) and sent to the other players
/// in your presence document (`look`), so everyone sees the character you made.
struct AvatarLook: Codable, Equatable, Hashable {
    var skin = 1
    var hair = 0
    var hairColor = 0
    var eyes = 2
    var mouth = 1
    var outfit = 6
    var accs: [Int] = [1]
    /// One of the five ready-made characters (Config/Characters.swift). When set, it's drawn instead of the layers
    /// below, with its own front, back and side pictures. Every new player picks one.
    var character: String? = nil

    /// The ready-made character, if this look is one.
    var preset: PlayerCharacter? { Characters.named(character) }

    static func preset(_ id: String) -> AvatarLook {
        var look = AvatarLook()
        look.character = id
        return look
    }

    // MARK: Choices (in the order the creator shows them)

    static let skins: [(name: String, hex: String)] = [("Peach", "#FDD2A9"), ("Warm tan", "#E7A776"), ("Copper", "#D27D3D"), ("Deep brown", "#774226")]
    static let hairColors: [(name: String, hex: String)] = [("Dark brown", "#673920"), ("Chestnut", "#A15D35"), ("Honey brown", "#C0783F")]
    static let hairs = ["Big curls", "Side part", "Top bun", "Cloud bob", "Pudding bob", "Center part", "Soft bowl cut", "Neat side part", "Short bowl", "Short curls", "Soft quiff", "Tousled crop"]
    static let outfits = ["Overalls", "Sweatshirt", "Jacket", "Peach dress", "Sailor top", "Apron", "Raincoat", "Pajamas"]
    static let accessories = ["Hair clip", "Glasses", "Kerchief"]
    static let eyeNames = ["Soft dots", "Happy", "Relaxed", "Awake", "Wink"]
    static let mouthNames = ["Slight smile", "Gentle smile", "Quiet", "Little o", "Side smile"]

    static func random() -> AvatarLook {
        AvatarLook(skin: .random(in: 0..<skins.count), hair: .random(in: 0..<hairs.count),
                   hairColor: .random(in: 0..<hairColors.count), eyes: .random(in: 0..<eyeNames.count),
                   mouth: .random(in: 0..<mouthNames.count), outfit: .random(in: 0..<outfits.count),
                   accs: Bool.random() ? [Int.random(in: 0..<accessories.count)] : [])
    }

    /// The puzzled face from the design ("Hmm, where is it?"): also used while decorating.
    var puzzled: AvatarLook {
        var copy = self
        copy.eyes = 3
        copy.mouth = 3
        return copy
    }

    // MARK: Layers

    /// Which part of the character to draw.
    enum Variant: String { case front, back, thinking, left, right }

    struct Layer {
        let asset: String
        let frame: CGRect           // where it goes in the 300 x 370 character box
        var tilt: CGFloat = 0       // degrees (the hair clip sits at an angle)
    }

    /// The character box all layer frames are in.
    static let box = CGSize(width: 300, height: 370)

    private static let faceFrame = CGRect(x: 6.6, y: -12.8, width: 286.7, height: 286.7)
    private static let hairFrames: [CGRect] = [
        CGRect(x: 5.0, y: -3, width: 290, height: 206.5),
        CGRect(x: 8.0, y: 3, width: 284, height: 190.3),
        CGRect(x: 25.0, y: -25, width: 250, height: 217.2),
        CGRect(x: 8.0, y: -34.1, width: 286.7, height: 286.7),
        CGRect(x: 7.2, y: -35.8, width: 286.7, height: 286.7),
        CGRect(x: 6.4, y: -21.8, width: 286.7, height: 286.7),
        CGRect(x: 6.6, y: -21.8, width: 286.7, height: 286.7),
        CGRect(x: 10.3, y: -21.8, width: 286.7, height: 286.7),
        CGRect(x: 11.7, y: -21.8, width: 286.7, height: 286.7),
        CGRect(x: 10.3, y: -21.8, width: 286.7, height: 286.7),
        CGRect(x: 8.3, y: -21.8, width: 286.7, height: 286.7),
        CGRect(x: 10.0, y: -21.8, width: 286.7, height: 286.7)
    ]
    private static let outfitFrames: [CGRect] = [
        CGRect(x: 81, y: 196, width: 138, height: 140.9),
        CGRect(x: 81, y: 196, width: 138, height: 143.0),
        CGRect(x: 81, y: 196, width: 138, height: 142.0),
        CGRect(x: 81, y: 196, width: 138, height: 141.9),
        CGRect(x: 81, y: 196, width: 138, height: 143.9),
        CGRect(x: 81, y: 196, width: 138, height: 147.1),
        CGRect(x: 81, y: 196, width: 138, height: 138.9),
        CGRect(x: 81, y: 196, width: 138, height: 141.0)
    ]
    /// The three original hairstyles wear the clip higher up.
    private static let clipHigh = [true, true, true, false, false, false, false, false, false, false, false, false]

    /// Bottom to top. The back view is the same character without a face.
    func layers(_ variant: Variant = .front) -> [Layer] {
        let look = (variant == .thinking ? puzzled : self).clamped
        let hasFace = variant != .back
        var list = [Layer(asset: "ob_outfit_\(look.outfit + 1)", frame: Self.outfitFrames[look.outfit])]
        if look.accs.contains(2) {
            list.append(Layer(asset: "ob_acc_3", frame: CGRect(x: 104, y: 188, width: 92, height: 52.5)))
        }
        list.append(Layer(asset: "ob_head_\(look.skin)", frame: Self.faceFrame))
        if hasFace {
            list.append(Layer(asset: "ob_eyes_\(look.eyes + 1)", frame: Self.faceFrame))
            list.append(Layer(asset: "ob_mouth_\(look.mouth + 1)", frame: Self.faceFrame))
        }
        list.append(Layer(asset: "ob_hair_\(look.hair)_\(look.hairColor)", frame: Self.hairFrames[look.hair]))
        if look.accs.contains(1), hasFace {
            list.append(Layer(asset: "ob_acc_2", frame: CGRect(x: 89, y: 132.8, width: 122, height: 53.3)))
        }
        if look.accs.contains(0) {
            list.append(Self.clipHigh[look.hair]
                ? Layer(asset: "ob_acc_1", frame: CGRect(x: 196, y: 22, width: 44, height: 34.4), tilt: 20)
                : Layer(asset: "ob_acc_1n", frame: CGRect(x: 203.8, y: 54.4, width: 40, height: 31.3), tilt: 20))
        }
        return list
    }

    /// Same look with every number inside its range (a look from another app version can't crash the drawing).
    var clamped: AvatarLook {
        func fit(_ v: Int, _ n: Int) -> Int { min(max(v, 0), n - 1) }
        return AvatarLook(skin: fit(skin, Self.skins.count), hair: fit(hair, Self.hairs.count),
                          hairColor: fit(hairColor, Self.hairColors.count), eyes: fit(eyes, Self.eyeNames.count),
                          mouth: fit(mouth, Self.mouthNames.count), outfit: fit(outfit, Self.outfits.count),
                          accs: accs.filter { (0..<Self.accessories.count).contains($0) },
                          character: Characters.named(character)?.id)
    }

    // MARK: Saving

    /// Firestore fields (presence document, `look`).
    var fields: [String: Any] {
        var d: [String: Any] = ["skin": skin, "hair": hair, "hairColor": hairColor, "eyes": eyes, "mouth": mouth,
                                "outfit": outfit, "accs": accs]
        if let character { d["character"] = character }
        return d
    }

    init(skin: Int = 1, hair: Int = 0, hairColor: Int = 0, eyes: Int = 2, mouth: Int = 1, outfit: Int = 6, accs: [Int] = [1],
         character: String? = nil) {
        self.skin = skin
        self.hair = hair
        self.hairColor = hairColor
        self.eyes = eyes
        self.mouth = mouth
        self.outfit = outfit
        self.accs = accs
        self.character = character
    }

    init?(fields: Any?) {
        guard let d = fields as? [String: Any] else { return nil }
        func int(_ key: String) -> Int { (d[key] as? NSNumber)?.intValue ?? 0 }
        self.init(skin: int("skin"), hair: int("hair"), hairColor: int("hairColor"), eyes: int("eyes"),
                  mouth: int("mouth"), outfit: int("outfit"),
                  accs: (d["accs"] as? [Any] ?? []).compactMap { ($0 as? NSNumber)?.intValue },
                  character: d["character"] as? String)
        self = clamped
    }

    private static let storageKey = "avatarLook"

    /// The character saved on this phone, or nil if the player hasn't made one yet.
    static func loadSaved() -> AvatarLook? {
        guard let data = UserDefaults.standard.data(forKey: storageKey) else { return nil }
        return (try? JSONDecoder().decode(AvatarLook.self, from: data))?.clamped
    }

    func save() {
        if let data = try? JSONEncoder().encode(self) {
            UserDefaults.standard.set(data, forKey: Self.storageKey)
        }
    }
}
