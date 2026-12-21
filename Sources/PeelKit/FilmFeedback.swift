import AudioToolbox
import UIKit

/// Acoustics and haptics share release events. Swinging a loose flap,
/// returning to the backing and lifting a detached sheet are silent.
struct ReleaseFeedback {
    enum Sound: String, CaseIterable { case flick = "Flick", rustle = "Rustle", snap = "Snap" }
    struct Pulse {
        let intensity: CGFloat
        let sound: Sound
    }

    private var previous = 0.0
    private var accumulated = 0.0
    private var lastPulse = -Double.infinity

    mutating func sample(progress: Double, pulling: Bool, time: Double) -> Pulse? {
        let released = progress - previous
        previous = progress
        guard pulling, released > 0 else {
            if !pulling || released < 0 { accumulated = 0 }
            return nil
        }
        accumulated += released
        let final = progress >= 1
        let elapsed = time - lastPulse
        guard final || (elapsed >= 0.036 && (accumulated >= 0.018 || elapsed > 0.085)) else { return nil }
        let rate = accumulated / max(1.0 / 60, min(elapsed, 0.085))
        let intensity = min(1, 0.22 + sqrt(rate) * 0.37)
        lastPulse = time
        accumulated = 0
        return Pulse(intensity: final ? 1 : intensity, sound: final ? .snap : rate > 0.95 ? .rustle : .flick)
    }
}

/// Short bundled PCM samples use the system sound service. PeelKit leaves
/// the application's audio session and the user's volume settings alone.
@MainActor
final class FilmFeedback {
    private let tick = UISelectionFeedbackGenerator()
    private let light = UIImpactFeedbackGenerator(style: .light)
    private let snap = UIImpactFeedbackGenerator(style: .rigid)
    private var sounds = [ReleaseFeedback.Sound: SystemSoundID]()

    func prepare() { tick.prepare() }
    func selection() { tick.selectionChanged() }

    func play(_ pulse: ReleaseFeedback.Pulse, haptics: Bool, sound: Bool) {
        if haptics {
            let generator = pulse.sound == .snap ? snap : light
            generator.impactOccurred(intensity: pulse.intensity)
            generator.prepare()
        }
        guard sound else { return }
        if let id = sounds[pulse.sound] {
            AudioServicesPlaySystemSound(id)
        } else if let url = Bundle.module.url(forResource: pulse.sound.rawValue, withExtension: "wav", subdirectory: "Sounds") {
            var id: SystemSoundID = 0
            if AudioServicesCreateSystemSoundID(url as CFURL, &id) == kAudioServicesNoError {
                sounds[pulse.sound] = id
                AudioServicesPlaySystemSound(id)
            }
        }
    }

    deinit {
        for id in sounds.values { AudioServicesDisposeSystemSoundID(id) }
    }
}
