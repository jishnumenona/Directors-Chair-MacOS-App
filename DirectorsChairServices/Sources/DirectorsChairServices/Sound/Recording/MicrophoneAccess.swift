// DirectorsChairServices/Sound/Recording/MicrophoneAccess.swift
//
// DC-0199: whether the app may record. macOS asks the user once; after a
// "no" the app cannot ask again and the user must change it in System
// Settings. Reading the answer never shows the prompt; only `ask` does.

import AVFoundation
import Foundation

public enum MicrophoneAccess: String, Sendable {
    /// The user has not been asked yet.
    case notAsked
    case allowed
    /// The user said no. Only System Settings can change it now.
    case denied
    /// Blocked by a rule the user cannot change (a managed Mac, for one).
    case restricted

    public var explanation: String {
        switch self {
        case .notAsked:
            return "Directors Chair has not asked to use the microphone yet."
        case .allowed:
            return "Directors Chair may use the microphone."
        case .denied:
            return "Directors Chair is not allowed to use the microphone. Allow it in System Settings, under Privacy & Security, Microphone."
        case .restricted:
            return "This Mac does not let apps use the microphone, and that cannot be changed here."
        }
    }
}

/// The question "may we record?", kept behind a seam so a screen and a
/// recorder can be tested without the system ever being asked.
public protocol MicrophonePermitting: AnyObject {
    /// The answer as it stands. Never prompts.
    var access: MicrophoneAccess { get }
    /// Shows the system's prompt if the user has not been asked, then calls
    /// back on the main queue with the answer.
    func ask(_ done: @escaping (MicrophoneAccess) -> Void)
}

public final class SystemMicrophonePermission: MicrophonePermitting {

    /// Opens the Microphone list in System Settings. The address is the one
    /// in common use; it was not opened while this was written.
    public static let settingsAddress = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Microphone")

    public init() {}

    public var access: MicrophoneAccess {
        switch AVCaptureDevice.authorizationStatus(for: .audio) {
        case .authorized: return .allowed
        case .denied: return .denied
        case .restricted: return .restricted
        case .notDetermined: return .notAsked
        @unknown default: return .notAsked
        }
    }

    public func ask(_ done: @escaping (MicrophoneAccess) -> Void) {
        AVCaptureDevice.requestAccess(for: .audio) { _ in
            DispatchQueue.main.async { done(self.access) }
        }
    }
}

/// An answer a test decides.
public final class ScriptedMicrophonePermission: MicrophonePermitting {

    public var access: MicrophoneAccess
    /// What the "user" says when asked.
    public var answer: MicrophoneAccess
    public private(set) var timesAsked = 0

    public init(_ access: MicrophoneAccess = .allowed, answer: MicrophoneAccess = .allowed) {
        self.access = access
        self.answer = answer
    }

    public func ask(_ done: @escaping (MicrophoneAccess) -> Void) {
        timesAsked += 1
        if access == .notAsked { access = answer }
        done(access)
    }
}
