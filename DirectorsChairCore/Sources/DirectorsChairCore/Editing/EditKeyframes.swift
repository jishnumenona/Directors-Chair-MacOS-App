// DirectorsChairCore/Editing/EditKeyframes.swift
//
// DC-0137 Editor: any numeric attribute of a clip can be animated. A
// property is addressed by path ("transform.scale", "opacity", "gainDb",
// "effect.<id>.<param>"); its keyframes, when present, override the stored
// value. The renderer asks one question — "what is this property at this
// moment?" — and this file answers it identically for preview and export.

import Foundation

public enum EditCurve {
    /// Eased progress 0…1 for a raw progress 0…1.
    public static func ease(_ t: Double, _ interpolation: EditInterpolation, bezier: [Double]? = nil) -> Double {
        let x = min(1, max(0, t))
        switch interpolation {
        case .linear: return x
        case .hold: return 0
        case .easeIn: return cubicBezier(x, 0.42, 0, 1, 1)
        case .easeOut: return cubicBezier(x, 0, 0, 0.58, 1)
        case .easeInOut: return cubicBezier(x, 0.42, 0, 0.58, 1)
        case .bezier:
            guard let b = bezier, b.count == 4 else { return x }
            return cubicBezier(x, b[0], b[1], b[2], b[3])
        }
    }

    /// CSS-style cubic bezier through (0,0) and (1,1): solve x(s) = t, return y(s).
    public static func cubicBezier(_ t: Double, _ x1: Double, _ y1: Double, _ x2: Double, _ y2: Double) -> Double {
        func component(_ s: Double, _ a: Double, _ b: Double) -> Double {
            let inverse = 1 - s
            return 3 * inverse * inverse * s * a + 3 * inverse * s * s * b + s * s * s
        }
        var low = 0.0, high = 1.0, s = t
        for _ in 0..<24 {
            let x = component(s, x1, x2)
            if abs(x - t) < 1e-6 { break }
            if x < t { low = s } else { high = s }
            s = (low + high) / 2
        }
        return component(s, y1, y2)
    }

    public static func value(of keyframes: [EditKeyframe], at time: EditTicks) -> Double? {
        guard let first = keyframes.first else { return nil }
        if time <= first.time { return first.value }
        guard let last = keyframes.last else { return nil }
        if time >= last.time { return last.value }
        for index in 0..<(keyframes.count - 1) {
            let a = keyframes[index], b = keyframes[index + 1]
            guard time >= a.time, time < b.time else { continue }
            if a.interpolation == .hold { return a.value }
            let span = Double(b.time - a.time)
            let progress = span > 0 ? Double(time - a.time) / span : 1
            let eased = ease(progress, a.interpolation, bezier: a.bezier)
            return a.value + (b.value - a.value) * eased
        }
        return last.value
    }
}

extension EditClip {
    /// Every path that can be set or keyframed on this clip.
    public static let numericPaths: [String] = [
        "transform.x", "transform.y", "transform.scale", "transform.scaleX", "transform.scaleY",
        "transform.rotation", "transform.anchorX", "transform.anchorY",
        "transform.cropLeft", "transform.cropTop", "transform.cropRight", "transform.cropBottom",
        "opacity", "gainDb", "pan", "title.fontSize", "title.tracking"
    ]

    /// The stored (un-animated) value of a numeric property.
    public func baseValue(_ path: String) -> Double? {
        switch path {
        case "transform.x": return transform.x
        case "transform.y": return transform.y
        case "transform.scale": return transform.scale
        case "transform.scaleX": return transform.scaleX
        case "transform.scaleY": return transform.scaleY
        case "transform.rotation": return transform.rotation
        case "transform.anchorX": return transform.anchorX
        case "transform.anchorY": return transform.anchorY
        case "transform.cropLeft": return transform.cropLeft
        case "transform.cropTop": return transform.cropTop
        case "transform.cropRight": return transform.cropRight
        case "transform.cropBottom": return transform.cropBottom
        case "opacity": return opacity
        case "gainDb": return gainDb
        case "pan": return pan
        case "title.fontSize": return title?.fontSize
        case "title.tracking": return title?.tracking
        default:
            guard let (effectId, param) = EditClip.effectPath(path),
                  let effect = effects.first(where: { $0.id == effectId }) else { return nil }
            return effect.params[param]?.doubleValue
        }
    }

    /// Stores a numeric property. Returns false when the path does not exist.
    @discardableResult
    public mutating func setBaseValue(_ path: String, _ value: Double) -> Bool {
        switch path {
        case "transform.x": transform.x = value
        case "transform.y": transform.y = value
        case "transform.scale": transform.scale = value
        case "transform.scaleX": transform.scaleX = value
        case "transform.scaleY": transform.scaleY = value
        case "transform.rotation": transform.rotation = value
        case "transform.anchorX": transform.anchorX = value
        case "transform.anchorY": transform.anchorY = value
        case "transform.cropLeft": transform.cropLeft = value
        case "transform.cropTop": transform.cropTop = value
        case "transform.cropRight": transform.cropRight = value
        case "transform.cropBottom": transform.cropBottom = value
        case "opacity": opacity = value
        case "gainDb": gainDb = value
        case "pan": pan = value
        case "title.fontSize":
            guard title != nil else { return false }
            title?.fontSize = value
        case "title.tracking":
            guard title != nil else { return false }
            title?.tracking = value
        default:
            guard let (effectId, param) = EditClip.effectPath(path),
                  let index = effects.firstIndex(where: { $0.id == effectId }) else { return false }
            effects[index].params[param] = .number(value)
        }
        return true
    }

    /// "effect.<id>.<param>" → (id, param).
    public static func effectPath(_ path: String) -> (String, String)? {
        let parts = path.split(separator: ".", maxSplits: 2).map(String.init)
        guard parts.count == 3, parts[0] == "effect" else { return nil }
        return (parts[1], parts[2])
    }

    /// The property's value at a moment inside the clip (ticks from its start).
    public func value(_ path: String, at localTime: EditTicks, fallback: Double = 0) -> Double {
        if let frames = keyframes[path], let animated = EditCurve.value(of: frames, at: localTime) {
            return animated
        }
        return baseValue(path) ?? fallback
    }

    public var isAnimated: Bool { keyframes.contains { !$0.value.isEmpty } }

    /// The transform with every animated component evaluated at a moment.
    public func transform(at localTime: EditTicks) -> EditTransform {
        guard keyframes.keys.contains(where: { $0.hasPrefix("transform.") }) else { return transform }
        var resolved = transform
        resolved.x = value("transform.x", at: localTime)
        resolved.y = value("transform.y", at: localTime)
        resolved.scale = value("transform.scale", at: localTime)
        resolved.scaleX = value("transform.scaleX", at: localTime)
        resolved.scaleY = value("transform.scaleY", at: localTime)
        resolved.rotation = value("transform.rotation", at: localTime)
        resolved.anchorX = value("transform.anchorX", at: localTime)
        resolved.anchorY = value("transform.anchorY", at: localTime)
        resolved.cropLeft = value("transform.cropLeft", at: localTime)
        resolved.cropTop = value("transform.cropTop", at: localTime)
        resolved.cropRight = value("transform.cropRight", at: localTime)
        resolved.cropBottom = value("transform.cropBottom", at: localTime)
        return resolved
    }

    /// An effect's parameters with animated numbers evaluated at a moment.
    public func params(of effect: EditEffect, at localTime: EditTicks) -> [String: EditValue] {
        let prefix = "effect.\(effect.id)."
        guard keyframes.keys.contains(where: { $0.hasPrefix(prefix) }) else { return effect.params }
        var resolved = effect.params
        for (path, frames) in keyframes where path.hasPrefix(prefix) {
            if let animated = EditCurve.value(of: frames, at: localTime) {
                resolved[String(path.dropFirst(prefix.count))] = .number(animated)
            }
        }
        return resolved
    }

    // MARK: Speed ramps

    /// The shape of a speed ramp: relative rates over the clip's time. The
    /// clip's `speed` stays the AVERAGE rate, so its source range — and every
    /// trim rule built on it — is the same with or without a ramp.
    public var speedCurve: [EditKeyframe] { keyframes["speed"] ?? [] }
    public var isRamped: Bool { speedCurve.count > 1 }

    /// (clip time, source ticks consumed since the clip's start) at regular
    /// steps from 0 to the clip's end. Always starts at (0, 0) and ends at
    /// (duration, sourceDuration).
    public func speedTable(step: EditTicks) -> [(local: EditTicks, offset: EditTicks)] {
        let total = sourceDuration
        guard isRamped, duration > 0, step > 0 else { return [(0, 0), (duration, total)] }
        let curve = speedCurve
        func rate(_ time: EditTicks) -> Double { max(0.0001, EditCurve.value(of: curve, at: time) ?? 1) }
        // Integrate with four trapezoids per step.
        let fine = max(1, step / 4)
        var locals: [EditTicks] = [0], areas: [Double] = [0]
        var time: EditTicks = 0, area = 0.0, previous = rate(0), sinceMark: EditTicks = 0
        while time < duration {
            let next = min(duration, time + fine)
            let current = rate(next)
            area += (previous + current) / 2 * Double(next - time)
            sinceMark += next - time
            previous = current
            time = next
            if sinceMark >= step || time == duration {
                locals.append(time); areas.append(area); sinceMark = 0
            }
        }
        guard area > 0 else { return [(0, 0), (duration, total)] }
        var table: [(local: EditTicks, offset: EditTicks)] = []
        for index in locals.indices {
            var offset = EditTicks((areas[index] / area * Double(total)).rounded())
            if let last = table.last { offset = max(offset, last.offset) }
            table.append((locals[index], offset))
        }
        table[table.count - 1].offset = total
        return table
    }

    /// Source ticks consumed from the clip's start to a moment inside it.
    public func sourceOffset(at localTime: EditTicks) -> EditTicks {
        let local = min(max(0, localTime), duration)
        guard isRamped else { return EditTicks((Double(local) * speed).rounded()) }
        let table = speedTable(step: EditClock.timescale / 60)
        guard let upper = table.firstIndex(where: { $0.local >= local }) else { return sourceDuration }
        if upper == 0 { return 0 }
        let a = table[upper - 1], b = table[upper]
        let progress = b.local > a.local ? Double(local - a.local) / Double(b.local - a.local) : 1
        return a.offset + EditTicks((Double(b.offset - a.offset) * progress).rounded())
    }

    /// The actual playback rate at a moment (average speed × the ramp's shape).
    public func speed(at localTime: EditTicks) -> Double {
        guard isRamped, duration > 0 else { return speed }
        let window = max(1, EditClock.timescale / 60)
        let a = max(0, min(localTime, duration - window)), b = min(duration, a + window)
        guard b > a else { return speed }
        return max(0.0001, Double(sourceOffset(at: b) - sourceOffset(at: a)) / Double(b - a))
    }

    /// Linear gain 0…n at a moment: clip gain (or its keyframes) × fades.
    public func audioGain(at localTime: EditTicks) -> Double {
        guard !muted else { return 0 }
        let decibels = value("gainDb", at: localTime)
        var gain = decibels <= -96 ? 0 : pow(10, decibels / 20)
        if fadeIn > 0, localTime < fadeIn {
            gain *= max(0, Double(localTime) / Double(fadeIn))
        }
        if fadeOut > 0, localTime > duration - fadeOut {
            gain *= max(0, Double(duration - localTime) / Double(fadeOut))
        }
        return gain
    }
}
