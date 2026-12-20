# ``FilmPhysics``

Simulate the shape, adhesion and movement of a single sheet of protective film.

## Overview

PeelKit uses this target internally. For a SwiftUI app, start with `.protectiveFilm()` in `PeelKit`. If you're working on the simulation, follow one sheet through a frame.

1. ``FilmShape`` defines the outline and pull tab. ``Film`` builds the mesh and tracks which vertices still adhere to the backing.
2. ``Film/layout(center:scale:room:bottomInset:)`` updates the backing and the available drawing area. Coordinates are measured in points from the surface's top-left corner.
3. ``Film/pick(at:)`` checks whether a touch reaches loose material. Start the drag with ``Film/grab(at:)``, update it with ``Film/move(to:)`` and release it with ``Film/drop()``.
4. Call ``Film/advance(by:)`` with elapsed seconds. Draw the resulting pose even when the method returns `false`, then pause until input or layout changes wake the simulation.

The adhesion state in ``Film/phase-swift.property`` and the touch state in ``Film/isHeld`` are independent. A detached sheet can still be in the user's hand. After release, ``Film/dropBehavior-swift.property`` determines whether it settles or leaves the drawing area.

## Topics

### Define and simulate a sheet

- ``FilmShape``
- ``Film``
