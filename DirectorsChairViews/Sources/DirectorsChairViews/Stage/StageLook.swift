// DirectorsChairViews/Stage/StageLook.swift
//
// DC-0180: the colours, type and small controls of the Stage screen, taken
// from the approved mock-up (reports/3D Stage design 2026-12-29/stage-mockup)
// and set on the app's own dark values, the same ones the "Record a take"
// screen uses. Those live in RTLook; the ones Stage needs are repeated here.

import DirectorsChairServices
import SwiftUI

enum STLook {
    /// Behind everything.
    static let board = Color(hex: "#121212")
    /// The shelf and the side.
    static let panel = Color(hex: "#1a1a1a")
    /// Behind the 3D view: the colour the renderer clears to.
    static let view = Color(hex: "#141414")
    static let raised = Color(hex: "#262626")
    static let well = Color(hex: "#0e0e0e")
    /// The chips and the strip that float on the 3D view.
    static let float = Color(hex: "#1e1e1e").opacity(0.9)

    static let text = Color(hex: "#f2f2f2")
    static let bright = Color(hex: "#e6e6e6")
    static let mid = Color(hex: "#b4b4b4")
    static let soft = Color(hex: "#9a9a9a")
    static let cap = Color(hex: "#8f8f8f")
    static let dim = Color(hex: "#7d7d7d")

    static let accent = Color(hex: "#2dd4bf")
    static let accentSoft = Color(hex: "#2dd4bf").opacity(0.14)
    static let amber = Color(hex: "#e8b339")
    static let good = Color(hex: "#7fcf9a")
    static let red = Color(hex: "#ff453a")
    static let redText = Color(hex: "#ff8c84")

    static func line(_ opacity: Double = 0.1) -> Color { Color.white.opacity(opacity) }

    static func mono(_ size: CGFloat, weight: Font.Weight = .regular) -> Font {
        .system(size: size, weight: weight, design: .monospaced)
    }

    /// A small spaced-out heading, as over each part of the shelf and the side.
    static func cap(_ text: String) -> some View {
        Text(text.uppercased())
            .font(.system(size: 10, weight: .semibold))
            .tracking(1.2)
            .foregroundColor(STLook.dim)
            .lineLimit(1)
    }
}

/// A row of choices that floats on the 3D view, with its word in front: "Look  Clay | Colour | …".
struct STChips<Trailing: View>: View {
    struct Choice: Identifiable, Equatable {
        var id: String
        var title: String
    }

    let label: String
    let choices: [Choice]
    let chosen: String
    /// The accessibility id of each chip is this, a dash and the choice's id.
    let identifier: String
    let choose: (String) -> Void
    @ViewBuilder var trailing: Trailing

    var body: some View {
        HStack(spacing: 2) {
            Text(label)
                .font(.system(size: 11.5))
                .foregroundColor(STLook.dim)
                .padding(.leading, 8)
                .padding(.trailing, 6)
            ForEach(choices) { choice in
                let on = choice.id == chosen
                Button { choose(choice.id) } label: {
                    Text(choice.title)
                        .font(.system(size: 12, weight: on ? .semibold : .regular))
                        .foregroundColor(on ? STLook.text : STLook.soft)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                        .background(RoundedRectangle(cornerRadius: 6).fill(on ? STLook.raised : Color.clear))
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(on ? .isSelected : [])
                .accessibilityIdentifier("\(identifier)-\(choice.id)")
            }
            trailing
        }
        .lineLimit(1)
        .fixedSize()
        .padding(2)
        .background(RoundedRectangle(cornerRadius: 8).fill(STLook.float))
        .overlay(RoundedRectangle(cornerRadius: 8).stroke(STLook.line(0.14), lineWidth: 1))
    }
}

extension STChips where Trailing == EmptyView {
    init(label: String, choices: [Choice], chosen: String, identifier: String, choose: @escaping (String) -> Void) {
        self.init(label: label, choices: choices, chosen: chosen, identifier: identifier, choose: choose) { EmptyView() }
    }
}

/// A small round-ended choice, as on the selection strip: lit when it is the one in force.
struct STPill: View {
    let title: String
    var isOn = false
    let identifier: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 12, weight: isOn ? .semibold : .regular))
                .foregroundColor(isOn ? STLook.accent : STLook.soft)
                .lineLimit(1)
                .fixedSize()
                .padding(.horizontal, 9)
                .padding(.vertical, 3)
                .background(Capsule().fill(isOn ? STLook.accentSoft : Color.clear))
                .overlay(Capsule().stroke(isOn ? STLook.accent : STLook.line(0.16), lineWidth: 1))
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isOn ? .isSelected : [])
        .accessibilityIdentifier(identifier)
    }
}

/// What the Stage screen's columns are in a window of a given width.
public enum StageLayout {
    public static let shelfWidth: CGFloat = 248
    public static let wideSide: CGFloat = 296
    public static let narrowSide: CGFloat = 248
    /// The least the 3D view is ever given.
    public static let minimumView: CGFloat = 360

    public struct Columns: Equatable {
        public var shelf: CGFloat
        /// The side's width. It is always this wide when shown.
        public var side: CGFloat
        /// True when the side has its own column. False when it is shown over the 3D view, on request.
        public var sideHasColumn: Bool
        /// What is left for the 3D view.
        public var view: CGFloat
    }

    /// The shelf always shows. The side narrows under 1180 points, and under 980 it
    /// gives its column to the 3D view and opens over it when asked for.
    public static func columns(width: CGFloat) -> Columns {
        let shelf = shelfWidth
        if width < 980 {
            return Columns(shelf: shelf, side: narrowSide, sideHasColumn: false, view: max(0, width - shelf - 1))
        }
        let side = width < 1180 ? narrowSide : wideSide
        return Columns(shelf: shelf, side: side, sideHasColumn: true, view: max(0, width - shelf - side - 2))
    }

    /// Whether the renderer draws its small plan in the corner of a view of this width: the same rule it uses.
    public static func showsPlan(view: StageCamera.View, hasModel: Bool, canDraw: Bool, width: CGFloat) -> Bool {
        canDraw && hasModel && view != .plan && width >= 420
    }

    /// "GLB, USDZ and OBJ": the file endings as a person reads them.
    public static func formats(_ endings: [String]) -> String {
        let upper = endings.map { $0.uppercased() }
        guard let last = upper.last, upper.count > 1 else { return upper.first ?? "" }
        return upper.dropLast().joined(separator: ", ") + " and " + last
    }

    /// The quiet line under "Bring in a model": what opens, and what needs Blender.
    public static func opensLine(readable: [String], hasBlender: Bool) -> String {
        guard !readable.isEmpty else { return "" }
        var line = "Opens \(formats(readable)) files."
        let viaBlender = readable.filter { ["blend", "fbx"].contains($0.lowercased()) }
        if !hasBlender, !viaBlender.isEmpty {
            line += " \(formats(viaBlender)) files need Blender on this Mac."
        }
        return line
    }
}
