import CoreGraphics
import Foundation

/// Safe-triangle aim tracking for the thumbnail picker (S-091): decides
/// whether a moving pointer is heading diagonally from the taskbar into the
/// open thumbnail picker, so crossing neighboring app icons or empty space
/// neither switches nor closes the picker prematurely.
///
/// Coordinates use AppKit's global screen space (+y points upward), where the
/// thumbnail picker sits above the taskbar (`target.minY` is its bottom edge).
public struct PickerAim: Sendable {
    public struct Sample: Equatable, Sendable {
        public var point: CGPoint
        public var time: TimeInterval

        public init(point: CGPoint, time: TimeInterval) {
            self.point = point
            self.time = time
        }
    }

    /// How far back in time the trail looks for the triangle's apex,
    /// smoothing out single-frame horizontal steps on shallow diagonals.
    public static let trailWindow: TimeInterval = 0.15
    /// How many points closer to the picker the pointer must climb to count
    /// as continuing progress (ignores tiny resting hand tremor).
    public static let progressStep: CGFloat = 2
    /// A downward move larger than this (in points) ends an upward approach
    /// at once so turning away from the picker never lingers.
    public static let downwardTolerance: CGFloat = 1

    public private(set) var samples: [Sample] = []
    /// Highest `y` reached during the current diagonal approach.
    private var bestY: CGFloat?

    public init() {}

    /// Clears the trail and optionally seeds it with the pointer's current position.
    public mutating func reset(at point: CGPoint? = nil, time: TimeInterval = 0) {
        samples = point.map { [Sample(point: $0, time: time)] } ?? []
        bestY = nil
    }

    /// Records a pointer location at `time`.
    public mutating func record(_ point: CGPoint, at time: TimeInterval) {
        let cutoff = time - Self.trailWindow
        // Keep one anchor sample at or before the cutoff so a sudden move
        // after resting still knows where the pointer came from.
        while samples.count > 1, samples[1].time <= cutoff {
            samples.removeFirst()
        }
        guard samples.last?.point != point else { return }
        if let last = samples.last {
            if point.y < last.point.y - Self.downwardTolerance {
                // Reversed downward: anchor at the peak so moving away exits the triangle at once.
                samples = [last, Sample(point: point, time: time)]
                return
            }
            if point.y > last.point.y, samples.count >= 2, samples[0].point.y > last.point.y {
                // Started climbing out of a dip: anchor at the bottom of the dip.
                samples = [last, Sample(point: point, time: time)]
                return
            }
        }
        samples.append(Sample(point: point, time: time))
    }

    /// True when the latest pointer position lies inside the safe triangle
    /// from the trail's origin to the bottom edge of `target`.
    public func isHeading(toward target: CGRect) -> Bool {
        guard let origin = samples.first?.point, let current = samples.last?.point, samples.count > 1 else {
            return false
        }
        return Self.isHeading(from: origin, to: current, toward: target)
    }

    /// Evaluates whether the pointer is heading toward `target`, and whether
    /// it has climbed at least `progressStep` closer since the last progress mark.
    public mutating func trackProgress(toward target: CGRect) -> (heading: Bool, progressed: Bool) {
        guard isHeading(toward: target), let current = samples.last?.point else {
            bestY = nil
            return (false, false)
        }
        if let best = bestY {
            if current.y >= best + Self.progressStep {
                bestY = current.y
                return (true, true)
            }
            return (true, false)
        }
        bestY = current.y
        return (true, true)
    }

    /// Pure safe-triangle geometry: true when `current` is strictly above
    /// `origin` and inside the triangle `(origin, (target.minX, target.minY),
    /// (target.maxX, target.minY))`, or has already arrived inside `target`
    /// from below its bottom edge.
    public static func isHeading(from origin: CGPoint, to current: CGPoint, toward target: CGRect) -> Bool {
        guard !target.isEmpty else { return false }
        let baseY = target.minY
        guard origin.y < baseY, current.y > origin.y else { return false }
        if target.contains(current) { return true }
        guard current.y <= baseY else { return false }
        let t = (current.y - origin.y) / (baseY - origin.y)
        let leftX = origin.x + t * (target.minX - origin.x)
        let rightX = origin.x + t * (target.maxX - origin.x)
        return current.x >= leftX && current.x <= rightX
    }
}
