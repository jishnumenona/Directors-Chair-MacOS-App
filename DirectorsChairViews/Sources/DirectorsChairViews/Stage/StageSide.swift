// DirectorsChairViews/Stage/StageSide.swift
//
// DC-0180: the right column of the Stage screen. The open model written
// out, the app's check of it, how heavy it is, and its named parts.
//
// The check and the weight come before the parts, so a model of three
// hundred parts never pushes them out of reach; the column scrolls whole.

import DirectorsChairServices
import SwiftUI

struct StageSide: View {
    let state: StageScreenState
    let actions: StageScreenActions

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                if let selected = state.selected {
                    section("Model") { written(selected) }
                    if !state.check.isEmpty {
                        section("Check") { check }
                    }
                    if let weight = state.weight {
                        section("Weight") { weightBlock(weight) }
                    }
                    if !state.parts.isEmpty {
                        section(state.parts.count + state.partsNotListed == 1 ? "Part" : "Parts") { parts }
                    }
                } else {
                    section("Model") {
                        Text(state.isEmpty ? "Nothing is in the project yet." : "Choose a model on the shelf.")
                            .font(.system(size: 12))
                            .foregroundColor(STLook.dim)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(STLook.panel)
    }

    private func section<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            STLook.cap(title)
            content()
        }
        .padding(.bottom, 18)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: The written model

    private func written(_ selected: StageScreenState.Selected) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            (Text(selected.kind.title.lowercased()).font(STLook.mono(11.5, weight: .semibold)).foregroundColor(STLook.text)
                + Text(" " + selected.name).font(STLook.mono(11.5)).foregroundColor(STLook.mid))
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)
            Grid(alignment: .topLeading, horizontalSpacing: 12, verticalSpacing: 3) {
                ForEach(Array(state.facts.enumerated()), id: \.offset) { _, fact in
                    GridRow {
                        Text(fact.label)
                            .foregroundColor(STLook.dim)
                            .lineLimit(1)
                            .fixedSize()
                            .gridColumnAlignment(.leading)
                        Text(fact.value)
                            .foregroundColor(STLook.soft)
                            .lineLimit(3)
                            .truncationMode(.middle)
                            .fixedSize(horizontal: false, vertical: true)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .help(fact.value)
                    }
                }
            }
            .font(STLook.mono(11.5))
            .padding(.leading, 12)
        }
        .textSelection(.enabled)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("stage-written-model")
    }

    // MARK: Check

    private var check: some View {
        VStack(alignment: .leading, spacing: 7) {
            ForEach(state.check) { line in
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(line.isGood ? "✓" : "!")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundColor(line.isGood ? STLook.good : STLook.amber)
                        .frame(width: 12)
                        .accessibilityLabel(line.isGood ? "Good" : "To look at")
                    VStack(alignment: .leading, spacing: 5) {
                        Text(line.text)
                            .font(.system(size: 12))
                            .foregroundColor(line.isGood ? STLook.soft : STLook.bright)
                            .fixedSize(horizontal: false, vertical: true)
                        if line.fix != nil, let title = line.fixTitle {
                            Button(title) { actions.fix(line.id) }
                                .buttonStyle(STSmallButton())
                                .accessibilityIdentifier("stage-fix-\(line.id)")
                        }
                    }
                }
            }
        }
    }

    // MARK: Weight

    private func weightBlock(_ weight: StageScreenState.Weight) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .top, spacing: 16) {
                number(weight.triangles, "triangles")
                number(weight.drawCalls, "draw calls")
                if !weight.files.isEmpty { number(weight.files, "on disk") }
            }
            GeometryReader { room in
                ZStack(alignment: .leading) {
                    Capsule().fill(STLook.well)
                    Capsule()
                        .fill(weight.isOver ? STLook.amber : STLook.good)
                        .frame(width: max(3, room.size.width * min(max(weight.fraction, 0), 1)))
                }
            }
            .frame(height: 6)
            .overlay(Capsule().stroke(STLook.line(0.12), lineWidth: 1))
            .accessibilityLabel(weight.isOver ? "Over the budget" : "\(Int((weight.fraction * 100).rounded())) percent of the budget")
            Text(weight.note)
                .font(.system(size: 11))
                .foregroundColor(STLook.dim)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func number(_ value: String, _ label: String) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(value)
                .font(.system(size: 15, weight: .semibold))
                .monospacedDigit()
                .foregroundColor(STLook.text)
            Text(label)
                .font(.system(size: 11))
                .foregroundColor(STLook.dim)
        }
        .lineLimit(1)
        .fixedSize()
        .accessibilityElement(children: .combine)
    }

    // MARK: Parts

    private var parts: some View {
        LazyVStack(alignment: .leading, spacing: 1) {
            ForEach(state.parts) { part in
                Button { actions.selectPart(part.isSelected ? nil : part.id) } label: {
                    HStack(spacing: 8) {
                        RoundedRectangle(cornerRadius: 2)
                            .fill(part.swatch.map { Color(red: Double($0.x), green: Double($0.y), blue: Double($0.z)) } ?? STLook.dim)
                            .frame(width: 8, height: 8)
                            .overlay(RoundedRectangle(cornerRadius: 2).stroke(STLook.line(0.18), lineWidth: 0.5))
                        Text(part.name)
                            .font(.system(size: 12, weight: .medium))
                            .foregroundColor(part.isSelected ? STLook.accent : STLook.bright)
                            .lineLimit(1)
                            .truncationMode(.tail)
                        Spacer(minLength: 4)
                        Text(part.detail)
                            .font(.system(size: 10.5))
                            .monospacedDigit()
                            .foregroundColor(STLook.dim)
                            .lineLimit(1)
                            .truncationMode(.tail)
                    }
                    .padding(.horizontal, 6)
                    .padding(.vertical, 5)
                    .background(RoundedRectangle(cornerRadius: 6).fill(part.isSelected ? STLook.accentSoft : Color.clear))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help(part.detail.isEmpty ? part.name : "\(part.name) · \(part.detail)")
                .accessibilityAddTraits(part.isSelected ? .isSelected : [])
                .accessibilityIdentifier("stage-part-\(part.id)")
            }
            if state.partsNotListed > 0 {
                Text("and \(StageWords.count(state.partsNotListed)) more part\(state.partsNotListed == 1 ? "" : "s")")
                    .font(.system(size: 11))
                    .foregroundColor(STLook.dim)
                    .padding(.horizontal, 6)
                    .padding(.top, 5)
            }
        }
        .padding(.horizontal, -6)
    }
}

/// A small outlined button, as under a check line.
struct STSmallButton: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 11.5, weight: .medium))
            .foregroundColor(STLook.text)
            .lineLimit(1)
            .padding(.horizontal, 9)
            .padding(.vertical, 4)
            .overlay(RoundedRectangle(cornerRadius: 6).stroke(STLook.line(0.2), lineWidth: 1))
            .contentShape(RoundedRectangle(cornerRadius: 6))
            .opacity(isEnabled ? (configuration.isPressed ? 0.7 : 1) : 0.4)
    }
}
