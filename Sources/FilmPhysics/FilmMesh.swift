import simd

/// Material topology. A narrow margin outside the cut lets the shader
/// antialias the exact outline without showing the edges of the triangles.
struct FilmMesh {
    struct Link {
        let a, b: Int
        let length: Double
        let tether: Bool
    }

    let gap: Double
    private(set) var rest: [SIMD2<Double>]
    private(set) var solid: [Bool]
    private(set) var initialGlue: [Double]
    private(set) var triangles: [(Int, Int, Int)]
    private(set) var links: [Link]
    private(set) var bends: [(Int, Int, Int)]
    private(set) var neighbors: [[Int]]

    init(shape: FilmShape) {
        let half = shape.halfSize
        // Aim for 13 intervals along the shorter axis. Bound the solver's
        // working set for very wide or very tall controls.
        let desired = min(half.x, half.y) / 13
        let minStep = max(half.x, half.y) / 96
        let rows = max(3, Int((half.y / max(desired, minStep)).rounded())) + 1
        let step = half.y * 2 / Double(rows - 1)
        let width = max(half.x, shape.tabCenter + shape.tabHalfSize.x) + half.x
        let columns = Int((width / step).rounded(.up)) + 4
        gap = step

        func local(_ i: Int, _ j: Int) -> SIMD2<Double> {
            SIMD2(Double(i - 1), Double(j) - Double(rows - 1) * 0.5) * step - SIMD2(half.x, 0)
        }

        let distances = (0..<(columns * rows)).map {
            Float(shape.distance(local($0 % columns, $0 / columns)))
        }
        var indices = [Int](repeating: -1, count: distances.count)
        var cells = [(Int, Int)]()
        for y in 0..<(rows - 1) {
            for x in 0..<(columns - 1) {
                let n = y * columns + x
                let corners = [n, n + 1, n + columns, n + columns + 1]
                guard corners.contains(where: { distances[$0] < 0.5 }) else { continue }
                cells.append((x, y))
                for i in corners { indices[i] = 0 }
            }
        }

        var rest = [SIMD2<Double>]()
        var solid = [Bool]()
        var initialGlue = [Double]()
        for n in indices.indices where indices[n] >= 0 {
            indices[n] = rest.count
            let p = local(n % columns, n / columns)
            let loose = shape.bodyDistance(p) > 0.5 && p.x > shape.tabCenter - 5 * shape.grip - step
                && abs(p.y) < shape.tabHalfSize.y + 1.5 * step
            // The reference stores rest coordinates as float32, then solves in double precision.
            rest.append(SIMD2<Double>(SIMD2<Float>(p)))
            solid.append(distances[n] <= 1.5)
            initialGlue.append(loose ? 0 : 1)
        }
        self.rest = rest
        self.solid = solid
        self.initialGlue = initialGlue

        func index(_ x: Int, _ y: Int) -> Int {
            guard x >= 0, y >= 0, x < columns, y < rows else { return -1 }
            return indices[y * columns + x]
        }

        var triangles = [(Int, Int, Int)]()
        func addFace(_ a: Int, _ b: Int, _ c: Int) {
            triangles.append(shape.tab == .right ? (a, b, c) : (a, c, b))
        }
        for (x, y) in cells {
            let a = index(x, y), b = index(x + 1, y)
            let c = index(x, y + 1), d = index(x + 1, y + 1)
            if (x + y).isMultiple(of: 2) {
                addFace(a, b, d)
                addFace(a, d, c)
            } else {
                addFace(a, b, c)
                addFace(b, d, c)
            }
        }
        self.triangles = triangles

        var links = [Link]()
        var bends = [(Int, Int, Int)]()
        var neighbors = [[Int]](repeating: [], count: rest.count)
        func link(_ a: Int, _ b: Int, tether: Bool = false) {
            guard a >= 0, b >= 0 else { return }
            links.append(Link(a: a, b: b, length: simd_distance(rest[a], rest[b]), tether: tether))
        }
        func bend(_ a: Int, _ b: Int, _ c: Int) {
            if a >= 0, b >= 0, c >= 0 { bends.append((a, b, c)) }
        }
        for y in 0..<rows {
            for x in 0..<columns {
                let n = index(x, y)
                guard n >= 0 else { continue }
                link(n, index(x + 1, y))
                link(n, index(x, y + 1))
                link(n, index(x + 1, y + 1))
                link(index(x + 1, y), index(x, y + 1))
                // Long tethers prevent stretch but allow the sheet to fold over itself.
                for span in [3, 9] {
                    link(n, index(x + span, y), tether: true)
                    link(n, index(x, y + span), tether: true)
                }
                link(n, index(x + 4, y + 4), tether: true)
                link(index(x + 4, y), index(x, y + 4), tether: true)
                bend(index(x - 1, y), n, index(x + 1, y))
                bend(index(x, y - 1), n, index(x, y + 1))
                bend(index(x - 1, y - 1), n, index(x + 1, y + 1))
                bend(index(x + 1, y - 1), n, index(x - 1, y + 1))
                for dy in -1...1 {
                    for dx in -1...1 {
                        let other = index(x + dx, y + dy)
                        if other >= 0, other != n { neighbors[n].append(other) }
                    }
                }
            }
        }
        self.links = links
        self.bends = bends
        self.neighbors = neighbors
    }

    /// Duplicate one column so there is neither a missing strip nor a tether
    /// across the cut. Material coordinates and the rendered triangle count stay intact.
    mutating func split(at seam: Double) -> (copies: [Int], tabSide: [Bool]) {
        let copies = rest.indices.filter { rest[$0].x == seam }
        let count = rest.count
        let twin = Dictionary(uniqueKeysWithValues: copies.enumerated().map { ($1, count + $0) })
        let tabSide = rest.map { $0.x > seam } + Array(repeating: true, count: copies.count)
        func copy(_ i: Int) -> Int { twin[i] ?? i }
        for i in copies {
            rest.append(rest[i])
            solid.append(solid[i])
            initialGlue.append(0)
        }
        triangles = triangles.map { a, b, c in
            tabSide[a] || tabSide[b] || tabSide[c] ? (copy(a), copy(b), copy(c)) : (a, b, c)
        }
        var splitLinks: [Link] = []
        for link in links {
            let a = link.a, b = link.b
            if rest[a].x <= seam && rest[b].x <= seam { splitLinks.append(link) }
            if rest[a].x >= seam && rest[b].x >= seam {
                splitLinks.append(Link(a: copy(a), b: copy(b), length: link.length, tether: link.tether))
            }
        }
        links = splitLinks
        var splitBends: [(Int, Int, Int)] = []
        for (a, b, c) in bends {
            if max(rest[a].x, rest[b].x, rest[c].x) <= seam { splitBends.append((a, b, c)) }
            if min(rest[a].x, rest[b].x, rest[c].x) >= seam { splitBends.append((copy(a), copy(b), copy(c))) }
        }
        bends = splitBends
        let old = neighbors
        neighbors = (Array(old.indices) + copies).enumerated().map { index, original in
            if tabSide[index] {
                return old[original].filter { rest[$0].x >= seam }.map(copy)
            }
            return old[original].filter { rest[$0].x <= seam }
        }
        return (copies, tabSide)
    }
}
