import FilmPhysics
import MetalKit
import OSLog

/// One overlay per host. The tab, lifted material and live air pockets
/// receive touches. Everything else goes to the original SwiftUI views.
final class FilmSurface: MTKView, MTKViewDelegate {
    private var renderer: FilmRenderer?
    private var anchors: [FilmAnchor] = []
    private var visible: [FilmAnchor] = []
    private weak var held: FilmAnchor?
    private weak var touch: UITouch?
    private var contactStart = CGPoint.zero
    private var contactTime: TimeInterval = 0
    private var lastSample: TimeInterval = 0
    private var moved = false
    private var lastTime: CFTimeInterval?
    private let feedback = FilmFeedback()
    private var observingMotion = false
    private var pressureGesture: UIPanGestureRecognizer?
    private weak var pressureAnchor: FilmAnchor?
    private var previousPointInAnchor = CGPoint.zero
    private var contactRadius: CGFloat = 17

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
            observePressure(false)
            observeMotion(false)
            isPaused = true
            removeFromSuperview()
        } else {
            wake()
        }
    }

    func cancel(_ anchor: FilmAnchor) {
        if pressureAnchor === anchor { endPressure() }
        if held === anchor { releaseTouch() }
    }

    func wake() {
        isPaused = !anchors.contains(where: \.active)
        isHidden = isPaused
        if isPaused {
            observePressure(false)
            observeMotion(false)
            lastTime = nil
        }
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        if window == nil {
            observePressure(false)
            observeMotion(false)
        } else {
            wake()
        }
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
        return visible.reversed().first { anchor in
            guard anchor.active, anchor.acceptsTouches, let sheet = anchor.sheet else { return false }
            return sheet.film.pick(at: point) != nil || sheet.bubbles.hit(point, film: sheet.film) != nil
        }
    }

    override func point(inside point: CGPoint, with event: UIEvent?) -> Bool {
        hit(at: point) != nil
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let first = touches.first else { return }
        let point = first.location(in: self)
        guard let anchor = hit(at: point), let sheet = anchor.sheet,
              sheet.film.grab(at: point) || sheet.bubbles.grab(point, film: sheet.film) else { return }
        endPressure()
        held = anchor
        touch = first
        contactStart = point
        contactTime = first.timestamp
        lastSample = contactTime
        moved = false
        anchors.removeAll { $0 === anchor }
        anchors.append(anchor)
        feedback.prepare()
        wake()
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let touch, touches.contains(touch) else { return }
        guard let sheet = held?.sheet else { return }
        let location = touch.location(in: self)
        if sheet.bubbles.isDragging {
            moveBubble(touch, on: sheet, ending: false)
            wake()
        } else {
            sheet.film.move(to: location)
        }
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let touch, touches.contains(touch) else { return }
        if let sheet = held?.sheet, sheet.bubbles.isDragging {
            moveBubble(touch, on: sheet, ending: true)
        }
        releaseTouch()
    }

    private func moveBubble(_ finger: UITouch, on sheet: FilmRenderer.Sheet, ending: Bool) {
        let point = finger.location(in: self)
        let previous = finger.previousLocation(in: self)
        let dt = max(1.0 / 240, finger.timestamp - lastSample)
        lastSample = finger.timestamp
        if hypot(point.x - contactStart.x, point.y - contactStart.y) > 5 { moved = true }
        if moved {
            let speed = hypot(point.x - previous.x, point.y - previous.y) / dt
            sheet.bubbles.move(point, film: sheet.film, speed: speed)
        } else if ending, finger.timestamp - contactTime <= 0.4 {
            sheet.bubbles.tap(film: sheet.film)
        }
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        if let touch, touches.contains(touch) { releaseTouch() }
    }

    private func releaseTouch() {
        touch = nil
        if let sheet = held?.sheet {
            if sheet.bubbles.isDragging { sheet.bubbles.release() }
            else { sheet.film.drop() }
        }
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
            observePressure(false)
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
        var needsPressure = false
        visible.removeAll(keepingCapacity: true)
        for anchor in anchors {
            guard let sheet = anchor.prepare(in: self) else { continue }
            var gravity: SIMD3<Double>?
            if anchor.followsMotion && observingMotion {
                let orientation = window?.windowScene?.effectiveGeometry.interfaceOrientation ?? .portrait
                gravity = FilmMotion.shared.gravity(in: orientation, tab: sheet.film.shape.tab)
            }
            // Tilt lights the coating and air pockets. Only a released flap accepts it as gravity.
            sheet.tilt = gravity.map { SIMD2(Float($0.x), Float($0.y - 1)) } ?? .zero
            sheet.film.setFlapGravity(gravity)
            sheet.fade = min(1, sheet.fade + Float(dt / 0.22))
            if sheet.film.advance(by: dt) || sheet.fade < 1 { moving = true }
            if sheet.bubbles.advance(by: dt, reduceMotion: anchor.reduceMotion) { moving = true }
            if anchor.followsMotion { needsMotion = true }
            if anchor.acceptsTouches && sheet.bubbles.hasAir { needsPressure = true }
            visible.append(anchor)
            anchor.updateStatus(feedback: feedback, time: now)
        }
        observePressure(needsPressure && window != nil)
        observeMotion(needsMotion && window != nil)
        let displayed = renderer.draw(visible.compactMap(\.sheet), in: view)
        if displayed && !moving {
            lastTime = nil
            isPaused = true
        }
    }
}

// A swipe can start anywhere on the attached face. Observe it on the shared
// parent without expanding the overlay's hit area or cancelling SwiftUI touches.
extension FilmSurface: UIGestureRecognizerDelegate {
    private func observePressure(_ enabled: Bool) {
        if !enabled {
            guard let pan = pressureGesture else { return }
            endPressure()
            pan.view?.removeGestureRecognizer(pan)
            pressureGesture = nil
        } else if pressureGesture == nil, let host = superview {
            let pan = UIPanGestureRecognizer(target: self, action: #selector(sweep(_:)))
            pan.maximumNumberOfTouches = 1
            pan.cancelsTouchesInView = false
            pan.delaysTouchesBegan = false
            pan.delaysTouchesEnded = false
            pan.delegate = self
            host.addGestureRecognizer(pan)
            pressureGesture = pan
        }
    }

    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer,
                           shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer) -> Bool {
        true
    }

    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive finger: UITouch) -> Bool {
        guard finger.view !== self, touch == nil, gestureRecognizer.state == .possible else { return false }
        let point = finger.location(in: self)
        pressureAnchor = visible.reversed().first { anchor in
            guard anchor.active, anchor.acceptsTouches, let sheet = anchor.sheet else { return false }
            return sheet.bubbles.canSweep(at: point, film: sheet.film)
        }
        guard let pressureAnchor else { return false }
        previousPointInAnchor = finger.location(in: pressureAnchor)
        contactRadius = finger.majorRadius > 0 ? finger.majorRadius : 17
        return true
    }

    @objc private func sweep(_ pan: UIPanGestureRecognizer) {
        defer { wake() }
        guard let anchor = pressureAnchor, anchor.active, anchor.acceptsTouches,
              let sheet = anchor.sheet, touch == nil else { endPressure(); return }
        if pan.state == .began || pan.state == .changed || pan.state == .ended {
            // Measure motion relative to the face, including during a scroll.
            let start = anchor.convert(previousPointInAnchor, to: self)
            let end = pan.location(in: self)
            let velocity = pan.velocity(in: self)
            sheet.bubbles.sweep(from: start, to: end, contactRadius: contactRadius,
                                film: sheet.film, speed: hypot(velocity.x, velocity.y))
            previousPointInAnchor = pan.location(in: anchor)
        }
        if pan.state == .ended || pan.state == .cancelled || pan.state == .failed { endPressure() }
    }

    private func endPressure() {
        guard let anchor = pressureAnchor else { return }
        pressureAnchor = nil
        anchor.sheet?.bubbles.endSweep()
    }
}
