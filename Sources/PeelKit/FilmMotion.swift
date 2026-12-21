import CoreMotion
import FilmPhysics
import UIKit
import simd

/// Filter in the device's coordinate system. Each window may have a different orientation.
struct FlapMotionFilter {
    // xyz is apparent gravity, w is the lag from twisting about the screen normal.
    private var smoothed: SIMD4<Double>?
    private var published: SIMD4<Double>?

    /// Core Motion separates the gravity vector from acceleration caused by movement.
    /// A brief impulse should swing the flap without launching it across the screen.
    mutating func update(gravity: CMAcceleration, userAcceleration: CMAcceleration,
                         twistRate: Double = 0) -> Bool {
        let g = SIMD3(gravity.x, gravity.y, gravity.z)
        let impulse = SIMD3(userAcceleration.x, userAcceleration.y, userAcceleration.z)
        let sample = g + impulse
        let length = simd_length(sample)
        guard length.isFinite, twistRate.isFinite else { return false }
        // A quick wrist twist can move the edge even when gravity stays constant.
        // Limit that extra force to 0.35 g, with the sign set by the grip side.
        let twist = min(0.35, max(-0.35, twistRate * 0.1))
        let bounded = SIMD4(sample / max(1, length / 1.4), twist)
        let next = smoothed.map { $0 + (bounded - $0) * 0.35 } ?? bounded
        smoothed = next
        // Compare against the last delivered sample so slow tilts still accumulate.
        if let published, simd_distance(next, published) < 0.025 { return false }
        published = next
        return true
    }

    func gravity(in orientation: UIInterfaceOrientation, tab: FilmShape.Tab = .right) -> SIMD3<Double>? {
        guard let v = published else { return nil }
        // UIKit's y axis points down. Positive z still points toward the viewer.
        var force = switch orientation {
        case .landscapeLeft: SIMD3(v.y, v.x, v.z)
        case .landscapeRight: SIMD3(-v.y, -v.x, v.z)
        case .portraitUpsideDown: SIMD3(-v.x, v.y, v.z)
        default: SIMD3(v.x, -v.y, v.z)
        }
        force.y += tab == .right ? v.w : -v.w
        return force
    }
}

/// Share a single Core Motion stream across sheets, hosts and windows.
@MainActor
final class FilmMotion {
    static let shared = FilmMotion()

    private let surfaces = NSHashTable<FilmSurface>.weakObjects()
    private var manager: CMMotionManager?
    private var filter = FlapMotionFilter()

    private init() {}

    func gravity(in orientation: UIInterfaceOrientation, tab: FilmShape.Tab) -> SIMD3<Double>? {
        filter.gravity(in: orientation, tab: tab)
    }

    func add(_ surface: FilmSurface) {
        surfaces.add(surface)
        guard manager == nil,
              let purpose = Bundle.main.object(forInfoDictionaryKey: "NSMotionUsageDescription") as? String,
              !purpose.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        let manager = CMMotionManager()
        guard manager.isDeviceMotionAvailable else { return }
        self.manager = manager
        manager.deviceMotionUpdateInterval = 1.0 / 30
        manager.startDeviceMotionUpdates(to: .main) { [weak self, weak manager] motion, error in
            MainActor.assumeIsolated {
                guard let self, let manager, self.manager === manager else { return }
                let subscribers = self.surfaces.allObjects
                if error != nil || subscribers.isEmpty {
                    self.stop()
                } else {
                    guard let motion, self.filter.update(
                        gravity: motion.gravity,
                        userAcceleration: motion.userAcceleration,
                        twistRate: motion.rotationRate.z
                    ) else { return }
                }
                for surface in subscribers { surface.wake() }
            }
        }
    }

    func remove(_ surface: FilmSurface) {
        surfaces.remove(surface)
        if surfaces.allObjects.isEmpty { stop() }
    }

    private func stop() {
        manager?.stopDeviceMotionUpdates()
        manager = nil
        filter = FlapMotionFilter()
    }
}
