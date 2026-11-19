import AVFoundation
import UIKit

/// Plays the game's music and sound effects (see the audio plan doc for what plays where).
///
///     Sound.play("deco_place")        // a sound effect
///     Sound.shared.music(.tree)       // background music; crossfades, keeps playing if unchanged
///
/// Every sound is made in code by `Synth`. To use a real recording instead, add a file with the same
/// name to the app (e.g. `deco_place.caf`, `bgm_tree.m4a`): a file always wins over the code.
///
/// Uses the `.ambient` audio session: silent when the phone's ring/silent switch is on, and it
/// mixes with whatever music the player is listening to. Music and effects can be switched off
/// in House settings → Me.
@MainActor
final class Sound {
    static let shared = Sound()

    enum Track: String, CaseIterable { case title, tree, deck, cafe, nook, bedroom, store }

    static let musicKey = "musicOn"
    static let effectsKey = "soundEffectsOn"
    static var musicOn: Bool { UserDefaults.standard.object(forKey: musicKey) as? Bool ?? true }
    static var effectsOn: Bool { UserDefaults.standard.object(forKey: effectsKey) as? Bool ?? true }

    /// Sounds with a few slightly different takes, so repeating them doesn't get tiring.
    private static let takes: [String: Int] = [
        "deco_place": 3, "deco_tick": 3, "deco_lift": 2, "ui_pop": 2, "ui_dice": 3,
        // the mini-games and the café, where some sounds come again and again (a stroke of the mop, a footstep)
        "mg_mop": 3, "mg_scrub": 3, "mg_cloth": 3, "mg_bubble": 3, "mg_leaf_basket": 3, "mg_leaf_floor": 2,
        "mg_leaf_rustle": 3, "mg_pillow": 3, "mg_fold": 2, "mg_book_in": 2, "mg_peek": 3, "mg_poof": 2, "mg_twinkle": 3,
        "cf_step": 4, "cf_coin": 3, "cf_pencil": 3, "cf_plop": 3, "cf_plop_light": 2, "cf_rustle": 3, "cf_stem": 3,
        "cf_bite": 2, "cf_float": 2, "cf_twinkle": 3]
    private static let musicLevel: Float = 0.5

    /// Shorthand for `Sound.shared.play(_:volume:)`.
    static func play(_ id: String, volume: Float = 1) {
        guard !off else { return }
        shared.play(id, volume: volume)
    }

    /// Shorthand for `Sound.shared.loop(_:volume:)`.
    static func loop(_ id: String, volume: Float) {
        guard !off else { return }
        shared.loop(id, volume: volume)
    }

    /// Stops every loop (a game or the café closed).
    static func stopLoops() {
        guard !off else { return }
        shared.stopLoops()
    }

    /// Debug builds only: launch with `-noSound` and the audio engine is never started. (16 Nov: the Mac's simulator
    /// audio got stuck and every new launch was killed setting up the engine, "RPC timeout. Apparently deadlocked".)
    static var off: Bool {
        #if DEBUG
        return ProcessInfo.processInfo.arguments.contains("-noSound")
        #else
        return false
        #endif
    }

    /// The background music (see `music(_:)`), unless sound is off.
    static func music(_ next: Track?) {
        guard !off else { return }
        shared.music(next)
    }

    /// The Music switch in House settings changed.
    static func musicSettingChanged() {
        guard !off else { return }
        shared.musicSettingChanged()
    }

    /// The music for a room: bedrooms share one tune; shared rooms have their own.
    static func track(for room: Room) -> Track {
        if room.kind == .bedroom { return .bedroom }
        switch room.theme {
        case "cafe": return .cafe
        case "hollow": return .nook
        default: return .deck
        }
    }

    private let engine = AVAudioEngine()
    private let format = AVAudioFormat(standardFormatWithSampleRate: Synth.rate, channels: 1)!
    private var effectPlayers: [AVAudioPlayerNode] = []
    private var nextEffect = 0
    private let musicPlayers = [AVAudioPlayerNode(), AVAudioPlayerNode()]
    private var activeMusic = 0
    private var effects: [String: AVAudioPCMBuffer] = [:]
    private var songs: [Track: AVAudioPCMBuffer] = [:]
    private var rendering: Set<Track> = []
    private(set) var track: Track?
    private var fadeTask: Task<Void, Never>?
    private var duckTask: Task<Void, Never>?
    private var loopPlayers: [String: AVAudioPlayerNode] = [:]
    private var loopBuffers: [String: AVAudioPCMBuffer] = [:]
    private var loopFades: [String: Task<Void, Never>] = [:]

    private init() {
        try? AVAudioSession.sharedInstance().setCategory(.ambient)
        // 12, not 8: the mini-games play quick runs of small sounds (mop strokes, bubbles) over everything else
        for _ in 0..<12 {
            let player = AVAudioPlayerNode()
            engine.attach(player)
            engine.connect(player, to: engine.mainMixerNode, format: format)
            effectPlayers.append(player)
        }
        for player in musicPlayers {
            engine.attach(player)
            engine.connect(player, to: engine.mainMixerNode, format: format)
            player.volume = 0
        }
        // Coming back from the background or a phone call: the engine may have stopped.
        NotificationCenter.default.addObserver(forName: UIApplication.didBecomeActiveNotification,
                                               object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in self?.resume() }
        }
        // The audio hardware was reconfigured (another audio engine started, headphones, …).
        NotificationCenter.default.addObserver(forName: .AVAudioEngineConfigurationChange,
                                               object: engine, queue: .main) { _ in
            Task { @MainActor in self.resume() }
        }
    }

    // MARK: - Effects

    /// `volume` (0…1): quieter for small repeated sounds, like a mop stroke that follows how fast you move.
    func play(_ id: String, volume: Float = 1) {
        guard Self.effectsOn else { return }
        var name = id
        if let n = Self.takes[id], n > 1 { name += "#\(Int.random(in: 0..<n))" }
        guard let buffer = effect(name), start() else { return }
        let player = effectPlayers[nextEffect]
        nextEffect = (nextEffect + 1) % effectPlayers.count
        player.stop()
        player.volume = volume
        player.scheduleBuffer(buffer, at: nil, options: [], completionHandler: nil)
        player.play()
        if id.hasPrefix("jg_") { duck() }
    }

    // MARK: - Loops

    /// A sound that keeps going (water pouring from the watering can) at `volume`, until it's set to 0.
    func loop(_ id: String, volume: Float) {
        guard volume > 0 else { stopLoop(id); return }
        guard Self.effectsOn, start() else { return }
        let player: AVAudioPlayerNode
        if let playing = loopPlayers[id], playing.isPlaying {
            player = playing
        } else {
            guard let buffer = loopBuffer(id) else { return }
            let node = loopPlayers[id] ?? AVAudioPlayerNode()
            if loopPlayers[id] == nil {
                engine.attach(node)
                engine.connect(node, to: engine.mainMixerNode, format: buffer.format)
                loopPlayers[id] = node
            }
            node.volume = 0
            node.scheduleBuffer(buffer, at: nil, options: .loops, completionHandler: nil)
            node.play()
            player = node
        }
        ramp(id, player, to: min(volume, 1), steps: 4)
    }

    func stopLoop(_ id: String) {
        guard let player = loopPlayers[id], player.isPlaying else { return }
        ramp(id, player, to: 0, steps: 6) { player.stop() }
    }

    func stopLoops() {
        for id in loopPlayers.keys { stopLoop(id) }
    }

    /// Moves a loop's volume in a few small steps (20 ms each), so it never clicks.
    private func ramp(_ id: String, _ player: AVAudioPlayerNode, to target: Float, steps: Int, then: (() -> Void)? = nil) {
        loopFades[id]?.cancel()
        let from = player.volume
        loopFades[id] = Task { @MainActor in
            for k in 1...steps {
                try? await Task.sleep(nanoseconds: 20_000_000)
                if Task.isCancelled { return }
                player.volume = from + (target - from) * Float(k) / Float(steps)
            }
            then?()
        }
    }

    private func loopBuffer(_ id: String) -> AVAudioPCMBuffer? {
        if let cached = loopBuffers[id] { return cached }
        let buffer = loadFile(id, converting: true) ?? Synth.loop(id).flatMap(makeBuffer)
        loopBuffers[id] = buffer
        return buffer
    }

    private func effect(_ name: String) -> AVAudioPCMBuffer? {
        if let cached = effects[name] { return cached }
        let base = String(name.split(separator: "#")[0])
        let buffer = loadFile(base, converting: true) ?? Synth.effect(name).flatMap(makeBuffer)
        effects[name] = buffer
        return buffer
    }

    // MARK: - Music

    /// Switches the background music (nil = silence). Same track again: keeps playing.
    func music(_ next: Track?) {
        guard next != track else { return }
        track = next
        refreshMusic()
    }

    /// Call after the Music switch changes.
    func musicSettingChanged() { refreshMusic() }

    private func refreshMusic() {
        guard Self.musicOn, let track else {
            fadeOut()
            return
        }
        if let buffer = songs[track] {
            crossfade(to: buffer)
            return
        }
        // Not made yet: render it off the main thread (well under a second), then start it.
        if let file = loadFile("bgm_\(track.rawValue)", converting: false) {
            songs[track] = file
            crossfade(to: file)
            return
        }
        // Not made yet: the old tune doesn't wait for it, it fades away now; this one fades in when ready.
        fadeOut()
        render(track)
    }

    private func render(_ t: Track, priority: TaskPriority = .userInitiated) {
        guard songs[t] == nil, !rendering.contains(t) else { return }
        rendering.insert(t)
        Task.detached(priority: priority) { [weak self] in
            let samples = Synth.song(t.rawValue) ?? []
            await self?.finishRendering(t, samples)
        }
    }

    private func finishRendering(_ rendered: Track, _ samples: [Float]) {
        rendering.remove(rendered)
        if let buffer = makeBuffer(samples) {
            songs[rendered] = buffer
            if rendered == track, Self.musicOn { crossfade(to: buffer) }
        }
        warmUp()
    }

    /// Makes the remaining tunes in the background, one at a time, so later scene changes are instant.
    private func warmUp() {
        guard rendering.isEmpty, Self.musicOn else { return }
        for t in Track.allCases where songs[t] == nil {
            if let file = loadFile("bgm_\(t.rawValue)", converting: false) {
                songs[t] = file
                continue
            }
            render(t, priority: .utility)
            return
        }
    }

    /// The old tune bows out quickly but gently (most of it gone in a third of a second, a soft tail
    /// after), while the new one rises over a second.
    private func crossfade(to buffer: AVAudioPCMBuffer) {
        guard start() else { return }
        fadeTask?.cancel()
        let old = musicPlayers[activeMusic]
        activeMusic = 1 - activeMusic
        let new = musicPlayers[activeMusic]
        new.stop()
        if new.outputFormat(forBus: 0) != buffer.format {        // a real recording in its own format
            engine.connect(new, to: engine.mainMixerNode, format: buffer.format)
        }
        new.volume = 0
        new.scheduleBuffer(buffer, at: nil, options: .loops, completionHandler: nil)
        new.play()
        let from = old.volume
        fadeTask = Task { @MainActor in
            for step in 1...25 {
                try? await Task.sleep(nanoseconds: 40_000_000)      // 1 s in all
                if Task.isCancelled { return }
                let k = Float(step) / 25
                new.volume = k * k * (3 - 2 * k) * Self.musicLevel   // eases in and settles
                old.volume = Self.softly(from, k / 0.7)
            }
            old.stop()
        }
    }

    /// Fades the current tune away gently (0.7 s): it drops away at once, with a soft tail, no cut.
    private func fadeOut() {
        fadeTask?.cancel()
        let player = musicPlayers[activeMusic]
        guard player.isPlaying else { return }
        let from = player.volume
        fadeTask = Task { @MainActor in
            for step in 1...18 {
                try? await Task.sleep(nanoseconds: 40_000_000)
                if Task.isCancelled { return }
                player.volume = Self.softly(from, Float(step) / 18)
            }
            player.stop()
        }
    }

    /// Volume `k` (0…1) of the way through a fade-out: falls fast, then trails off to nothing.
    private static func softly(_ from: Float, _ k: Float) -> Float {
        let left = max(0, 1 - k)
        return from * left * left
    }

    /// Jingles: the music dips for a moment so they come through.
    private func duck() {
        let player = musicPlayers[activeMusic]
        guard player.isPlaying else { return }
        duckTask?.cancel()
        player.volume = Self.musicLevel * 0.4
        duckTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: 1_600_000_000)
            if Task.isCancelled { return }
            if player === musicPlayers[activeMusic], player.isPlaying { player.volume = Self.musicLevel }
        }
    }

    // MARK: - Engine

    @discardableResult
    private func start() -> Bool {
        if engine.isRunning { return true }
        do {
            try AVAudioSession.sharedInstance().setActive(true)
            try engine.start()
            return true
        } catch {
            print("Sound: engine didn't start:", error)
            return false
        }
    }

    private func resume() {
        guard !engine.isRunning, track != nil else { return }
        musicPlayers.forEach { $0.stop(); $0.volume = 0 }
        refreshMusic()
    }

    private func makeBuffer(_ samples: [Float]) -> AVAudioPCMBuffer? {
        guard !samples.isEmpty,
              let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(samples.count)),
              let channel = buffer.floatChannelData?[0] else { return nil }
        buffer.frameLength = AVAudioFrameCount(samples.count)
        samples.withUnsafeBufferPointer { channel.update(from: $0.baseAddress!, count: samples.count) }
        return buffer
    }

    /// A real recording bundled with the app, if there is one. Effects are converted to the
    /// engine's format; music keeps its own (better quality, the player reconnects for it).
    private func loadFile(_ name: String, converting: Bool) -> AVAudioPCMBuffer? {
        for ext in ["caf", "wav", "m4a", "mp3", "aif"] {
            guard let url = Bundle.main.url(forResource: name, withExtension: ext),
                  let file = try? AVAudioFile(forReading: url),
                  let input = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: AVAudioFrameCount(file.length)),
                  (try? file.read(into: input)) != nil else { continue }
            guard converting else { return input }
            guard let converter = AVAudioConverter(from: file.processingFormat, to: format),
                  let output = AVAudioPCMBuffer(pcmFormat: format, frameCapacity:
                    AVAudioFrameCount(Double(input.frameLength) * format.sampleRate / file.processingFormat.sampleRate) + 1024)
            else { continue }
            var fed = false
            var error: NSError?
            converter.convert(to: output, error: &error) { _, status in
                if fed { status.pointee = .endOfStream; return nil }
                fed = true
                status.pointee = .haveData
                return input
            }
            if error == nil, output.frameLength > 0 { return output }
        }
        return nil
    }
}
