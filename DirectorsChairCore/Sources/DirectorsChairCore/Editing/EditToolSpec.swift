// DirectorsChairCore/Editing/EditToolSpec.swift
//
// DC-0137 Editor: one description of a tool, used three ways. The Tools tab
// renders it for people, the MCP server turns it into a JSON-Schema tool
// definition for the agent, and the engine validates arguments against it.
// A plug-in's manifest decodes into the same type, so an installed effect is
// agent-controllable the moment it appears.

import Foundation

public enum EditParamType: String, Codable, Sendable {
    case number, integer, string, boolean, choice, color, seconds, list, object
}

public struct EditParamSpec: Codable, Equatable, Sendable {
    public var name: String
    public var type: EditParamType
    public var summary: String
    public var required: Bool
    public var defaultValue: EditValue?
    public var min: Double?
    public var max: Double?
    public var options: [String]
    public var unit: String

    public init(_ name: String, _ type: EditParamType, _ summary: String, required: Bool = false,
                default defaultValue: EditValue? = nil, min: Double? = nil, max: Double? = nil,
                options: [String] = [], unit: String = "") {
        self.name = name
        self.type = type
        self.summary = summary
        self.required = required
        self.defaultValue = defaultValue
        self.min = min
        self.max = max
        self.options = options
        self.unit = unit
    }

    /// JSON Schema for one argument.
    public var schema: EditValue {
        var out: [String: EditValue] = [:]
        var text = summary
        if !unit.isEmpty { text += " (\(unit))" }
        switch type {
        case .number, .seconds:
            out["type"] = "number"
            if type == .seconds { text += " Seconds." }
        case .integer: out["type"] = "integer"
        case .string: out["type"] = "string"
        case .color:
            out["type"] = "string"
            text += " Hex colour such as #FFAA00."
        case .boolean: out["type"] = "boolean"
        case .choice:
            out["type"] = "string"
            out["enum"] = .array(options.map { .string($0) })
        case .list: out["type"] = "array"
        case .object: out["type"] = "object"
        }
        if let min { out["minimum"] = .number(min) }
        if let max { out["maximum"] = .number(max) }
        if let defaultValue { out["default"] = defaultValue }
        out["description"] = .string(text)
        return .object(out)
    }
}

public enum EditToolKind: String, Codable, Sendable {
    /// Something the agent calls: an edit, a query, a render.
    case operation
    /// A picture or sound effect placed on a clip's effect stack.
    case effect
    /// What happens across a cut.
    case transition
    /// A look, LUT or preset — data applied through an effect.
    case preset
}

public enum EditToolOrigin: String, Codable, Sendable {
    case builtIn, downloadable, thirdParty
}

public struct EditToolSpec: Codable, Equatable, Identifiable, Sendable {
    public var id: String
    public var kind: EditToolKind
    public var category: String
    public var title: String
    public var summary: String
    public var params: [EditParamSpec]
    /// SF Symbol shown in the Tools tab.
    public var symbol: String
    public var readOnly: Bool
    public var origin: EditToolOrigin
    /// The plug-in package it came from, when not built in.
    public var pack: String

    public init(id: String, kind: EditToolKind = .operation, category: String, title: String, summary: String,
                params: [EditParamSpec] = [], symbol: String = "wand.and.stars", readOnly: Bool = false,
                origin: EditToolOrigin = .builtIn, pack: String = "") {
        self.id = id
        self.kind = kind
        self.category = category
        self.title = title
        self.summary = summary
        self.params = params
        self.symbol = symbol
        self.readOnly = readOnly
        self.origin = origin
        self.pack = pack
    }

    /// JSON Schema for the tool's arguments (MCP `inputSchema`).
    public var inputSchema: EditValue {
        var properties: [String: EditValue] = [:]
        for param in params { properties[param.name] = param.schema }
        var schema: [String: EditValue] = ["type": "object", "properties": .object(properties)]
        let required = params.filter(\.required).map { EditValue.string($0.name) }
        if !required.isEmpty { schema["required"] = .array(required) }
        return .object(schema)
    }

    /// Default parameter values, for a new effect instance.
    public var defaults: [String: EditValue] {
        var out: [String: EditValue] = [:]
        for param in params { if let value = param.defaultValue { out[param.name] = value } }
        return out
    }

    /// Checks numbers against their ranges and choices against their lists.
    public func validate(_ values: [String: EditValue]) throws {
        for (name, value) in values {
            guard let param = params.first(where: { $0.name == name }) else {
                let known = params.map(\.name).joined(separator: ", ")
                throw EditError.invalid("\(id) has no parameter \"\(name)\". Parameters: \(known).")
            }
            switch param.type {
            case .number, .integer, .seconds:
                guard let number = value.doubleValue, number.isFinite else {
                    throw EditError.invalid("\(id).\(name) must be a number.")
                }
                if let min = param.min, number < min {
                    throw EditError.invalid("\(id).\(name) is \(number); the minimum is \(min).")
                }
                if let max = param.max, number > max {
                    throw EditError.invalid("\(id).\(name) is \(number); the maximum is \(max).")
                }
            case .choice:
                guard let text = value.stringValue, param.options.contains(text) else {
                    throw EditError.invalid("\(id).\(name) must be one of: \(param.options.joined(separator: ", ")).")
                }
            case .boolean:
                guard value.boolValue != nil else { throw EditError.invalid("\(id).\(name) must be true or false.") }
            case .string, .color:
                guard value.stringValue != nil else { throw EditError.invalid("\(id).\(name) must be text.") }
            case .list, .object:
                break
            }
        }
    }
}

public extension EditParamSpec {
    static func clip(_ summary: String = "The clip's id.") -> EditParamSpec {
        EditParamSpec("clipId", .string, summary, required: true)
    }
}
