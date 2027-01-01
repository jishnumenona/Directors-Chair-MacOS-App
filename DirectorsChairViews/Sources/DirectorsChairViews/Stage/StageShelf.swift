// DirectorsChairViews/Stage/StageShelf.swift
//
// DC-0180: the left column of the Stage screen. The film's sets, props and
// figures, one kind at a time, and the way to bring another one in.

import AppKit
import DirectorsChairServices
import SwiftUI

struct StageShelf: View {
    let state: StageScreenState
    let actions: StageScreenActions
    /// Asks for a new name for this model.
    let rename: (StageScreenState.ShelfItem) -> Void
    /// Asks whether this model should go.
    let remove: (StageScreenState.ShelfItem) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            tabs
                .padding(.horizontal, 10)
                .padding(.top, 12)
                .padding(.bottom, 12)
            ScrollView {
                VStack(alignment: .leading, spacing: 2) {
                    STLook.cap(state.kind.plural)
                        .padding(.horizontal, 6)
                        .padding(.bottom, 4)
                    if state.items.isEmpty {
                        Text("No \(state.kind.plural.lowercased()) yet.")
                            .font(.system(size: 12))
                            .foregroundColor(STLook.dim)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 5)
                    }
                    ForEach(state.items) { item in
                        row(item)
                    }
                    bringIn
                        .padding(.top, 8)
                    Text(StageLayout.opensLine(readable: state.readable, hasBlender: state.hasBlender))
                        .font(.system(size: 10.5))
                        .foregroundColor(STLook.dim)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.horizontal, 6)
                        .padding(.top, 7)
                }
                .padding(.horizontal, 10)
                .padding(.bottom, 12)
            }
        }
        .frame(maxHeight: .infinity, alignment: .top)
        .background(STLook.panel)
    }

    // MARK: Sets | Props | Figures

    private var tabs: some View {
        HStack(spacing: 2) {
            ForEach(StageKind.allCases, id: \.self) { kind in
                let on = kind == state.kind
                let count = state.counts[kind] ?? 0
                Button { actions.showKind(kind) } label: {
                    HStack(spacing: 5) {
                        Text(kind.plural)
                            .font(.system(size: 11.5, weight: on ? .semibold : .regular))
                            .foregroundColor(on ? STLook.text : STLook.soft)
                        if count > 0 {
                            Text("\(count)")
                                .font(.system(size: 10.5))
                                .monospacedDigit()
                                .foregroundColor(STLook.dim)
                        }
                    }
                    .lineLimit(1)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 5)
                    .background(RoundedRectangle(cornerRadius: 6).fill(on ? STLook.raised : Color.clear))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(count == 1 ? "\(kind.plural), 1 model" : "\(kind.plural), \(count) models")
                .accessibilityAddTraits(on ? .isSelected : [])
                .accessibilityIdentifier("stage-shelf-tab-\(kind.rawValue)")
            }
        }
        .padding(2)
        .background(RoundedRectangle(cornerRadius: 8).fill(STLook.well))
        .overlay(RoundedRectangle(cornerRadius: 8).stroke(STLook.line(0.12), lineWidth: 1))
    }

    // MARK: One model

    private func row(_ item: StageScreenState.ShelfItem) -> some View {
        Button { actions.select(item.id) } label: {
            HStack(spacing: 9) {
                StageThumb(url: item.thumb, stamp: item.thumbStamp)
                VStack(alignment: .leading, spacing: 1) {
                    Text(item.name)
                        .font(.system(size: 12.5, weight: .medium))
                        .foregroundColor(item.isSelected ? STLook.accent : STLook.bright)
                        .lineLimit(1)
                        .truncationMode(.tail)
                    if !item.detail.isEmpty {
                        Text(item.detail)
                            .font(.system(size: 10.5))
                            .monospacedDigit()
                            .foregroundColor(STLook.dim)
                            .lineLimit(1)
                    }
                }
                Spacer(minLength: 0)
                if item.needsLook {
                    Circle()
                        .fill(STLook.amber)
                        .frame(width: 7, height: 7)
                        .help("Its check has something to look at")
                        .accessibilityLabel("Has something to look at")
                }
            }
            .padding(.horizontal, 6)
            .padding(.vertical, 5)
            .background(RoundedRectangle(cornerRadius: 6).fill(item.isSelected ? STLook.accentSoft : Color.clear))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(item.isSelected ? .isSelected : [])
        .accessibilityIdentifier("stage-item-\(item.id)")
        .contextMenu {
            Button("Rename…") { rename(item) }
            Divider()
            ForEach(StageKind.allCases.filter { $0 != state.kind }, id: \.self) { kind in
                Button("Make It a \(kind.title)") { actions.setKind(item.id, kind) }
            }
            Divider()
            if item.isSelected, state.selected?.canUpdate == true {
                Button("Update from File") { actions.updateFromFile(item.id) }
            } else {
                Button("Choose Its File Again…") { actions.chooseUpdateFile(item.id) }
            }
            Button("Show in Finder") { actions.showInFinder(item.id) }
            Divider()
            Button("Remove…", role: .destructive) { remove(item) }
        }
    }

    // MARK: Bring in a model

    private var bringIn: some View {
        Button { actions.chooseFiles() } label: {
            HStack(spacing: 8) {
                Text("+")
                    .font(.system(size: 14))
                    .foregroundColor(STLook.dim)
                    .frame(width: 12)
                Text("Bring in a model")
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundColor(STLook.mid)
                Spacer(minLength: 4)
                Text("or drop a file")
                    .font(.system(size: 11))
                    .foregroundColor(STLook.dim)
            }
            .lineLimit(1)
            .padding(.horizontal, 8)
            .padding(.vertical, 7)
            .overlay(RoundedRectangle(cornerRadius: 6)
                .stroke(STLook.line(0.2), style: StrokeStyle(lineWidth: 1, dash: [4, 3])))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!state.hasProject)
        .accessibilityIdentifier("stage-bring-in")
    }
}

/// The small picture of a model on the shelf. It is read again when its stamp changes.
struct StageThumb: View {
    let url: URL?
    let stamp: Double
    @State private var image: NSImage?

    private struct Key: Equatable {
        var url: URL?
        var stamp: Double
    }

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 5).fill(STLook.well)
            if let image {
                Image(nsImage: image)
                    .resizable()
                    .interpolation(.high)
                    .aspectRatio(contentMode: .fill)
            } else {
                Image(systemName: "cube")
                    .font(.system(size: 13, weight: .light))
                    .foregroundColor(STLook.dim)
            }
        }
        .frame(width: 44, height: 33)
        .clipShape(RoundedRectangle(cornerRadius: 5))
        .overlay(RoundedRectangle(cornerRadius: 5).stroke(STLook.line(0.1), lineWidth: 1))
        .accessibilityHidden(true)
        .task(id: Key(url: url, stamp: stamp)) {
            guard let url else {
                image = nil
                return
            }
            let read = await Task.detached(priority: .utility) { NSImage(contentsOf: url) }.value
            image = read
        }
    }
}
