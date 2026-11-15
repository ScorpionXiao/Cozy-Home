import UIKit

/// Vibration (haptic feedback), all in one place.
///
/// Rule from the audio plan: plain buttons don't vibrate; only actions with an outcome do
/// (picking, placing, buying, finishing, something going wrong).
///
///   selection  picking an option, switching tabs, furniture snapping to a new square
///   light      placing furniture, a confirming tap, copying a code
///   medium     a big moment (reserved for mini-game highlights)
///   success    planted a treehouse, moved in, bought something, a friend moved in
///   warning    can't place it here, not enough coins, delete / leave confirmations
///   error      house code not found, network or permission errors
///
/// Players can switch vibration off in House settings → Me.
@MainActor
enum Haptics {
    /// UserDefaults key behind the House settings switch (on unless switched off).
    static let settingKey = "hapticsOn"

    static var isOn: Bool {
        UserDefaults.standard.object(forKey: settingKey) as? Bool ?? true
    }

    private static let selectionGenerator = UISelectionFeedbackGenerator()
    private static let lightGenerator = UIImpactFeedbackGenerator(style: .light)
    private static let mediumGenerator = UIImpactFeedbackGenerator(style: .medium)
    private static let notificationGenerator = UINotificationFeedbackGenerator()

    /// Wakes the engine so the next vibration has no delay (call when a drag starts).
    static func prepare() {
        guard isOn else { return }
        selectionGenerator.prepare()
        lightGenerator.prepare()
    }

    static func selection() {
        guard isOn else { return }
        selectionGenerator.selectionChanged()
    }

    static func light() {
        guard isOn else { return }
        lightGenerator.impactOccurred()
    }

    static func medium() {
        guard isOn else { return }
        mediumGenerator.impactOccurred()
    }

    static func success() {
        guard isOn else { return }
        notificationGenerator.notificationOccurred(.success)
    }

    static func warning() {
        guard isOn else { return }
        notificationGenerator.notificationOccurred(.warning)
    }

    static func error() {
        guard isOn else { return }
        notificationGenerator.notificationOccurred(.error)
    }
}
