import CoreGraphics
import Foundation
import simd

/// Simulates one flexible sheet in screen points.
///
/// The origin is the top left of the drawing surface. Positive y points down
/// and positive z points toward the viewer. Keep all access on one executor.
/// The renderer reads the vertex arrays after each call to ``advance(by:)``.
public final class Film {
    /// The amount of adhesive remaining, independent of whether a finger is down.
    public enum Phase: Sendable {
        /// All initially bonded vertices are still attached.
        case attached
        /// Some vertices have separated and others remain bonded.
        case partial
        /// All vertices have separated, including when the user holds the sheet.
        case loose
    }

    /// The bottom boundary for a detached sheet.
    public enum DropBehavior: Sendable {
        /// Settle above the bottom safe area and allow another pickup.
        case keepOnScreen
        /// Fall through the bottom edge and retire once the entire sheet is out of view.
        case fallOffscreen
    }

    /// Changing this policy wakes a resting sheet. A removed sheet stays removed.
    public var dropBehavior: DropBehavior = .keepOnScreen {
        didSet {
            guard oldValue != dropBehavior, !isRemoved else { return }
            if glued == 0, !isHeld, dropBehavior == .keepOnScreen {
                moveWithFloor(to: room, bottomInset: bottomInset)
            }
            impactTime = 0
            still = 0
        }
    }
    /// Whether a released sheet has passed completely below the drawing surface.
    public private(set) var isRemoved = false

    /// Perspective camera distance from the backing plane, in points.
    public static let camera = 1100.0
    /// The fixed outline and grip geometry used to construct the mesh.
    public let shape: FilmShape
    /// The original number of bonded vertices, excluding the free tab.
    public let initialGlued: Int
    /// The number of vertices still bonded to the backing.
    public private(set) var glued: Int
    /// Current vertex locations in surface coordinates, before perspective projection.
    public private(set) var positions: [SIMD3<Double>]
    /// Area-weighted surface normals in the same vertex order as ``positions``.
    public private(set) var normals: [SIMD3<Float>]
    /// Smoothed adhesion for shading, from zero (loose) to one (bonded).
    public private(set) var pressure: [Float]
    /// Unfolded material coordinates, one per vertex. Positive x points toward the grip.
    public var rest: [SIMD2<Double>] { mesh.rest }
    /// Triples of vertex indices shared by rendering and hit testing.
    public var triangles: [(Int, Int, Int)] { mesh.triangles }
    /// Whether a touch currently controls a vertex.
    public var isHeld: Bool { held != nil }
    /// The current adhesion state. Use ``isHeld`` to distinguish dragging from resting.
    public var phase: Phase {
        if glued == 0 { return .loose }
        return glued == initialGlued ? .attached : .partial
    }

    private typealias Point = SIMD3<Double>
    private typealias Plane = SIMD2<Double>
    private var mesh: FilmMesh
    package var bendResistance = 1.0 {
        didSet { if oldValue != bendResistance { still = 0 } }
    }
    package var allowsTearing = false
    package var allowsReattachment = false
    package var recordsCreases = false
    package private(set) var crease: [Float]
    package private(set) var lifted: [Bool]
    package var progress: Double { 1 - Double(glued) / Double(max(1, initialGlued)) }
    package var hasTorn: Bool { !tabSide.isEmpty }
    /// Backing transform in room points, independent of the moving sheet.
    package var backing: SIMD4<Float> {
        SIMD4(Float(center.x), Float(center.y), Float(shape.tab == .left ? -scale : scale), Float(scale))
    }
    package func isBonded(at point: SIMD2<Double>) -> Bool {
        guard shape.bodyDistance(point) < 0, glued > 0 else { return false }
        if phase == .attached { return true }
        let nearest = mesh.rest.indices.min {
            simd_distance_squared(mesh.rest[$0], point) < simd_distance_squared(mesh.rest[$1], point)
        }
        return nearest.map { glue[$0] > 0 } ?? false
    }
    private var tabSide: [Bool] = []
    private var discardedTab = false
    private var smoothing = false
    private var grabStart = Plane.zero
    private var maximumExcursion = 0.0
    private var holdingFragment: Bool { hasTorn && held.map { tabSide[$0] } == true }

    private var velocity: [Point]
    private var previous: [Point]
    private var anchors: [Point]
    private var glue: [Double]
    private var fixed: [Bool]
    private var landed: [Bool]
    private var tug: [Double]
    private var room: Plane
    private var bottomInset = 0.0
    private var center: Plane
    private var scale = 1.0
    private var depth: Double
    private var held: Int?
    private var target = Plane.zero
    private var finger = Plane.zero
    private var offset = Plane.zero
    private var lift = 0.0
    private var hand = Point.zero
    private var elapsed = 0.0
    private var still = 0.0
    private var flapGravity: Point?
    private var impactTime = 0.0
    private var isAtRest: Bool { !isHeld && still >= (impactTime > 0 ? 0.16 : 0.5) }

    /// Builds a sheet centered on its backing within a drawing surface of size `room`.
    public init(shape: FilmShape, center: CGPoint, room: CGSize) {
        self.shape = shape
        self.center = Plane(center.x, center.y)
        self.room = Plane(room.width, room.height)
        depth = 46 * shape.unit
        let mesh = FilmMesh(shape: shape)
        self.mesh = mesh
        let count = mesh.rest.count
        crease = .init(repeating: 0, count: count)
        lifted = .init(repeating: false, count: count)
        glue = mesh.initialGlue
        initialGlued = mesh.initialGlue.filter { $0 == 1 }.count
        glued = initialGlued
        fixed = mesh.rest.indices.map { i in
            mesh.initialGlue[i] == 1 && mesh.neighbors[i].allSatisfy { mesh.initialGlue[$0] == 1 }
        }
        positions = .init(repeating: .zero, count: count)
        velocity = positions
        anchors = positions
        previous = positions
        normals = .init(repeating: SIMD3(0, 0, 1), count: count)
        pressure = glue.map(Float.init)
        landed = .init(repeating: false, count: count)
        tug = .init(repeating: 0, count: count)
        updateAnchors()
        positions = anchors
        for i in positions.indices where glue[i] == 0 { positions[i].z = 0.6 }
    }

    /// Moves and uniformly scales the backing after layout. A detached sheet moves
    /// with the floor when the room changes size in keep-on-screen mode. The bottom
    /// inset reserves space for the home indicator, in points.
    public func layout(center: CGPoint, scale: Double, room: CGSize, bottomInset: Double = 0) {
        let origin = Plane(center.x, center.y)
        let size = Plane(room.width, room.height)
        if size != self.room || bottomInset != self.bottomInset {
            if discardedTab {
                // A fragment that fell away must stay outside a taller window.
                for i in positions.indices where tabSide[i] {
                    positions[i].y = size.y + 2
                    anchors[i] = positions[i]
                }
            }
            if glued == 0, !isHeld, dropBehavior == .keepOnScreen {
                moveWithFloor(to: size, bottomInset: bottomInset)
            }
            self.room = size
            self.bottomInset = bottomInset
            impactTime = 0
            still = 0
        }
        guard origin != self.center || scale != self.scale else { return }
        if glued == 0 {
            // A residual seal still follows the view after the sheet falls away.
            self.center = origin
            self.scale = scale
            return
        }
        // A layout jump must move the loose tab along with its backing.
        // Otherwise it puts enough tension on the glue to start a peel.
        if origin != self.center {
            let shift = Point(origin - self.center, 0)
            for i in positions.indices where !hasTorn || !tabSide[i] { positions[i] += shift }
            if !holdingFragment { hand += shift }
        }
        self.center = origin
        self.scale = scale
        updateAnchors()
        still = 0
    }

    /// Carry a detached sheet as one piece. Clamping points separately can
    /// fold the sheet into a wall when the viewport gets narrower.
    private func moveWithFloor(to size: Plane, bottomInset: Double) {
        var lower = Plane(repeating: -Double.infinity)
        var upper = Plane(repeating: Double.infinity)
        for i in positions.indices where mesh.solid[i] && !(discardedTab && tabSide[i]) {
            let p = positions[i]
            let projection = 1 - p.z / Self.camera
            let extent = (size * 0.5 - 2) * projection
            let delta = size * 0.5 - Plane(p.x, p.y)
            lower = simd_max(lower, delta - extent)
            upper = simd_min(upper, delta + extent - Plane(0, bottomInset * projection))
        }
        let desired = (size - room) * Plane(0.5, 1) + Plane(0, self.bottomInset - bottomInset)
        let shift = Point(simd_clamp(desired, lower, simd_max(lower, upper)), 0)
        for i in positions.indices where !discardedTab || !tabSide[i] { positions[i] += shift }
    }

    private func updateAnchors() {
        let stretch = Plane(shape.tab == .left ? -scale : scale, scale)
        for i in anchors.indices {
            if !discardedTab || !tabSide[i] { anchors[i] = Point(center + mesh.rest[i] * stretch, 0) }
        }
    }

    private func screen(_ point: Point) -> Plane {
        let mid = room * 0.5
        return mid + (Plane(point.x, point.y) - mid) * (Self.camera / (Self.camera - point.z))
    }

    /// Returns the index of a grabbable vertex at a projected point.
    ///
    /// The top visible triangle decides whether the touch reaches the backing.
    /// A small margin around loose material makes the tab easier to pick up.
    public func pick(at location: CGPoint) -> Int? {
        guard !isRemoved else { return nil }
        let touch = Plane(location.x, location.y)
        let projected = positions.map(screen)
        var top = -Double.infinity
        var best: Int?
        for (a, b, c) in mesh.triangles {
            let ab = projected[b] - projected[a], ac = projected[c] - projected[a]
            let area = ab.x * ac.y - ab.y * ac.x
            guard abs(area) >= 1e-6 else { continue }
            let p = touch - projected[a]
            let u = (p.x * ac.y - p.y * ac.x) / area
            let v = (ab.x * p.y - ab.y * p.x) / area
            let t = 1 - u - v
            guard min(u, v, t) >= 0 else { continue }
            let material = mesh.rest[a] * t + mesh.rest[b] * u + mesh.rest[c] * v
            guard shape.distance(material) <= 1 else { continue }
            let z = positions[a].z * t + positions[b].z * u + positions[c].z * v
            guard z > top else { continue }
            top = z
            best = nil
            var weight = -1.0
            for (index, factor) in [(a, t), (b, u), (c, v)] where glue[index] == 0 && factor > weight {
                best = index
                weight = factor
            }
        }
        if top.isFinite { return best }

        // Forgive a slight miss outside the tab, without stealing taps on the face.
        var nearest = 12.0 * 12.0
        for i in projected.indices where glue[i] == 0 && mesh.solid[i] {
            let distance = simd_distance_squared(projected[i], touch)
            if distance < nearest {
                nearest = distance
                best = i
            }
        }
        return best
    }

    /// Starts a drag at a projected point and returns whether it grabbed loose material.
    @discardableResult public func grab(at location: CGPoint) -> Bool {
        guard held == nil, let point = pick(at: location) else { return false }
        flapGravity = nil
        held = point
        target = Plane(location.x, location.y)
        finger = target
        grabStart = target
        maximumExcursion = 0
        smoothing = false
        hand = positions[point]
        offset = screen(hand) - target
        lift = hand.z
        impactTime = 0
        still = 0
        return true
    }

    /// Sets the drag target in surface points. The solver moves the grip toward it.
    public func move(to location: CGPoint) {
        guard let held else { return }
        let next = simd_clamp(Plane(location.x, location.y), .zero, room)
        if !hasTorn, glued > 0 {
            let lag = simd_distance(next, finger)
            let pullingAway = simd_distance(next, grabStart) > simd_distance(target, grabStart)
            if allowsTearing, pullingAway, !smoothing, lag > max(24, 30 * shape.grip),
               simd_distance(next, grabStart) > shape.halfSize.x * 0.55,
               mesh.rest[held].x > 0 {
                tear()
            } else if allowsReattachment, phase == .partial {
                smooth(toward: next)
            }
        }
        target = next
        still = 0
    }

    /// Releases the active grip, preserving momentum and any remaining adhesive.
    public func drop() {
        held = nil
        smoothing = false
        still = 0
    }

    /// Sweep toward the original tab. Only material behind the finger is
    /// rebonded. The grip itself always remains loose for the next pull.
    private func smooth(toward next: Plane) {
        let sign = shape.tab == .left ? -1.0 : 1.0
        let x = (next.x - center.x) * sign / max(0.001, scale)
        let grip = center + Plane((shape.tabCenter + 7 * shape.grip) * sign * scale, 0)
        maximumExcursion = max(maximumExcursion, simd_distance(target, grip))
        guard abs(next.y - center.y) <= shape.halfSize.y + 12,
              simd_distance(next, grip) + 8 < maximumExcursion,
              (next.x - target.x) * sign >= -1 else {
            smoothing = false
            return
        }
        smoothing = true
        let finished = simd_distance(next, grip) < max(16, 16 * shape.grip)
        for i in glue.indices where mesh.initialGlue[i] > 0 && (finished || mesh.rest[i].x <= x) {
            if glue[i] == 0 { glued += 1 }
            glue[i] = 1
            positions[i] = anchors[i]
            velocity[i] = .zero
            tug[i] = 0
        }
        if finished || glued == initialGlued {
            drop()
            for i in positions.indices {
                positions[i] = anchors[i]
                if mesh.initialGlue[i] == 0 { positions[i].z = 0.6 }
                velocity[i] = .zero
            }
        }
        rebuildFixedPoints()
    }

    private func rebuildFixedPoints() {
        for i in fixed.indices {
            fixed[i] = glue[i] == 1 && mesh.neighbors[i].allSatisfy { glue[$0] == 1 }
        }
    }

    /// Split the original sheet once. Release the pulled half and leave an
    /// unglued lip on the other half that can be picked up independently.
    private func tear() {
        guard let seam = mesh.rest.map(\.x).min(by: { abs($0) < abs($1) }),
              glue.indices.contains(where: { glue[$0] > 0 && mesh.rest[$0].x < seam }),
              glue.indices.contains(where: { glue[$0] > 0 && mesh.rest[$0].x > seam }) else { return }
        let split = mesh.split(at: seam)
        tabSide = split.tabSide
        for i in split.copies {
            positions.append(positions[i])
            anchors.append(anchors[i])
            previous.append(previous[i])
            velocity.append(velocity[i])
            normals.append(normals[i])
            pressure.append(0)
            crease.append(crease[i])
            lifted.append(true)
            glue.append(0)
            fixed.append(false)
            landed.append(false)
            tug.append(0)
        }
        for i in positions.indices {
            tug[i] = 0
            if mesh.rest[i].x >= seam && glue[i] > 0 {
                glue[i] = 0
                glued -= 1
                lifted[i] = true
                if !tabSide[i] { positions[i].z += shape.grip * 3 }
            }
        }
        smoothing = false
        rebuildFixedPoints()
    }

    /// Apparent gravity in screen coordinates, in g. A change wakes a resting flap.
    /// Dragging and fully detached sheets always use the normal downward force.
    package func setFlapGravity(_ gravity: SIMD3<Double>?) {
        let next = phase == .partial && !isHeld ? gravity : nil
        guard next != flapGravity else { return }
        flapGravity = next
        still = 0
    }

    /// Advances the simulation by elapsed seconds, capped at 50 ms per call.
    ///
    /// The solver takes at most 30 steps of 1/600 second. Render the updated
    /// state even on the last step so a settled pose or an empty surface is visible.
    ///
    /// - Returns: Whether the drawing loop needs another frame for this sheet.
    @discardableResult public func advance(by seconds: Double) -> Bool {
        if isRemoved || isAtRest { return false }
        let dt = 1.0 / 600
        elapsed += min(max(0, seconds), 0.05)
        var steps = 0
        while elapsed >= dt && steps < 30 {
            step(dt)
            elapsed -= dt
            steps += 1
        }
        if steps == 30 { elapsed = 0 }
        if dropBehavior == .fallOffscreen, glued == 0, !isHeld,
           positions.allSatisfy({ screen($0).y > room.y }) {
            isRemoved = true
            return false
        }
        if hasTorn, !discardedTab, dropBehavior == .fallOffscreen, !holdingFragment,
           positions.indices.allSatisfy({ !tabSide[$0] || screen(positions[$0]).y > room.y }) {
            discardedTab = true
            for i in positions.indices where tabSide[i] {
                fixed[i] = true
                anchors[i] = positions[i]
                velocity[i] = .zero
            }
        }
        updateSurface()
        if isAtRest {
            for i in velocity.indices { velocity[i] = .zero }
            return false
        }
        return true
    }

    private func step(_ dt: Double) {
        let faceDrag = 1 - exp(-5 * dt)
        let edgeDrag = exp(-(flapGravity == nil ? 0.9 : 4.2) * dt)
        let down = Point(0, 2400 * dt, 0)
        let freeFall = flapGravity.map { g in
            // A little residual curl keeps the lifted edge responsive even
            // when the phone lies face up and gravity presses it flat.
            Point(g.x, g.y, 0.38 + g.z * 0.35) * (2400 * dt)
        } ?? down
        for i in positions.indices {
            landed[i] = false
            if fixed[i] {
                positions[i] = anchors[i]
                velocity[i] = .zero
                continue
            }
            let n = Point(normals[i])
            var v = velocity[i] + (glue[i] == 0 && (!hasTorn || !tabSide[i]) ? freeFall : down)
            v = (v - n * (simd_dot(v, n) * faceDrag)) * edgeDrag
            let speed = simd_length(v)
            if speed > 5200 { v *= 5200 / speed }
            previous[i] = positions[i]
            positions[i] += v * dt
        }

        if let held { followFinger(held, dt) }
        let limit = (isHeld || glued > 0 ? 46.0 : 14.0) * shape.unit
        depth += (limit - depth) * (1 - exp(-dt / 0.18))
        for sweep in 0..<2 {
            if let held { positions[held] = hand }
            if glued > 0 {
                for i in positions.indices where !fixed[i] && glue[i] > 0 {
                    let strength = 1 / (1 + 0.5 / (glue[i] * glue[i]))
                    positions[i] += (anchors[i] - positions[i]) * strength
                }
            }
            constrainLengths(backwards: sweep == 1)
            resistBending()
            confine()
        }

        // The distance constraints distribute a point's impact through the
        // whole sheet. Absorb that rebound briefly, even between contacts.
        if (glued == 0 || hasTorn), !isHeld, dropBehavior == .keepOnScreen {
            impactTime = landed.contains(true) ? 0.095 : max(0, impactTime - dt)
        }
        // Keep the sheet free to tip and slide while dissipating upward motion.
        let damping = impactTime > 0 ? exp(-7 * dt) : 1
        let rebound = impactTime > 0 ? exp(-125 * dt) : 1
        let floorGrip = exp(-30 * dt)
        var fastestSquared = 0.0
        for i in positions.indices where !fixed[i] {
            var v = (positions[i] - previous[i]) / dt
            if impactTime > 0 { v *= Point(damping, v.y < 0 ? rebound : damping, damping) }
            if landed[i] { v *= Point(floorGrip, 1, floorGrip) }
            velocity[i] = v
            fastestSquared = max(fastestSquared, simd_length_squared(v))
        }
        still = fastestSquared < 36 ? still + dt : 0
        // Tilting can swing the free material, but only a new pull should
        // break the remaining adhesive while motion is driving the flap.
        if glued > 0, flapGravity == nil, !smoothing, !holdingFragment { peel(dt) }
    }

    private func followFinger(_ point: Int, _ dt: Double) {
        finger += (target - finger) * (1 - exp(-dt / 0.012))
        let desiredLift = smoothing ? 0.6 : 30 * shape.unit
        lift += (desiredLift - lift) * (1 - exp(-dt / 0.07))
        offset *= exp(-dt / 0.08)
        let mid = room * 0.5
        let xy = mid + (finger + offset - mid) * (1 - lift / Self.camera)
        let desired = Point(xy, lift)
        var reachable = desired

        // Pulling beyond the available length tugs on the glue. Project twice
        // against the remaining anchors to let the grip glide between rows.
        if glued > 0, !holdingFragment {
            for i in tug.indices { tug[i] = 0 }
            for _ in 0..<2 {
                for i in glue.indices where glue[i] > 0 {
                    let slack = 0.5 * shape.unit + (1 - glue[i]) * mesh.gap * 1.5
                    let reach = simd_distance(mesh.rest[i], mesh.rest[point]) + slack
                    let delta = reachable - anchors[i]
                    let distance = simd_length(delta)
                    if distance > reach {
                        reachable = anchors[i] + delta * (reach / distance)
                        tug[i] = 1
                    }
                }
            }
            let over = Double(Float(simd_distance(reachable, desired)))
            for i in tug.indices { tug[i] *= over }
        }
        let delta = reachable - hand
        let distance = simd_length(delta)
        if distance > 1e-9 {
            hand += delta * min(1 - exp(-dt / 0.02), 4200 * dt / distance)
        }
    }

    private func constrainLengths(backwards: Bool) {
        for index in mesh.links.indices {
            let link = mesh.links[backwards ? mesh.links.count - 1 - index : index]
            let a = link.a, b = link.b
            let wa = fixed[a] || a == held ? 0.0 : 1.0
            let wb = fixed[b] || b == held ? 0.0 : 1.0
            guard wa + wb > 0 else { continue }
            let delta = positions[b] - positions[a]
            let distance = simd_length(delta)
            if distance < 1e-9 || (link.tether && distance <= link.length) { continue }
            let correction = delta * ((distance - link.length) / (distance * (wa + wb)))
            positions[a] += correction * wa
            positions[b] -= correction * wb
        }
    }

    private func resistBending() {
        for (a, b, c) in mesh.bends {
            let wa = fixed[a] || a == held ? 0.0 : 1.0
            let wb = fixed[b] || b == held ? 0.0 : 1.0
            let wc = fixed[c] || c == held ? 0.0 : 1.0
            guard wa + wb + wc > 0 else { continue }
            let k = bendResistance / (wb + (wa + wc) * 0.25 + 0.05)
            let correction = (positions[b] - (positions[a] + positions[c]) * 0.5) * k
            positions[b] -= correction * wb
            positions[a] += correction * (wa * 0.5)
            positions[c] += correction * (wc * 0.5)
        }
    }

    private func confine() {
        let mid = room * 0.5
        let hasFloor = glued > 0 || dropBehavior == .keepOnScreen
        for i in positions.indices where !fixed[i] && i != held {
            var p = positions[i]
            p.z = max(glue[i] > 0 ? 0 : 0.6, min(p.z, depth))
            if mesh.solid[i] {
                let projection = 1 - p.z / Self.camera
                let extent = (mid - 2) * projection
                p.x = min(mid.x + extent.x, max(mid.x - extent.x, p.x))
                p.y = max(mid.y - extent.y, p.y)
                let floor = mid.y + extent.y - bottomInset * projection
                if hasFloor && p.y > floor && !(hasTorn && tabSide[i] && dropBehavior == .fallOffscreen) {
                    landed[i] = true
                    p.y = floor
                }
            }
            positions[i] = p
        }
    }

    private func peel(_ dt: Double) {
        let riseLimit = isHeld ? 1.2 * shape.unit : 2.6 * pow(shape.unit, 0.75)
        for i in glue.indices {
            let strength = glue[i]
            let tension = isHeld ? tug[i] / (5 * shape.unit) : 0
            if strength == 0 || (fixed[i] && tension <= 1) { continue }
            var pull = 0.0
            for neighbor in mesh.neighbors[i] where glue[neighbor] < strength {
                let apart = simd_distance(mesh.rest[neighbor], mesh.rest[i])
                let delta = positions[neighbor] - positions[i]
                let rise = delta.z * mesh.gap / apart
                let stretch = simd_length(delta) / apart - 1
                pull = max(pull, max(0, rise) / riseLimit + max(0, stretch) / 0.05)
            }
            let separation = simd_distance(positions[i], anchors[i]) / (3 * shape.unit)
            pull = max(pull + tension, separation)
            guard pull > 1 else { continue }
            if strength == 1 {
                for neighbor in mesh.neighbors[i] { fixed[neighbor] = false }
            }
            glue[i] = Double(Float(max(0, strength - 60 * (pull - 1) * dt)))
            if glue[i] == 0 {
                glued -= 1
                lifted[i] = true
            }
        }
    }

    /// Smooth adhesion for shading, then compute area-weighted normals shared by
    /// the air-resistance model and the two-sided plastic shader.
    private func updateSurface() {
        for i in positions.indices {
            var total = 2 * glue[i]
            for neighbor in mesh.neighbors[i] { total += glue[neighbor] }
            pressure[i] = Float(total / Double(mesh.neighbors[i].count + 2))
            normals[i] = .zero
        }
        for (a, b, c) in mesh.triangles {
            let n = simd_cross(positions[b] - positions[a], positions[c] - positions[a])
            for i in [a, b, c] { normals[i] = SIMD3<Float>(Point(normals[i]) + n) }
        }
        for i in normals.indices {
            let n = Point(normals[i])
            let length = simd_length(n)
            if length > 0 { normals[i] = SIMD3<Float>(n / length) }
        }
        if recordsCreases && isHeld {
            for (a, b, c) in mesh.bends where glue[b] == 0 {
                let turn = 1 - simd_dot(normals[a], normals[c])
                crease[b] = max(crease[b], min(1, max(0, (turn - 0.32) * 1.4)))
            }
        }
    }
}
