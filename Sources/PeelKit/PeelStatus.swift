import FilmPhysics

/// The current state of a single sheet, reported by ``PeelConfiguration/onStatusChange``.
///
/// A short drag can leave a ``partial`` flap. A full peel can pass through
/// ``held`` and ``loose``. Only a sheet that falls out of view reaches ``removed``.
public enum PeelStatus: Sendable {
    /// The sheet is fitted and the grip is available.
    case attached

    /// The user is pulling while part of the film remains attached.
    case peeling

    /// The user released the flap with some adhesive still holding it in place.
    case partial

    /// The user is holding a fully detached sheet, including after picking it up.
    case held

    /// The detached sheet has been released and is falling or resting.
    case loose

    /// The whole sheet has fallen offscreen and its simulation has been discarded.
    case removed

    /// The Metal renderer could not start. The underlying view remains usable.
    case unavailable

    init(_ film: Film) {
        if film.isRemoved { self = .removed; return }
        switch film.phase {
        case .attached: self = film.isHeld ? .peeling : .attached
        case .partial: self = film.isHeld ? .peeling : .partial
        case .loose: self = film.isHeld ? .held : .loose
        }
    }
}
