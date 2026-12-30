// DirectorsChairViews/Sources/DirectorsChairViews/Timeline/TrackResizeHandle.swift
//
// The drag strip in the gap under a timeline track (DC-0189): drag to make
// the track taller or shorter, double-click to put it back.

import SwiftUI
import AppKit

/// Drag strip under one track of the timeline's lower canvas. The height it
/// reports is the height of one row of the track; a track with several rows
/// (overlapping blocks) shares the drag between them, so the track's bottom
/// edge follows the pointer.
struct TrackResizeHandle: View {
    let track: String
    let rowHeight: CGFloat
    let rows: Int
    let onChanged: (CGFloat) -> Void
    let onReset: () -> Void

    @State private var dragStartHeight: CGFloat?
    @State private var isHovering = false

    private var isActive: Bool { isHovering || dragStartHeight != nil }

    var body: some View {
        Rectangle()
            .fill(Color.clear)
            .overlay(alignment: .leading) {
                // Grip pill, centred in the row-label column
                RoundedRectangle(cornerRadius: 1.5)
                    .fill(Color.white.opacity(isActive ? 0.6 : 0.22))
                    .frame(width: 36, height: 3)
                    .padding(.leading, (TimelineLayoutConstants.rowLabelWidth - 36) / 2)
            }
            .overlay {
                // A hairline across the track's edge while it is being aimed at or dragged
                if isActive {
                    Rectangle().fill(Color.white.opacity(0.18)).frame(height: 1)
                }
            }
            .contentShape(Rectangle())
            .onHover { hovering in
                isHovering = hovering
                if hovering {
                    NSCursor.resizeUpDown.set()
                } else if dragStartHeight == nil {
                    NSCursor.arrow.set()
                }
            }
            .gesture(
                DragGesture(minimumDistance: 1, coordinateSpace: .global)
                    .onChanged { value in
                        if dragStartHeight == nil { dragStartHeight = rowHeight }
                        let base = dragStartHeight ?? rowHeight
                        onChanged(Self.rowHeight(from: base, dragged: value.translation.height, rows: rows))
                    }
                    .onEnded { _ in
                        dragStartHeight = nil
                        if !isHovering { NSCursor.arrow.set() }
                    }
            )
            .onTapGesture(count: 2) { onReset() }
            .help("Drag to resize the \(track) track (double-click to reset)")
            .accessibilityElement()
            .accessibilityIdentifier("timeline-track-resize-\(track)")
            .accessibilityLabel("Resize \(track) track")
            .accessibilityValue("\(Int(rowHeight)) points")
    }

    /// The row height after the track's bottom edge has been dragged by `dragged` points
    static func rowHeight(from base: CGFloat, dragged: CGFloat, rows: Int) -> CGFloat {
        TimelineTrackHeights.clamped(base + dragged / CGFloat(max(1, rows)))
    }
}
