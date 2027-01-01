// DirectorsChairViews/Sound/RecordTake/RecordTakeScreen.swift
//
// DC-0199: the "Record a take" screen. A voice is recorded straight into a
// dialogue line, seen as it is recorded, and then given its sound.
//
// The screen is drawn from plain values and holds nothing itself: no
// microphone, no player, no project. `state` is what changes when something
// is chosen or a take ends; `live` is what moves many times a second (the
// meter, the growing waveform, the clock, the playhead); `sound` is the
// sound being shaped; `actions` is everything that can be asked for.
//
// Only the parts that show `live` are drawn again when it changes. The
// others compare the state they were given and stand still, so they keep
// the first `actions` they were handed while that state is the same: the
// actions must mean the same thing each time (call into one object), not
// carry values that change.
//
// DC-0202: the takes are a list down the left, each listened to, approved
// or rejected where it stands; the line to say is written large over the
// waveforms while recording, and in one row over them while shaping.
//
// The space bar is not answered here: the app reads it before any view and
// hands it on. The other keys are answered here (RecordTakeKeys).

import DirectorsChairServices
import SwiftUI

public struct RecordTakeScreen: View {
    private let state: RecordTakeState
    private let live: RecordTakeLive
    @Binding private var sound: VoiceSound
    private let actions: RecordTakeActions

    public init(state: RecordTakeState, live: RecordTakeLive, sound: Binding<VoiceSound>, actions: RecordTakeActions) {
        self.state = state
        self.live = live
        self._sound = sound
        self.actions = actions
    }

    public var body: some View {
        let groups = RecordTakeFaces.groups(for: state)
        // The screen keeps to the room it is given, whatever is in it: it
        // is measured, laid out to that size, and cut to it. Nothing of it
        // can lie over the view it covers or the views beside it.
        GeometryReader { room in
            board(groups, width: room.size.width)
                .frame(width: room.size.width, height: room.size.height, alignment: .topLeading)
                .clipped()
        }
        .background(RTLook.board)
        .background {
            RTKeys(isOn: state.access == .allowed, canHearLineBefore: state.canHearLineBefore,
                   isBusy: groups.liveTake, actions: actions)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
        .environment(\.colorScheme, .dark)
        .accessibilityIdentifier("record-take-screen")
    }

    /// Everything on the screen, before it is held to the room it has, laid
    /// out for a room `width` wide. Not private, so a test can ask how much
    /// room it would take by itself.
    func board(_ groups: RecordTakeFaces.Groups, width: CGFloat) -> some View {
        VStack(spacing: 0) {
            RTHeader(state: state, actions: actions).equatable()
            RTStrip(state: state, actions: actions).equatable()
            if let problem = state.problem {
                RTMessage(text: problem, isProblem: true, dismiss: actions.dismissProblem)
            } else if let notice = state.notice {
                RTMessage(text: notice, isProblem: false, dismiss: nil)
            }
            HStack(alignment: .top, spacing: RecordTakeColumns.gap) {
                // The takes are always there. In a narrow window their column
                // narrows first, and then the middle does.
                RTTakes(state: state, live: live, actions: actions).equatable()
                    .frame(width: RecordTakeColumns.takesWidth(in: width), alignment: .topLeading)
                    .clipped()
                centre(groups, least: RecordTakeColumns.waveWidth(in: width))
                RTMeter(levelDB: live.levelDB, averageDB: live.averageDB, heldDB: live.heldDB, clipped: live.clipped,
                        showsTarget: groups.targetBox, peak: Self.peakFigure(state, live: live))
                    .equatable()
                    .padding(.bottom, 10)
                side(groups)
            }
            .padding(.top, 14)
            .padding(.horizontal, RecordTakeColumns.margin)
            .frame(maxHeight: .infinity)
            RTTransport(state: state, live: live, actions: actions)
        }
    }

    // MARK: The middle

    @ViewBuilder
    private func centre(_ groups: RecordTakeFaces.Groups, least: CGFloat) -> some View {
        let span = max(0.1, state.spanSeconds)
        VStack(spacing: 8) {
            if groups.needsAccess {
                RTAccess(access: state.access, actions: actions)
            } else if groups.prompter {
                // Recording: the line to say takes the room, and the take
                // grows in a lane of a fixed height under it.
                RTPrompter(state: state, actions: actions).equatable()
                RTRuler(span: span).equatable()
                if groups.guide, let guide = state.guide {
                    RTSmallLane(label: RTSmallLane.guideLabel(guide.label), wave: guide.wave, span: span,
                                height: RTSmallLane.guide)
                        .equatable()
                }
                RTBigLane(state: state, live: live, seek: actions.seek)
                    .frame(height: RTBigLane.whileRecording)
                    .padding(.bottom, 10)
            } else {
                // Shaping: the line in one row, and the take takes the room.
                RTLineRow(state: state, actions: actions).equatable()
                RTRuler(span: span).equatable()
                if groups.asRecorded, let take = state.take {
                    RTSmallLane(label: "AS RECORDED", wave: take.wave, span: span, amplitude: 0.5).equatable()
                }
                RTBigLane(state: state, live: live, seek: actions.seek)
                    .padding(.bottom, 10)
            }
        }
        .frame(minWidth: least, maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: The right-hand column

    private func side(_ groups: RecordTakeFaces.Groups) -> some View {
        HStack(spacing: 0) {
            Rectangle().fill(RTLook.line(0.07)).frame(width: 1)
            Group {
                if groups.rack {
                    RTRack(sound: sound, levelNote: state.levelNote,
                           holdingDownDB: (live.holdingDownDB * 2).rounded() / 2) { sound = $0 }
                        .equatable()
                } else {
                    RTHelp(state: state).equatable()
                }
            }
            .frame(width: RTRack.width, alignment: .topLeading)
            .padding(.leading, 14)
        }
        .padding(.leading, 4)
    }

    /// The figure under the meter: the loudest lately while sound is coming
    /// in; otherwise the loudest moment of the take as it will be used.
    static func peakFigure(_ state: RecordTakeState, live: RecordTakeLive) -> String {
        if live.heldDB > RecordTakeState.meterFloorDB { return RecordTakeWords.decibels(live.heldDB) }
        guard state.face == .shaping, let take = state.take else { return RecordTakeWords.decibels(-120) }
        if state.side == .withEffects, let shaped = state.shaped { return RecordTakeWords.decibels(shaped.peakDB) }
        return RecordTakeWords.decibels(take.peakDB)
    }
}
