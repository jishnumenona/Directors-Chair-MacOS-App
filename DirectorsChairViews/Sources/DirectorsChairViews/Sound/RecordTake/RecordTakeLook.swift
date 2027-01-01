// DirectorsChairViews/Sound/RecordTake/RecordTakeLook.swift
//
// DC-0199: the colours, type and small controls of the "Record a take"
// screen, taken from the approved drawings (reports/Recording interface
// design 2026-12-30, and the second drawing of 2026-12-31 for the takes
// and the line to say). The app's Sound section keeps its own look in the
// app target; the few values shared with it are repeated here.

import DirectorsChairServices
import SwiftUI

enum RTLook {
    static let board = Color(hex: "#121212")
    static let title = Color(hex: "#1a1a1a")
    static let strip = Color(hex: "#171717")
    static let transport = Color(hex: "#141414")
    static let lane = Color(hex: "#161616")
    static let card = Color(hex: "#181818")
    static let well = Color(hex: "#0e0e0e")
    static let menu = Color(hex: "#232323")
    static let menuOpen = Color(hex: "#2c2c2c")
    static let pop = Color(hex: "#262626")
    /// The bed the line to say is written on.
    static let prompter = Color(hex: "#151515")

    static let text = Color(hex: "#f2f2f2")
    static let bright = Color(hex: "#e6e6e6")
    static let light = Color(hex: "#d6d6d6")
    static let mid = Color(hex: "#b4b4b4")
    static let soft = Color(hex: "#9a9a9a")
    static let cap = Color(hex: "#8f8f8f")
    static let dim = Color(hex: "#7d7d7d")
    static let faint = Color(hex: "#6f6f6f")
    /// The line to say: the brightest thing on the screen.
    static let words = Color(hex: "#f6f6f6")

    static let accent = Color(hex: "#2dd4bf")
    static let onAccent = Color(hex: "#06231f")
    static let accentDim = Color(hex: "#249e90")
    static let chosenCard = Color(hex: "#14211f")
    static let red = Color(hex: "#ff453a")
    static let redText = Color(hex: "#ff6b61")
    static let redWave = Color(hex: "#ff5a4f")
    static let liveCard = Color(hex: "#241514")
    static let amber = Color(hex: "#e8b339")
    static let blue = Color(hex: "#5fb4e6")
    static let guideWave = Color(hex: "#6a6a6a")
    static let cardWave = Color(hex: "#8a8a8a")
    /// The plate after a take's name: what kind the film's take is, and a rejected one.
    static let plate = Color(hex: "#2a2a2a")
    static let rejectedPlate = Color(hex: "#3a1f1d")
    static let rejectText = Color(hex: "#ff8c84")

    static func line(_ opacity: Double) -> Color { Color.white.opacity(opacity) }

    static func mono(_ size: CGFloat, weight: Font.Weight = .semibold) -> Font {
        .system(size: size, weight: weight, design: .monospaced)
    }

    static func serif(_ size: CGFloat) -> Font { .system(size: size, design: .serif) }

    /// A small spaced-out label, as over each group.
    static func cap(_ text: String, size: CGFloat = 9, color: Color = RTLook.cap) -> some View {
        Text(text)
            .font(.system(size: size, weight: .semibold))
            .tracking(1.3)
            .foregroundColor(color)
            .lineLimit(1)
    }

    /// A sentence written in Markdown, its **bold** parts in the bright colour.
    static func rich(_ markdown: String, bold: Color = RTLook.text) -> AttributedString {
        let options = AttributedString.MarkdownParsingOptions(interpretedSyntax: .inlineOnlyPreservingWhitespace)
        guard var text = try? AttributedString(markdown: markdown, options: options) else { return AttributedString(markdown) }
        for run in text.runs where run.inlinePresentationIntent?.contains(.stronglyEmphasized) == true {
            text[run.range].foregroundColor = bold
        }
        return text
    }
}

// MARK: - Buttons

/// The outlined and the solid button of the title bar and the lanes.
struct RTButtonStyle: ButtonStyle {
    enum Kind { case outline, solid, bare }
    var kind: Kind = .outline
    var horizontal: CGFloat = 12
    var vertical: CGFloat = 6
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        let shape = RoundedRectangle(cornerRadius: 8)
        return configuration.label
            .font(.system(size: 12, weight: kind == .solid ? .semibold : .medium))
            .lineLimit(1)
            .fixedSize()
            .padding(.horizontal, kind == .bare ? 0 : horizontal)
            .padding(.vertical, vertical)
            .foregroundColor(kind == .solid ? RTLook.board : kind == .bare ? RTLook.mid : RTLook.text)
            .background(shape.fill(kind == .solid ? RTLook.text : Color.clear))
            .overlay(shape.stroke(RTLook.line(kind == .outline ? 0.18 : 0), lineWidth: 1))
            .contentShape(shape)
            .opacity(isEnabled ? (configuration.isPressed ? 0.7 : 1) : 0.4)
    }
}

/// A square switch of the toolbar: lit when on.
struct RTSwitch<Label: View>: View {
    let isOn: Bool
    let help: String
    let identifier: String
    let action: () -> Void
    @ViewBuilder let label: Label
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        Button(action: action) {
            label
                .frame(width: 34, height: 30)
                .foregroundColor(isOn ? RTLook.onAccent : RTLook.light)
                .background(RoundedRectangle(cornerRadius: 7).fill(isOn ? RTLook.accent : Color.clear))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .opacity(isEnabled ? 1 : 0.35)
        .help(help)
        .accessibilityLabel(help)
        .accessibilityAddTraits(isOn ? .isSelected : [])
        .accessibilityIdentifier(identifier)
    }
}

/// A chosen-one-of-several control, as "As recorded | With effects".
struct RTSegments: View {
    struct Choice: Identifiable, Equatable {
        var id: String
        var title: String
        var isEnabled = true
        var help = ""
    }
    let choices: [Choice]
    let chosen: String
    let identifier: String
    let choose: (String) -> Void

    var body: some View {
        HStack(spacing: 2) {
            ForEach(choices) { choice in
                let on = choice.id == chosen
                Button { choose(choice.id) } label: {
                    Text(choice.title)
                        .font(.system(size: 12, weight: on ? .semibold : .medium))
                        .lineLimit(1)
                        .fixedSize()
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .foregroundColor(on ? RTLook.board : RTLook.mid)
                        .background(RoundedRectangle(cornerRadius: 6).fill(on ? RTLook.text : Color.clear))
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(!choice.isEnabled)
                .opacity(choice.isEnabled ? 1 : 0.4)
                .help(choice.help)
                .accessibilityAddTraits(on ? .isSelected : [])
                .accessibilityIdentifier("\(identifier)-\(choice.id)")
            }
        }
        .padding(3)
        .background(RoundedRectangle(cornerRadius: 9).fill(RTLook.well))
        .overlay(RoundedRectangle(cornerRadius: 9).stroke(RTLook.line(0.1), lineWidth: 1))
    }
}

// MARK: - A menu that opens as a dark list

struct RTMenuRow: Identifiable, Equatable {
    var id: String
    var title: String
    var detail = ""
}

/// A menu drawn as in the design: a dark button that opens a list of rows,
/// each a name with a smaller line under it, the chosen one ticked.
struct RTPopMenu: View {
    let title: String
    var symbol: String?
    var heading = ""
    let rows: [RTMenuRow]
    let chosen: String?
    var footer: RTMenuRow?
    /// The small form used inside a sound's stage.
    var compact = false
    var listWidth: CGFloat = 258
    var help = ""
    let identifier: String
    let choose: (String) -> Void

    @State private var isOpen = false

    var body: some View {
        Button { isOpen.toggle() } label: {
            HStack(spacing: 7) {
                if let symbol {
                    Image(systemName: symbol).font(.system(size: 12, weight: .regular))
                }
                Text(title).lineLimit(1).truncationMode(.tail)
                Text("▾").foregroundColor(RTLook.soft).fixedSize()
            }
            .font(.system(size: compact ? 11 : 12, weight: .medium))
            .foregroundColor(RTLook.bright)
            .padding(.horizontal, compact ? 8 : 10)
            .frame(height: compact ? 24 : 30)
            .background(RoundedRectangle(cornerRadius: 7).fill(isOpen ? RTLook.menuOpen : RTLook.menu))
            .overlay(RoundedRectangle(cornerRadius: 7).stroke(isOpen ? RTLook.accent : Color.clear, lineWidth: 1.5))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(help)
        .accessibilityIdentifier(identifier)
        .popover(isPresented: $isOpen, arrowEdge: .bottom) { list }
    }

    private var list: some View {
        VStack(alignment: .leading, spacing: 0) {
            if !heading.isEmpty {
                RTLook.cap(heading).padding(.init(top: 6, leading: 10, bottom: 4, trailing: 10))
            }
            ForEach(rows) { row in
                Button {
                    isOpen = false
                    choose(row.id)
                } label: {
                    RTMenuLine(row: row, isChosen: row.id == chosen, isNote: false)
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("\(identifier)-row-\(row.id)")
            }
            if let footer {
                Rectangle().fill(RTLook.line(0.1)).frame(height: 1).padding(.horizontal, 4).padding(.vertical, 5)
                RTMenuLine(row: footer, isChosen: false, isNote: true)
            }
        }
        .padding(6)
        .frame(width: listWidth, alignment: .leading)
        .background(RTLook.pop)
        .environment(\.colorScheme, .dark)
    }
}

private struct RTMenuLine: View {
    let row: RTMenuRow
    let isChosen: Bool
    let isNote: Bool
    @State private var isOver = false

    var body: some View {
        HStack(alignment: .center, spacing: 10) {
            Text(isChosen ? "✓" : "")
                .font(.system(size: 12, weight: .semibold))
                .foregroundColor(RTLook.accent)
                .frame(width: 12)
            VStack(alignment: .leading, spacing: 1) {
                Text(row.title).font(.system(size: 12)).foregroundColor(isNote ? RTLook.soft : RTLook.bright)
                if !row.detail.isEmpty {
                    Text(row.detail).font(.system(size: 10)).foregroundColor(RTLook.soft)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .background(RoundedRectangle(cornerRadius: 6)
            .fill(isChosen ? RTLook.accent.opacity(0.16) : isOver && !isNote ? RTLook.line(0.06) : Color.clear))
        .contentShape(Rectangle())
        .onHover { isOver = $0 }
    }
}

// MARK: - A group of the toolbar

/// One group of the toolbar: its controls over its small label, and a
/// hairline on one side.
struct RTGroup<Content: View>: View {
    let caption: String
    var lineOnLeft = false
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 4) { content }
            RTLook.cap(caption).padding(.leading, 2)
        }
        .padding(.horizontal, 14)
        .frame(maxHeight: .infinity)
        .overlay(alignment: lineOnLeft ? .leading : .trailing) {
            Rectangle().fill(RTLook.line(0.07)).frame(width: 1)
        }
    }
}
