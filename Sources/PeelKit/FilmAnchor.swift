import FilmPhysics
import SwiftUI

/// A transparent, non-interactive marker at the modified view's exact bounds.
/// Each marker owns one simulation. Only the shared surface receives film touches.
final class FilmAnchor: UIView {
    private weak var surface: FilmSurface?
    private var path: CGPath?
    private var config = PeelConfiguration()
    private var filmTint = SIMD4<Float>.zero
    private var status: PeelStatus?
    private var feedbackStep = 0
    private var releaseFeedback = ReleaseFeedback()
    private var reportedProgress: Double?
    var acceptsTouches = true
    private var needsCut = true
    private(set) var reduceMotion = false
    private var faceIsVisible = false
    private(set) var active = false
    private(set) var sheet: FilmRenderer.Sheet?

    /// Reevaluate after each physics step so removal stops sampling on the same frame.
    var followsMotion: Bool {
        guard active, config.respondsToDeviceMotion, !reduceMotion, let sheet,
              !sheet.film.isRemoved else { return false }
        // Loose film has its own position, independent of the original view.
        if sheet.film.phase == .loose { return sheet.respondsToLight }
        let freeFlap = sheet.film.phase == .partial && !sheet.film.isHeld
        return faceIsVisible && (freeFlap || sheet.respondsToLight)
    }

    func configure(config: PeelConfiguration, active: Bool, reduceMotion: Bool,
                   environment: EnvironmentValues = .init()) {
        let reset = self.config.resetID != config.resetID
        if reset || (self.config.tab != config.tab && sheet?.film.phase != .loose && status != .removed) {
            surface?.cancel(self)
            needsCut = true
        }
        self.config = config
        let color = config.tint.resolve(in: environment)
        filmTint = SIMD4(color.red, color.green, color.blue, color.opacity)
        self.active = active
        self.reduceMotion = reduceMotion
        if !active { surface?.cancel(self) }
        surface?.wake()
    }

    func fit(_ path: CGPath) {
        if let previous = self.path {
            if previous == path { return }
            if config.shape == nil, AutomaticOutline.matches(path, previous: previous) { return }
        }
        surface?.cancel(self)
        self.path = path
        needsCut = true
        surface?.wake()
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        detach()
        guard let window else { return }
        // The surface must be a sibling of the hosting view. SwiftUI owns
        // that view's subviews and can replace them as the layout changes.
        var responder = next
        while let current = responder, !(current is UIViewController) {
            responder = current.next
        }
        let host = (responder as? UIViewController)?.viewIfLoaded?.superview ?? window
        let surface = FilmSurface.shared(in: host)
        self.surface = surface
        surface.add(self)
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        surface?.wake()
    }

    func detach() {
        surface?.remove(self)
        surface = nil
    }

    func prepare(in room: FilmSurface) -> FilmRenderer.Sheet? {
        faceIsVisible = false
        guard active, !bounds.isEmpty, let path else { return nil }
        let box = path.boundingBoxOfPath
        guard box.width.isFinite, box.height.isFinite, min(box.width, box.height) >= 12 else {
            sheet = nil
            return nil
        }
        let frame = convert(box, to: room)
        let center = CGPoint(x: frame.midX, y: frame.midY)
        faceIsVisible = frame.intersects(room.bounds)
        if !faceIsVisible, needsCut { return nil }
        if needsCut {
            needsCut = false
            feedbackStep = 0
            releaseFeedback = ReleaseFeedback()
            reportedProgress = nil
            let tab: FilmShape.Tab = config.tab == .right ? .right : .left
            let cut: FilmShape?
            if path == Capsule(style: .circular).path(in: box).cgPath {
                cut = FilmShape(size: box.size, tab: tab)
            } else {
                cut = FilmShape(path: path, tab: tab)
            }
            sheet = cut.map {
                let film = Film(shape: $0, center: center, room: room.bounds.size)
                return FilmRenderer.Sheet(film: film, fade: reduceMotion ? 1 : 0)
            }
        }
        guard let sheet else { return nil }
        sheet.tint = filmTint
        if let device = room.device {
            sheet.configure(config, device: device)
        }
        if sheet.film.dropBehavior != config.dropBehavior {
            sheet.film.dropBehavior = config.dropBehavior
        }
        if sheet.film.phase == .attached, !sheet.film.isHeld, !faceIsVisible {
            return nil
        }
        sheet.film.layout(center: center, scale: frame.width / box.width, room: room.bounds.size,
                          bottomInset: room.safeAreaInsets.bottom)
        return sheet
    }

    func updateStatus(feedback: FilmFeedback, time: CFTimeInterval) {
        guard let film = sheet?.film else { return }
        report(PeelStatus(film))
        if let progress = config.onPeelProgress, reportedProgress != film.progress {
            reportedProgress = film.progress
            progress(film.progress)
        }
        if film.isRemoved {
            // A VOID imprint is still visible on its backing until the next reset.
            if !config.effects.contains(.tamperSeal) { sheet = nil }
            return
        }
        let step = 6 * (film.initialGlued - film.glued) / max(film.initialGlued, 1)
        let adaptive = config.effects.contains(.adaptiveHaptics)
        if step > feedbackStep && config.haptics && !adaptive && film.isHeld { feedback.selection() }
        feedbackStep = step
        if let pulse = releaseFeedback.sample(progress: film.progress, pulling: film.isHeld, time: time) {
            feedback.play(pulse, haptics: config.haptics && adaptive, sound: config.effects.contains(.sound))
        }
    }

    func report(_ value: PeelStatus) {
        guard status != value else { return }
        status = value
        config.onStatusChange?(value)
    }
}
