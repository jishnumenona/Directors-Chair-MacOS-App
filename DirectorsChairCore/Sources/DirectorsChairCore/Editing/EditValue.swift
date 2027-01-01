// DirectorsChairCore/Editing/EditValue.swift
//
// DC-0137 Editor: the JSON value every edit tool speaks. Tool arguments
// arrive from the MCP server as JSON, effect parameters are stored as JSON,
// and tool results go back as JSON — one small value type carries all three
// so the document, the agent surface and the Tools tab never disagree about
// what a parameter is.

import Foundation

public indirect enum EditValue: Codable, Equatable, Hashable, Sendable {
    case null
    case bool(Bool)
    case number(Double)
    case string(String)
    case array([EditValue])
    case object([String: EditValue])

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if container.decodeNil() { self = .null }
        else if let value = try? container.decode(Bool.self) { self = .bool(value) }
        else if let value = try? container.decode(Double.self) { self = .number(value) }
        else if let value = try? container.decode(String.self) { self = .string(value) }
        else if let value = try? container.decode([EditValue].self) { self = .array(value) }
        else if let value = try? container.decode([String: EditValue].self) { self = .object(value) }
        else {
            throw DecodingError.dataCorruptedError(in: container, debugDescription: "not a JSON value")
        }
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        switch self {
        case .null: try container.encodeNil()
        case .bool(let value): try container.encode(value)
        case .number(let value):
            // Whole numbers travel as integers so ids, counts and frames
            // read naturally in tool results.
            if value.isFinite, value == value.rounded(), abs(value) < 9_007_199_254_740_992 {
                try container.encode(Int64(value))
            } else {
                try container.encode(value)
            }
        case .string(let value): try container.encode(value)
        case .array(let value): try container.encode(value)
        case .object(let value): try container.encode(value)
        }
    }

    // MARK: Accessors

    public var doubleValue: Double? {
        switch self {
        case .number(let value): return value
        case .string(let value): return Double(value)
        case .bool(let value): return value ? 1 : 0
        default: return nil
        }
    }

    public var intValue: Int? { doubleValue.map { Int($0.rounded()) } }

    public var stringValue: String? {
        if case .string(let value) = self { return value }
        return nil
    }

    public var boolValue: Bool? {
        switch self {
        case .bool(let value): return value
        case .number(let value): return value != 0
        case .string(let value):
            switch value.lowercased() {
            case "true", "yes", "1": return true
            case "false", "no", "0": return false
            default: return nil
            }
        default: return nil
        }
    }

    public var arrayValue: [EditValue]? {
        if case .array(let value) = self { return value }
        return nil
    }

    public var objectValue: [String: EditValue]? {
        if case .object(let value) = self { return value }
        return nil
    }

    public var isNull: Bool { self == .null }

    public subscript(key: String) -> EditValue? {
        if case .object(let value) = self { return value[key] }
        return nil
    }

    // MARK: Data bridge

    public static func parse(_ data: Data) throws -> EditValue {
        try JSONDecoder().decode(EditValue.self, from: data)
    }

    public func data(pretty: Bool = false) -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = pretty ? [.sortedKeys, .prettyPrinted, .withoutEscapingSlashes]
                                          : [.sortedKeys, .withoutEscapingSlashes]
        return (try? encoder.encode(self)) ?? Data("null".utf8)
    }

    public func jsonString(pretty: Bool = false) -> String {
        String(decoding: data(pretty: pretty), as: UTF8.self)
    }
}

extension EditValue: ExpressibleByStringLiteral, ExpressibleByFloatLiteral, ExpressibleByIntegerLiteral,
                     ExpressibleByBooleanLiteral, ExpressibleByArrayLiteral, ExpressibleByDictionaryLiteral {
    public init(stringLiteral value: String) { self = .string(value) }
    public init(floatLiteral value: Double) { self = .number(value) }
    public init(integerLiteral value: Int) { self = .number(Double(value)) }
    public init(booleanLiteral value: Bool) { self = .bool(value) }
    public init(arrayLiteral elements: EditValue...) { self = .array(elements) }
    public init(dictionaryLiteral elements: (String, EditValue)...) {
        self = .object(Dictionary(elements, uniquingKeysWith: { _, last in last }))
    }
}

/// Reads typed tool arguments and fails with a message that tells the
/// caller (usually an agent) exactly what to send instead.
public struct EditArguments: Sendable {
    public let values: [String: EditValue]
    public let tool: String

    public init(_ value: EditValue?, tool: String) {
        self.values = value?.objectValue ?? [:]
        self.tool = tool
    }

    public func has(_ key: String) -> Bool {
        if let value = values[key] { return !value.isNull }
        return false
    }

    public func value(_ key: String) -> EditValue? {
        guard let value = values[key], !value.isNull else { return nil }
        return value
    }

    public func string(_ key: String) -> String? { value(key)?.stringValue }
    public func double(_ key: String) -> Double? { value(key)?.doubleValue }
    public func int(_ key: String) -> Int? { value(key)?.intValue }
    public func bool(_ key: String) -> Bool? { value(key)?.boolValue }

    public func requireString(_ key: String) throws -> String {
        guard let found = string(key), !found.isEmpty else {
            throw EditError.invalid("\(tool): \"\(key)\" is required and must be a string.")
        }
        return found
    }

    public func requireDouble(_ key: String) throws -> Double {
        guard let found = double(key), found.isFinite else {
            throw EditError.invalid("\(tool): \"\(key)\" is required and must be a number.")
        }
        return found
    }

    public func strings(_ key: String) -> [String] {
        if let list = value(key)?.arrayValue { return list.compactMap(\.stringValue) }
        if let single = string(key) { return [single] }
        return []
    }
}

/// Every refusal an edit tool can give. The message is written for the
/// agent: it says what was wrong and what would be accepted.
public enum EditError: Error, Equatable, LocalizedError, Sendable {
    case invalid(String)
    case notFound(String)
    case conflict(String)
    case unsupported(String)

    public var message: String {
        switch self {
        case .invalid(let text), .notFound(let text), .conflict(let text), .unsupported(let text):
            return text
        }
    }

    public var errorDescription: String? { message }
}
