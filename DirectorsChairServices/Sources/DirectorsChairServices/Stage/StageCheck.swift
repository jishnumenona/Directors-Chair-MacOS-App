import Foundation
import simd

/// The Stage view's report on one model, in words.
///
/// The app, not the person or the agent, says whether a model stands on the floor, is a
/// believable size and is light enough to draw. Each line that needs a look says what to do.
public struct StageCheck: Equatable, Sendable {
    public enum Fix: Equatable, Sendable {
        /// Multiply the model's size by this.
        case scale(Float)
        /// Raise the model by this many metres (negative lowers it).
        case lift(Float)
    }

    public struct Line: Equatable, Sendable, Identifiable {
        /// What the line is about: floor, size, weight or files.
        public var id: String
        public var isGood: Bool
        public var text: String
        /// What would put it right, when the app can do it.
        public var fix: Fix?
        /// The words on the button that does it.
        public var fixTitle: String?

        public init(id: String, isGood: Bool, text: String, fix: Fix? = nil, fixTitle: String? = nil) {
            self.id = id
            self.isGood = isGood
            self.text = text
            self.fix = fix
            self.fixTitle = fixTitle
        }
    }

    public var lines: [Line]

    public init(lines: [Line] = []) {
        self.lines = lines
    }

    /// How many lines need a look.
    public var toLookAt: Int { lines.filter { !$0.isGood }.count }

    /// One sentence for a list or an agent: "All good." or "2 things to look at."
    public var summary: String {
        switch toLookAt {
        case 0: return "All good."
        case 1: return "1 thing to look at."
        default: return "\(toLookAt) things to look at."
        }
    }

    /// The sizes a thing of each kind is usually between, along its longest side (a figure: its height), in metres.
    static func usual(_ kind: StageKind) -> ClosedRange<Float> {
        switch kind {
        case .set: return 1.5...2_000
        case .prop: return 0.02...8
        case .figure: return 0.4...2.6
        }
    }

    /// The report on a model as it is placed. `bytes` is what it takes on disk, when known.
    public static func report(on geometry: StageGeometry, kind: StageKind, name: String, bytes: Int? = nil) -> StageCheck {
        guard let bounds = geometry.bounds, !geometry.isEmpty else {
            return StageCheck(lines: [Line(id: "empty", isGood: false, text: "\(name) holds no surfaces to draw.")])
        }
        var lines: [Line] = []
        let size = bounds.size
        let noun = kind.title.lowercased()

        // Size, first: a model in the wrong unit also looks as if it floats or sinks.
        let measured = kind == .figure ? size.y : max(size.x, size.y, size.z)
        let range = usual(kind)
        var wrongUnit = false
        if measured > range.upperBound || measured < range.lowerBound {
            let tooLarge = measured > range.upperBound
            let tries: [(Float, String)] = tooLarge
                ? [(0.01, "centimetres"), (0.001, "millimetres"), (0.0254, "inches")]
                : [(100, "hundredths of its size"), (1000, "thousandths of its size")]
            let found = tries.first { range.contains(measured * $0.0) }
            let what = kind == .figure ? "tall" : "along its longest side"
            var text = "This \(noun) is \(StageWords.metres(measured)) \(what). "
            text += tooLarge ? "That is large for a \(noun)." : "That is small for a \(noun)."
            if let found {
                wrongUnit = true
                if tooLarge { text += " It may have been made in \(found.1)." }
                lines.append(Line(id: "size", isGood: false, text: text, fix: .scale(found.0),
                                  fixTitle: "Make it \(StageWords.metres(measured * found.0))"))
            } else {
                lines.append(Line(id: "size", isGood: false, text: text))
            }
        } else {
            lines.append(Line(id: "size", isGood: true, text: "Real size \(StageWords.size(size))"))
        }

        // The floor is at height 0.
        let slack = max(0.005, size.y * 0.005)
        let low = bounds.low.y
        if wrongUnit {
            // Put the size right first; the floor is judged after that.
        } else if low > slack {
            lines.append(Line(id: "floor", isGood: false,
                              text: "It floats \(StageWords.metres(low)) above the floor.",
                              fix: .lift(-low), fixTitle: "Set it on the floor"))
        } else if low < -slack, !(kind == .set && low >= -0.6) {
            lines.append(Line(id: "floor", isGood: false,
                              text: "It reaches \(StageWords.metres(-low)) below the floor.",
                              fix: .lift(-low), fixTitle: "Set it on the floor"))
        } else if low < -slack {
            lines.append(Line(id: "floor", isGood: true, text: "Its floor is \(StageWords.metres(-low)) thick, under the floor line"))
        } else {
            lines.append(Line(id: "floor", isGood: true, text: "Stands on the floor"))
        }

        let triangles = geometry.triangles
        let budget = kind.triangleBudget
        if triangles > budget {
            lines.append(Line(id: "weight", isGood: false,
                              text: "\(StageWords.count(triangles)) triangles. The starting budget for a \(noun) is \(StageWords.count(budget)). It is kept as you made it."))
        } else {
            lines.append(Line(id: "weight", isGood: true, text: "Light enough to draw: \(StageWords.count(triangles)) triangles"))
        }

        if let bytes, bytes > 25_000_000 {
            lines.append(Line(id: "files", isGood: false,
                              text: "Its files take \(StageWords.bytes(bytes)). Sync sends them whole; about 25 MB is the most a model should need."))
        }
        return StageCheck(lines: lines)
    }
}
