import FilmPhysics
import UIKit
import simd

/// Pockets use undeformed material coordinates. A grab keeps the same slot
/// for the entire drag, even after it absorbs both of its neighbors.
struct FilmBubbles {
    private typealias Point = SIMD2<Float>

    /// A consumed pocket stops accepting touches immediately, but its lobe
    /// takes a fraction of a second to flow into the survivor or out of an edge.
    private struct Collapse {
        let slot: Int
        let destination: Int?
        let origin: Point
        let radius: Float
        var escape = Point.zero
        var progress: Float = 0
    }

    /// A tap slides one pocket. A split also opens a second lobe.
    private struct Slide {
        let slot: Int
        let child: Int?
        let origin: Point
        var progress: Float = 0
    }

    /// The adhesive pins the last deformation until another contact reshapes it.
    private struct Load {
        var strain = Point.zero
        var separated = false
        var target = Point.zero
        var pressure = Point.zero

        mutating func advance(_ dt: Float) -> Bool {
            guard pressure != target else { return false }
            pressure += (target - pressure) * (1 - exp(-36 * dt))
            if simd_distance_squared(pressure, target) < 0.00001 {
                pressure = target
                return false
            }
            return true
        }
    }

    private var loads: [Load] = []

    private(set) var pockets: [SIMD4<Float>] = []
    private var collapses: [Collapse] = []
    private var slides: [Slide] = []
    private var enabled = false
    private var held: Int?
    private var offset = Point.zero
    private var dragStarted = false
    var isDragging: Bool { held != nil }
    var hasAir: Bool { pockets.contains { $0.z > 0 } }

    mutating func update(enabled: Bool, film: Film) {
        if self.enabled != enabled {
            self = Self()
            self.enabled = enabled
            if enabled {
                let half = SIMD2<Float>(film.shape.halfSize)
                // The largest initial pocket is about 50 pt across on a large card.
                let unit = min(3.6, Float(film.shape.grip))
                for (x, y, r): (Float, Float, Float) in [(-0.55, -0.26, 7), (0.38, 0.35, 5), (0.12, -0.55, 3.5)] {
                    let p = Point(x, y) * half
                    let radius = r * unit
                    if film.shape.bodyDistance(SIMD2<Double>(p)) < -Double(radius) {
                        pockets.append(SIMD4(p.x, p.y, radius, 0))
                        loads.append(Load())
                    }
                }
            }
        }
        guard enabled, film.phase != .attached else { return }
        for i in pockets.indices where pockets[i].z > 0 {
            if !film.isBonded(at: SIMD2<Double>(center(i))) {
                pockets[i].z = 0
                loads[i] = Load()
            }
        }
    }

    private func center(_ index: Int) -> Point {
        Point(pockets[index].x, pockets[index].y)
    }

    func pressure(_ index: Int) -> SIMD2<Float> {
        loads.indices.contains(index) ? loads[index].pressure : .zero
    }

    /// Compress along the load and expand across it. The unit determinant
    /// preserves area. Metal, hit testing and contact share the same ellipse.
    func transform(_ index: Int, atRest: Bool = false) -> simd_float2x2 {
        var a: Point = switch index % 3 {
        case 0: Point(0.101, -0.092)
        case 1: Point(-0.08, 0.13)
        default: Point(0.095, 0.056)
        }
        if !atRest {
            a += loads[index].strain
            let force = pressure(index)
            let magnitude = simd_length(force)
            if magnitude > 0 {
                let n = force / magnitude
                a *= 1 - 0.25 * magnitude
                a -= 0.19 * magnitude * Point(n.x * n.x - n.y * n.y, 2 * n.x * n.y)
            }
        }
        let scale = 1 / sqrt(1 - simd_length_squared(a))
        return simd_float2x2(Point(1 - a.x, -a.y) * scale, Point(-a.y, 1 + a.x) * scale)
    }

    private func local(_ location: CGPoint, film: Film) -> Point {
        let box = film.backing
        return (Point(Float(location.x), Float(location.y)) - Point(box.x, box.y)) / Point(box.z, box.w)
    }

    func hit(_ location: CGPoint, film: Film) -> Int? {
        guard enabled else { return nil }
        let p = local(location, film: film)
        return pockets.indices.first { i in
            let radius = pockets[i].z
            guard radius > 0 else { return false }
            // Match the pressure dent drawn by pocketField in Film.metal.
            var q = p - center(i)
            let push = pressure(i)
            let load = simd_length(push)
            if load > 0.001 {
                let across = simd_dot(q, Point(-push.y, push.x)) / (radius * load)
                q -= radius * push * (0.415 * exp(-3.5 * across * across) - 0.196)
            }
            return simd_length(transform(i) * q) < radius + 4
        }
    }

    mutating func grab(_ location: CGPoint, film: Film) -> Bool {
        guard let i = hit(location, film: film) else { return false }
        endSweep()
        held = i
        dragStarted = false
        offset = center(i) - local(location, film: film)
        return true
    }

    mutating func move(_ location: CGPoint, film: Film, speed: CGFloat = 0) {
        guard let i = held, pockets[i].z > 0, !loads[i].separated else { return }
        let start = center(i)
        let delta = local(location, film: film) + offset - start
        let length = simd_length(delta)
        guard length.isFinite, length > 0.001 else { return }

        let direction = delta / length
        // A fast stroke starting on the entry rim can also cross the center.
        // Keep a center grab available for dragging and merging.
        if !dragStarted, speed >= Self.splitSpeed {
            let along = simd_dot(offset, direction)
            let side = simd_dot(-offset, Point(-direction.y, direction.x))
            if along > pockets[i].z * 0.35, abs(side) <= pockets[i].z * Self.cutBand {
                if length < along { return }
                if split(i, along: direction, offset: side, film: film) { return }
            }
        }
        dragStarted = true
        slides.removeAll { $0.slot == i || $0.child == i }
        // A double angle keeps the same strain when direction reverses.
        let axis = Point(direction.x * direction.x - direction.y * direction.y,
                         2 * direction.x * direction.y)
        loads[i].strain = axis * min(0.13, 0.065 + 0.36 * length / pockets[i].z)

        // A fast drag can pass all the way through another pocket between
        // touch events. Check the path, including any exposed film edge.
        let step = max(1, pockets[i].z * 0.4)
        let count = Int(min(256, ceil(length / step)))
        for sample in 1...count {
            displace(i, to: start + delta * (Float(sample) / Float(count)), film: film)
            if pockets[i].z == 0 { return }
        }
    }

    /// Clear film transmits a moving fingertip's load beyond its contact patch.
    /// Work in the backing's coordinates so left grips and scaled views agree.
    func canSweep(at location: CGPoint, film: Film) -> Bool {
        guard hasAir, held == nil, !film.isHeld else { return false }
        return film.isBonded(at: SIMD2<Double>(local(location, film: film)))
    }

    mutating func sweep(from start: CGPoint, to end: CGPoint, contactRadius: CGFloat,
                        film: Film, speed: CGFloat = 0) {
        guard canSweep(at: start, film: film) else { endSweep(); return }
        let origin = local(start, film: film)
        let delta = local(end, film: film) - origin
        let distance = simd_length(delta)
        guard distance.isFinite, distance > 0.001 else { return }

        // UIKit reports the contact patch in points. The compressed film
        // extends past it. Sample the path so fast swipes cannot skip a pocket.
        let pad = Float(min(24, max(12, contactRadius))) / max(0.1, film.backing.w)
        let steps = Int(min(256, ceil(distance / max(1, pad * 0.18))))
        let step = delta / Float(steps)
        let direction = delta / distance
        let perpendicular = Point(-direction.y, direction.x)
        for sample in 1...steps {
            let finger = origin + step * Float(sample)
            guard film.isBonded(at: SIMD2<Double>(finger)) else { endSweep(); return }
            for i in pockets.indices where pockets[i].z > 0 && !loads[i].separated {
                let separation = center(i) - finger
                let distance = simd_length(separation)
                let normal = distance > 0.001 ? separation / distance : direction
                let rim = pockets[i].z / simd_length(transform(i, atRest: true) * normal)
                let gap = distance - rim
                let t = min(1, max(0, (1.7 * pad - gap) / (1.5 * pad)))
                let load = t * t * (3 - 2 * t)
                // A brisk, centered stroke crosses the air before it can
                // slide aside. Test the entire segment, even on a dropped frame.
                let side = simd_dot(-separation, perpendicular)
                if speed >= Self.splitSpeed, abs(side) <= Self.cutBand * pockets[i].z,
                   pockets[i].z >= Self.minimumRadius * sqrt(2) {
                    let ahead = simd_dot(separation, direction)
                    if ahead > 0 {
                        if load > 0 { loads[i].target = normal * load }
                        continue
                    }
                    if ahead + simd_length(step) >= -0.001,
                       split(i, along: direction, offset: side, film: film) { continue }
                }

                // Only the closing component displaces air. A glancing swipe
                // slides around the pocket. Pulling away never sucks it back.
                let push = max(0, simd_dot(step, normal)) * load
                if push > 0 {
                    loads[i].target = normal * load
                    displace(i, to: center(i) + normal * push, film: film)
                }
            }
        }
    }

    mutating func endSweep() {
        for i in loads.indices { loads[i].separated = false }
    }

    /// Every child needs enough air for a distinct, draggable outline.
    private static let minimumRadius: Float = 6.5
    private static let splitSpeed: CGFloat = 260
    private static let cutBand: Float = 0.42

    private func fits(_ p: Point, radius: Float, replacing i: Int, film: Film) -> Bool {
        let point = SIMD2<Double>(p)
        guard film.shape.bodyDistance(point) < -Double(radius),
              film.phase == .attached || film.isBonded(at: point) else { return false }
        return !pockets.indices.contains { j in
            i != j && pockets[j].z > 0 && simd_distance(center(j), p) < radius + pockets[j].z + 2
        }
    }

    /// A tap on the center has no useful pressure direction. Send the pocket
    /// sideways into open film, shortening the slide on narrow shapes.
    @discardableResult
    mutating func tap(film: Film) -> Bool {
        guard let i = held, !dragStarted, pockets[i].z > 0 else { return false }
        let radius = pockets[i].z
        guard simd_length(transform(i) * offset) <= radius * 0.8 else { return false }
        let start = center(i)
        let side: Float = start.x > 0 ? -1 : 1
        let directions = [Point(side, 0), Point(-side, 0), Point(0, 1), Point(0, -1)]
        for distance in [radius * 1.35 + 3, radius * 0.85, radius * 0.48] {
            for axis in directions {
                let end = start + axis * distance
                guard fits(end, radius: radius, replacing: i, film: film),
                      film.isBonded(at: SIMD2<Double>((start + end) * 0.5)) else { continue }
                slides.removeAll { $0.slot == i || $0.child == i }
                slides.append(Slide(slot: i, child: nil, origin: start))
                pockets[i].x = end.x
                pockets[i].y = end.y
                loads[i].target = axis * 0.80
                dragStarted = true
                return true
            }
        }
        return false
    }

    /// The cut is perpendicular to the line between the two new centers.
    /// Divide area according to the offset of the swipe and keep the pair's
    /// weighted center at the original pocket whenever there is room.
    private mutating func split(_ i: Int, along direction: Point, offset: Float, film: Film) -> Bool {
        let radius = pockets[i].z
        let normal = Point(-direction.y, direction.x)
        let minimumShare = max(0.28, Self.minimumRadius * Self.minimumRadius / (radius * radius))
        guard minimumShare <= 0.5, abs(offset) <= Self.cutBand * radius else { return false }
        let share = min(1 - minimumShare, max(minimumShare, 0.5 - 0.58 * offset / radius))
        let first = radius * sqrt(share)
        let second = radius * sqrt(1 - share)
        let gap = first + second + max(5, radius * 0.38)
        let origin = center(i)
        for shift: Float in [0, 0.25, -0.25, 0.5, -0.5] {
            let a = origin + normal * (gap * (1 - share) + shift * radius)
            let b = a - normal * gap
            guard fits(a, radius: first, replacing: i, film: film),
                  fits(b, radius: second, replacing: i, film: film) else { continue }

            // A closing lobe can still occupy a slot after its air is gone.
            let free = pockets.indices.first { index in
                pockets[index].z == 0 && !collapses.contains { $0.slot == index || $0.destination == index }
            }
            let j = free ?? pockets.count
            // 32 slots (including animations) stay below Metal's inline byte limit.
            guard j < 32 else { return false }
            if free == nil {
                pockets.append(.zero)
                loads.append(Load())
            }
            slides.removeAll { $0.slot == i || $0.child == i || $0.slot == j || $0.child == j }
            collapses.removeAll { $0.destination == i }
            slides.append(Slide(slot: i, child: j, origin: origin))
            pockets[i] = SIMD4(a.x, a.y, first, 0)
            pockets[j] = SIMD4(b.x, b.y, second, 0)
            // Both sides keep the indent left by the same fingertip.
            loads[i] = Load(separated: true, target: normal * 0.66)
            loads[j] = Load(separated: true, target: -normal * 0.66)
            return true
        }
        return false
    }

    private mutating func displace(_ i: Int, to point: Point, film: Film) {
        pockets[i].x = point.x
        pockets[i].y = point.y
        let p = SIMD2<Double>(point)
        let edge = film.shape.bodyDistance(p)
        let bonded = edge < 0 && (film.phase == .attached || film.isBonded(at: p))
        if bonded { absorbNeighbors(into: i) }

        // The leading rim opens the seal. Keep that end pinned to the edge
        // while the remaining air drains, even on a curved or slanted face.
        let radius = pockets[i].z
        guard !bonded || edge >= -1.5 * Double(radius) else { return }
        let dx = SIMD2<Double>(1, 0), dy = SIMD2<Double>(0, 1)
        let distance = film.shape.bodyDistance
        let gradient = Point(Float(distance(p + dx) - distance(p - dx)),
                             Float(distance(p + dy) - distance(p - dy)))
        let outward = gradient / max(0.001, simd_length(gradient))
        let reach = radius * simd_length(transform(i, atRest: true).inverse * outward)
        guard !bonded || edge >= -Double(reach) else { return }
        let escape = outward * min(reach, max(0, -Float(edge)))
        collapses.append(Collapse(slot: i, destination: nil, origin: point, radius: radius, escape: escape))
        pockets[i].z = 0
        loads[i].target = .zero
    }

    private func touching(_ i: Int, _ j: Int) -> Bool {
        guard i != j, pockets[j].z > 0 else { return false }
        let delta = center(j) - center(i)
        let distance = simd_length(delta)
        if distance < 0.001 { return true }
        let axis = delta / distance
        let first = pockets[i].z / simd_length(transform(i) * axis)
        let second = pockets[j].z / simd_length(transform(j) * axis)
        // Allow for the soft neck where the two film edges meet.
        return distance <= first + second + 0.15 * min(first, second)
    }

    private mutating func absorbNeighbors(into i: Int) {
        // The enlarged footprint can reach a third pocket on this same step.
        while let j = pockets.indices.first(where: { touching(i, $0) }) {
            let r = pockets[j].z
            collapses.append(Collapse(slot: j, destination: i, origin: center(j), radius: r))
            // For a thin trapped layer, conserve footprint area (pi * r²).
            pockets[i].z = sqrt(pockets[i].z * pockets[i].z + r * r)
            pockets[j].z = 0
            loads[j].target = .zero
        }
    }

    mutating func release() {
        held = nil
        endSweep()
    }

    /// Returns true only while the material needs another frame to settle.
    mutating func advance(by seconds: Double, reduceMotion: Bool) -> Bool {
        if reduceMotion {
            for i in loads.indices { loads[i] = Load(separated: loads[i].separated) }
            collapses.removeAll()
            slides.removeAll()
            return false
        }
        let dt = Float(seconds)
        var changing = false
        for i in loads.indices where loads[i].advance(dt) { changing = true }
        guard !collapses.isEmpty || !slides.isEmpty else { return changing }
        for i in slides.indices {
            let duration: Float = slides[i].child == nil ? 0.19 : 0.24
            slides[i].progress += dt / duration
        }
        slides.removeAll { $0.progress >= 1 }
        for i in collapses.indices {
            let duration: Float = collapses[i].destination == nil ? 0.12 : 0.24
            collapses[i].progress += dt / duration
        }
        collapses.removeAll { $0.progress >= 1 }
        return changing || !slides.isEmpty || !collapses.isEmpty
    }

    /// Reconstruct the visible lobes in reverse merge order. This also
    /// handles a second collision before the first neck has closed.
    var renderedPockets: [SIMD4<Float>] {
        guard !collapses.isEmpty || !slides.isEmpty else { return pockets }
        var result = pockets
        for slide in slides where result[slide.slot].z > 0 {
            let i = slide.slot
            let t = slide.progress
            let travel = slide.child == nil ? 1 - (1 - t) * (1 - t) * (1 - t) : t * t * (3 - 2 * t)
            if let j = slide.child, result[j].z > 0 {
                // Grow a connected lobe before the neck pinches off.
                let r = result[j].z
                result[j].z = r * sqrt(travel)
                result[i].z = sqrt(result[i].z * result[i].z + r * r * (1 - travel))
                let child = slide.origin + (center(j) - slide.origin) * (0.5 + 0.5 * travel)
                result[j].x = child.x
                result[j].y = child.y
            }
            let p = slide.origin + (center(i) - slide.origin) * travel
            result[i].x = p.x
            result[i].y = p.y
        }
        for collapse in collapses.reversed() {
            let t = collapse.progress
            let remaining = 1 - t * t * (3 - 2 * t)
            var radius = collapse.radius * remaining
            var p = collapse.origin + collapse.escape * (1 - remaining)
            if let target = collapse.destination {
                let survivor = result[target]
                guard survivor.z > 0 else { continue }
                radius = min(radius, survivor.z)
                result[target].z = sqrt(max(0, survivor.z * survivor.z - radius * radius))
                let anchor = Point(survivor.x, survivor.y)
                let delta = p - anchor
                let reach = (result[target].z + radius) * remaining
                p = anchor + delta * min(remaining, reach / max(0.001, simd_length(delta)))
            }
            result[collapse.slot] = SIMD4(p.x, p.y, radius, 0)
        }
        return result
    }
}
