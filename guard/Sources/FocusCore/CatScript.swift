import Foundation

/// The walking cat's timeline: enter from the nearer screen edge, walk to the target, turn to the viewer, sit,
/// raise a paw, swat, then turn and walk back off. Pure maths, so the app's 3D view and the close timer share one clock.
public struct CatScript: Sendable, Equatable {
    public struct Pose: Sendable, Equatable {
        public var x: Double        // centre of the feet, in the stage's points
        public var facing: Double   // +1 side-on walking right, -1 walking left, 0 facing the viewer
        public var walking: Bool
        public var sit: Double      // 0...1
        public var paw: Double      // how far the swatting leg is raised, radians-ish (0 down, 2.7 over the head)
        public var happy: Bool      // closed eyes and open mouth right after the swat
    }

    public static let speed = 260.0, minWalk = 1.2, maxWalk = 3.5
    static let turn = 0.35, sitTime = 0.35, raise = 0.4, hold = 0.12, swing = 0.12, linger = 0.5

    public let startX: Double
    public let targetX: Double
    public let walkIn: Double
    private var dir: Double { targetX >= startX ? 1 : -1 }

    public var arrive: Double { walkIn }
    public var swatTime: Double { arrive + Self.sitTime + Self.raise + Self.hold + Self.swing }
    public var leave: Double { swatTime + Self.linger }
    public var duration: Double { leave + walkIn }

    public init(targetX: Double, screenMinX: Double, screenMaxX: Double, margin: Double = 80) {
        let fromLeft = targetX - screenMinX <= screenMaxX - targetX
        startX = fromLeft ? screenMinX - margin : screenMaxX + margin
        self.targetX = targetX
        walkIn = min(Self.maxWalk, max(Self.minWalk, abs(targetX - startX) / Self.speed))
    }

    public func pose(at t: Double) -> Pose {
        if t < arrive {
            return Pose(x: startX + (targetX - startX) * ease(t / arrive), facing: dir, walking: true, sit: 0, paw: 0, happy: false)
        }
        if t >= duration {
            return Pose(x: startX, facing: -dir, walking: false, sit: 0, paw: 0, happy: false)
        }
        if t >= leave {
            return Pose(x: targetX + (startX - targetX) * ease((t - leave) / walkIn), facing: -dir, walking: true, sit: 0, paw: 0, happy: false)
        }
        // Staying: turn to the viewer, sit, swat, then turn back the way it came.
        let turnIn = 1 - ease(clamp((t - arrive) / Self.turn))
        let turnOut = ease(clamp((t - (leave - Self.turn)) / Self.turn))
        let facing = turnOut > 0 ? -dir * turnOut : dir * turnIn
        let sit = clamp((t - arrive - 0.05) / 0.3) * (1 - clamp((t - (leave - 0.4)) / 0.3))
        let up = arrive + Self.sitTime, top = up + Self.raise, release = top + Self.hold
        let paw: Double
        switch t {
        case ..<up: paw = 0
        case ..<top: paw = 2.7 * ease((t - up) / Self.raise)
        case ..<release: paw = 2.7
        case ..<swatTime: paw = 2.7 - 2.0 * ((t - release) / Self.swing)
        case ..<(swatTime + 0.3): paw = 0.7
        default: paw = 0
        }
        return Pose(x: targetX, facing: facing, walking: false, sit: sit, paw: paw,
                    happy: t >= swatTime && t < swatTime + 0.45)
    }

    private func clamp(_ v: Double) -> Double { min(1, max(0, v)) }
    private func ease(_ v: Double) -> Double { let c = clamp(v); return c * c * (3 - 2 * c) }
}

public enum TabGeometry {
    /// Estimated centre x of tab `index` (1-based) of `count` in a browser window.
    /// shortcut: browsers don't expose tab frames, so tabs are assumed to share the strip between the window
    /// buttons and the toolbar buttons evenly; upgrade to Accessibility (AXTabGroup) if the cat lands off-target.
    public static func tabCenterX(windowX: Double, windowWidth: Double, index: Int, count: Int,
                                  leading: Double = 90, trailing: Double = 90) -> Double {
        let left = windowX + leading, right = windowX + windowWidth - trailing
        let n = max(1, count), i = min(max(1, index), n)
        return left + (right - left) * (Double(i) - 0.5) / Double(n)
    }
}
