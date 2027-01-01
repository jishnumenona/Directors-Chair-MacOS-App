import Foundation
import simd

/// Everything the Stage screen shows, as plain values. The screen draws this and nothing else.
public struct StageScreenState: Equatable, Sendable {
    /// One model on the shelf.
    public struct ShelfItem: Identifiable, Equatable, Sendable {
        public var id: String
        public var name: String
        /// Its real size, "1.8 × 0.9 × 0.75 m".
        public var detail: String
        /// The small picture of it, when one has been drawn. `thumbStamp` changes when the picture does.
        public var thumb: URL?
        public var thumbStamp: Double
        public var isSelected: Bool
        /// True when its check has something to look at.
        public var needsLook: Bool

        public init(id: String, name: String, detail: String, thumb: URL? = nil, thumbStamp: Double = 0,
                    isSelected: Bool = false, needsLook: Bool = false) {
            self.id = id
            self.name = name
            self.detail = detail
            self.thumb = thumb
            self.thumbStamp = thumbStamp
            self.isSelected = isSelected
            self.needsLook = needsLook
        }
    }

    /// The model that is open, as the strip above the 3D view says it.
    public struct Selected: Equatable, Sendable {
        public var id: String
        public var name: String
        public var kind: StageKind
        /// Its real size, "1.8 × 0.9 × 0.75 m".
        public var says: String
        /// Where it came from, "desk.blend, through Blender".
        public var from: String?
        /// True when the file it came from is still there to update from.
        public var canUpdate: Bool

        public init(id: String, name: String, kind: StageKind, says: String, from: String? = nil, canUpdate: Bool = false) {
            self.id = id
            self.name = name
            self.kind = kind
            self.says = says
            self.from = from
            self.canUpdate = canUpdate
        }
    }

    /// One named part of the open model.
    public struct Part: Identifiable, Equatable, Sendable {
        /// Its place in the model's list of parts.
        public var id: Int
        public var name: String
        /// Its size and what it is made of, "1.8 × 0.9 × 0.05 m · Oak".
        public var detail: String
        /// Its colour as sRGB red, green and blue from 0 to 1, when it has one.
        public var swatch: SIMD3<Float>?
        public var isSelected: Bool

        public init(id: Int, name: String, detail: String, swatch: SIMD3<Float>? = nil, isSelected: Bool = false) {
            self.id = id
            self.name = name
            self.detail = detail
            self.swatch = swatch
            self.isSelected = isSelected
        }
    }

    /// One fact of the written model: "size" and "1.8 × 0.9 × 0.75 m".
    public struct Fact: Equatable, Sendable {
        public var label: String
        public var value: String

        public init(_ label: String, _ value: String) {
            self.label = label
            self.value = value
        }
    }

    /// How heavy the open model is to draw and to keep.
    public struct Weight: Equatable, Sendable {
        public var triangles: String
        public var drawCalls: String
        public var files: String
        /// The triangles as a share of the budget for its kind, 0 to 1.
        public var fraction: Double
        public var isOver: Bool
        /// "Starting budget for a prop: 20,000 triangles."
        public var note: String

        public init(triangles: String, drawCalls: String, files: String, fraction: Double, isOver: Bool, note: String) {
            self.triangles = triangles
            self.drawCalls = drawCalls
            self.files = files
            self.fraction = fraction
            self.isOver = isOver
            self.note = note
        }
    }

    /// False when no project folder is open (a project that has never been saved).
    public var hasProject = true
    /// False on a Mac that cannot draw the 3D view.
    public var canDraw = true
    /// The shelf's tab.
    public var kind: StageKind = .prop
    /// How many models of each kind the project has.
    public var counts: [StageKind: Int] = [:]
    /// The models of the shelf's tab.
    public var items: [ShelfItem] = []
    public var selected: Selected?
    public var look: StageLook = .clay
    public var view: StageCamera.View = .free
    /// The open model's parts. At most `mostParts` are listed.
    public var parts: [Part] = []
    /// How many parts are in the model but not in `parts`.
    public var partsNotListed = 0
    /// The written model: the facts of the whole thing, in order.
    public var facts: [Fact] = []
    public var check: [StageCheck.Line] = []
    public var weight: Weight?
    /// What is happening now, "Opening Desk…". The shelf and the view wait while it is set.
    public var busy: String?
    /// The last thing that went wrong, in plain words.
    public var problem: String?
    /// The last thing that was done, in plain words.
    public var notice: String?
    /// True when Blender is on this Mac, so .blend and .fbx files can be brought in.
    public var hasBlender = true
    /// File endings the Bring In panel offers, lower case.
    public var readable: [String] = []

    public static let mostParts = 300

    public init() {}

    public var selectedPart: Part? { parts.first { $0.isSelected } }
    public var isEmpty: Bool { counts.values.reduce(0, +) == 0 }
}

/// What a person can do on the Stage screen.
public struct StageScreenActions {
    public var showKind: (StageKind) -> Void = { _ in }
    public var select: (String) -> Void = { _ in }
    /// The index of a part, or nil for the whole model.
    public var selectPart: (Int?) -> Void = { _ in }
    public var setLook: (StageLook) -> Void = { _ in }
    public var setView: (StageCamera.View) -> Void = { _ in }
    /// Back to the whole model in the view.
    public var reframe: () -> Void = {}
    /// Opens the panel to choose model files.
    public var chooseFiles: () -> Void = {}
    /// Files dropped on the screen.
    public var bringIn: ([URL]) -> Void = { _ in }
    /// Does what a check line offers. The argument is the line's id.
    public var fix: (String) -> Void = { _ in }
    public var rename: (String, String) -> Void = { _, _ in }
    public var setKind: (String, StageKind) -> Void = { _, _ in }
    /// Reads the model again from the file it came from.
    public var updateFromFile: (String) -> Void = { _ in }
    /// Chooses another file to read the model from.
    public var chooseUpdateFile: (String) -> Void = { _ in }
    public var showInFinder: (String) -> Void = { _ in }
    /// Asks first, then takes the model out of the project.
    public var remove: (String) -> Void = { _ in }
    public var dismissProblem: () -> Void = {}

    public init() {}
}
