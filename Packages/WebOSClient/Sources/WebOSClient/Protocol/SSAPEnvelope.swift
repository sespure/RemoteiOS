// Copyright (c) 2026 RemoteiOS Contributors
// SPDX-License-Identifier: AGPL-3.0-or-later

import Foundation

/// Lightweight `Sendable` JSON value tree for SSAP payloads.
public enum JSONValue: Codable, Sendable, Equatable {
    case string(String)
    case int(Int)
    case double(Double)
    case bool(Bool)
    case object([String: JSONValue])
    case array([JSONValue])
    case null

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if container.decodeNil() {
            self = .null
        } else if let bool = try? container.decode(Bool.self) {
            self = .bool(bool)
        } else if let int = try? container.decode(Int.self) {
            self = .int(int)
        } else if let double = try? container.decode(Double.self) {
            self = .double(double)
        } else if let string = try? container.decode(String.self) {
            self = .string(string)
        } else if let array = try? container.decode([JSONValue].self) {
            self = .array(array)
        } else if let object = try? container.decode([String: JSONValue].self) {
            self = .object(object)
        } else {
            throw DecodingError.dataCorruptedError(
                in: container,
                debugDescription: "Unsupported JSON value"
            )
        }
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        switch self {
        case .string(let v): try container.encode(v)
        case .int(let v): try container.encode(v)
        case .double(let v): try container.encode(v)
        case .bool(let v): try container.encode(v)
        case .object(let v): try container.encode(v)
        case .array(let v): try container.encode(v)
        case .null: try container.encodeNil()
        }
    }

    public var stringValue: String? {
        if case .string(let value) = self { return value }
        return nil
    }

    public var intValue: Int? {
        switch self {
        case .int(let value): return value
        case .double(let value): return Int(value)
        default: return nil
        }
    }

    public var boolValue: Bool? {
        if case .bool(let value) = self { return value }
        return nil
    }

    public var objectValue: [String: JSONValue]? {
        if case .object(let value) = self { return value }
        return nil
    }

    public var arrayValue: [JSONValue]? {
        if case .array(let value) = self { return value }
        return nil
    }
}

/// SSAP message direction / kind.
public enum SSAPMessageType: String, Codable, Sendable, Equatable {
    case register
    case registered
    case request
    case subscribe
    case unsubscribe
    case response
    case error
}

/// Wire-level SSAP JSON frame exchanged with LG webOS TVs.
public struct SSAPEnvelope: Codable, Sendable, Equatable {
    public let id: String?
    public let type: SSAPMessageType
    public let uri: String?
    public let error: String?
    public let payload: [String: JSONValue]?

    public init(
        id: String? = nil,
        type: SSAPMessageType,
        uri: String? = nil,
        error: String? = nil,
        payload: [String: JSONValue]? = nil
    ) {
        self.id = id
        self.type = type
        self.uri = uri
        self.error = error
        self.payload = payload
    }

    /// Parses a leading numeric error code from webOS error strings such as `"403 Error: ..."`.
    public var parsedErrorCode: Int? {
        guard let error else { return nil }
        let digits = error.prefix { $0.isNumber }
        return digits.isEmpty ? nil : Int(digits)
    }
}

/// Strict encoder/decoder for SSAP JSON text frames.
public enum SSAPCodec {
    public static func encode(_ envelope: SSAPEnvelope) throws -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        do {
            let data = try encoder.encode(envelope)
            guard let text = String(data: data, encoding: .utf8) else {
                throw WebOSError.malformedMessage("Failed to encode UTF-8 SSAP frame")
            }
            return text
        } catch let error as WebOSError {
            throw error
        } catch {
            throw WebOSError.malformedMessage(error.localizedDescription)
        }
    }

    public static func decode(_ text: String) throws -> SSAPEnvelope {
        guard let data = text.data(using: .utf8) else {
            throw WebOSError.malformedMessage("Non-UTF-8 SSAP frame")
        }
        do {
            return try JSONDecoder().decode(SSAPEnvelope.self, from: data)
        } catch {
            throw WebOSError.malformedMessage(error.localizedDescription)
        }
    }
}
