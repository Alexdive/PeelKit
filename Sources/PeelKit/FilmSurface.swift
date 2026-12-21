import FilmPhysics
import MetalKit
import OSLog

/// One overlay per host. Hit testing only captures the tab and already
/// released material. Everything else goes to the original SwiftUI views.
final class FilmSurface: MTKView, MTKViewDelegate {
    private var renderer: FilmRenderer?
    private var anchors: [FilmAnchor] = []
    private var visible: [FilmAnchor] = []
    private weak var held: FilmAnchor?
    private weak var touch: UITouch?
    private var lastTime: CFTimeInterval?
    private let feedback = UISelectionFeedbackGenerator()
    private var observingMotion = false

    static func shared(in host: UIView) -> FilmSurface {
        if let surface = host.subviews.compactMap({ $0 as? FilmSurface }).first { return surface }
        let surface = FilmSurface()
        surface.translatesAutoresizingMaskIntoConstraints = false
        host.addSubview(surface)
        let safe = host.safeAreaLayoutGuide
        NSLayoutConstraint.activate([
            surface.leadingAnchor.constraint(equalTo: safe.leadingAnchor),
            surface.trailingAnchor.constraint(equalTo: safe.trailingAnchor),
            surface.topAnchor.constraint(equalTo: safe.topAnchor),
            // Retained sheets rest at the safe edge. Dismissed sheets need
            // the full drawable below that edge to leave the screen smoothly.
            surface.bottomAnchor.constraint(equalTo: host.bottomAnchor)
        ])
        return surface
    }

    private init() {
        let device = MTLCreateSystemDefaultDevice()
        super.init(frame: .zero, device: device)
        isOpaque = false
        layer.isOpaque = false
        backgroundColor = .clear
        clearColor = MTLClearColorMake(0, 0, 0, 0)
        colorPixelFormat = .bgra8Unorm
        preferredFramesPerSecond = 60
        isPaused = true
        enableSetNeedsDisplay = false
        isAccessibilityElement = false
        delegate = self
        if let device {
            do {
                renderer = try FilmRenderer(device: device)
            } catch {
                Logger(subsystem: "PeelKit", category: "Metal").error("Film setup failed: \(String(describing: error), privacy: .public)")
            }
        }
    }

    @available(*, unavailable)
    required init(coder: NSCoder) { fatalError() }

    func add(_ anchor: FilmAnchor) {
        anchors.append(anchor)
        wake()
    }

    func remove(_ anchor: FilmAnchor) {
        cancel(anchor)
        anchors.removeAll { $0 === anchor }
        visible.removeAll { $0 === anchor }
        if anchors.isEmpty {
            observeMotion(false)
            isPaused = true
            removeFromSuperview()
        } else {
            wake()
        }
    }

    func cancel(_ anchor: FilmAnchor) {
        if held === anchor { releaseTouch() }
    }

    func wake() {
        isPaused = !anchors.contains(where: \.active)
        isHidden = isPaused
        if isPaused {
            observeMotion(false)
            lastTime = nil
        }
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        if window == nil { observeMotion(false) } else { wake() }
    }

    private func observeMotion(_ enabled: Bool) {
        guard observingMotion != enabled else { return }
        observingMotion = enabled
        if enabled {
            FilmMotion.shared.add(self)
        } else {
            FilmMotion.shared.remove(self)
        }
    }

    private func hit(at point: CGPoint) -> FilmAnchor? {
        guard touch == nil else { return nil }
        return visible.reversed().first { $0.active && $0.sheet?.film.pick(at: point) != nil }
    }

    override func point(inside point: CGPoint, with event: UIEvent?) -> Bool {
        hit(at: point) != nil
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let first = touches.first else { return }
        let point = first.location(in: self)
        guard let anchor = hit(at: point), anchor.sheet?.film.grab(at: point) == true else { return }
        held = anchor
        touch = first
        anchors.removeAll { $0 === anchor }
        anchors.append(anchor)
        feedback.prepare()
        wake()
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let touch, touches.contains(touch) else { return }
        held?.sheet?.film.move(to: touch.location(in: self))
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        if let touch, touches.contains(touch) { releaseTouch() }
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        if let touch, touches.contains(touch) { releaseTouch() }
    }

    private func releaseTouch() {
        touch = nil
        held?.sheet?.film.drop()
        held = nil
        wake()
    }

    func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) { wake() }

    override func safeAreaInsetsDidChange() {
        super.safeAreaInsetsDidChange()
        wake()
    }

    func draw(in view: MTKView) {
        guard !bounds.isEmpty else {
            observeMotion(false)
            return
        }
        guard let renderer else {
            for anchor in anchors { anchor.report(.unavailable) }
            isPaused = true
            return
        }
        let now = CACurrentMediaTime()
        let dt = min(lastTime.map { now - $0 } ?? 1 / 60, 0.05)
        lastTime = now
        var moving = false
        var needsMotion = false
        visible.removeAll(keepingCapacity: true)
        for anchor in anchors {
            guard let sheet = anchor.prepare(in: self) else { continue }
            var gravity: SIMD3<Double>?
            if anchor.followsMotion && observingMotion {
                let orientation = window?.windowScene?.effectiveGeometry.interfaceOrientation ?? .portrait
                gravity = FilmMotion.shared.gravity(in: orientation, tab: sheet.film.shape.tab)
            }
            // Tilt lights any visible foil. Only a released flap accepts it as gravity.
            sheet.tilt = gravity.map { SIMD2(Float($0.x), Float($0.y - 1)) } ?? .zero
            sheet.film.setFlapGravity(gravity)
            sheet.fade = min(1, sheet.fade + Float(dt / 0.22))
            if sheet.film.advance(by: dt) || sheet.fade < 1 { moving = true }
            if anchor.followsMotion { needsMotion = true }
            visible.append(anchor)
            anchor.updateStatus(feedback: feedback)
        }
        observeMotion(needsMotion && window != nil)
        let displayed = renderer.draw(visible.compactMap(\.sheet), in: view)
        if displayed && !moving {
            lastTime = nil
            isPaused = true
        }
    }
}
