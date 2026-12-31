// DirectorsChairServices/Sound/Recording/InputDevices.swift
//
// DC-0199: the microphones and sound cards this Mac can record from, the
// one the system uses by default, and word of any being plugged in or
// pulled out. Read straight from Core Audio.
//
// Listing needs no permission: it was run in a process the system had never
// been asked about (microphone access "not asked") and returned every
// device, with no prompt. Recording from one is what needs permission.
//
// Nothing here changes a system setting. A device's input volume is only
// reported as "can be set"; setting it would change it for every app.

import CoreAudio
import Foundation

public struct InputDevice: Identifiable, Equatable, Sendable {

    /// How the device is connected, for showing beside its name.
    public enum Kind: String, CaseIterable, Sendable {
        case builtIn, usb, bluetooth, thunderbolt, display, airPlay, fireWire, card
        case network, software, combined, iPhone, other

        public var plainWords: String {
            switch self {
            case .builtIn: return "Built into this Mac"
            case .usb: return "USB"
            case .bluetooth: return "Bluetooth"
            case .thunderbolt: return "Thunderbolt"
            case .display: return "Through a display cable"
            case .airPlay: return "AirPlay"
            case .fireWire: return "FireWire"
            case .card: return "A card inside the Mac"
            case .network: return "Network"
            case .software: return "Software, not a real microphone"
            case .combined: return "Several devices combined"
            case .iPhone: return "iPhone used as a microphone"
            case .other: return "Other"
            }
        }

        /// From Core Audio's four-letter transport code.
        public init(transport: UInt32) {
            switch Self.letters(transport) {
            case "bltn": self = .builtIn
            case "usb ": self = .usb
            case "blue", "blea": self = .bluetooth
            case "thun": self = .thunderbolt
            case "hdmi", "dprt": self = .display
            case "airp": self = .airPlay
            case "1394": self = .fireWire
            case "pci ": self = .card
            case "eavb": self = .network
            case "virt": self = .software
            case "grup", "auto": self = .combined
            case "ccwd", "ccwl": self = .iPhone
            default: self = .other
            }
        }

        static func letters(_ code: UInt32) -> String {
            let bytes = [UInt8((code >> 24) & 0xff), UInt8((code >> 16) & 0xff), UInt8((code >> 8) & 0xff), UInt8(code & 0xff)]
            return String(bytes: bytes, encoding: .ascii) ?? ""
        }
    }

    /// The same as `uid`: stays the same across restarts, so it is what to
    /// remember a choice by.
    public var id: String { uid }
    public var uid: String
    /// Core Audio's number for the device. Changes between launches.
    public var deviceID: UInt32
    public var name: String
    public var kind: Kind
    public var inputChannels: Int
    /// The sample rates the device offers, lowest first.
    public var sampleRates: [Double]
    public var currentSampleRate: Double
    /// Whether the device has an input volume that software may set.
    public var hasSettableVolume: Bool
    public var isSystemDefault: Bool

    public init(uid: String, deviceID: UInt32 = 0, name: String, kind: Kind = .other, inputChannels: Int = 1,
                sampleRates: [Double] = [48_000], currentSampleRate: Double = 48_000,
                hasSettableVolume: Bool = false, isSystemDefault: Bool = false) {
        self.uid = uid
        self.deviceID = deviceID
        self.name = name
        self.kind = kind
        self.inputChannels = inputChannels
        self.sampleRates = sampleRates
        self.currentSampleRate = currentSampleRate
        self.hasSettableVolume = hasSettableVolume
        self.isSystemDefault = isSystemDefault
    }

    /// The rates a device offers, from Core Audio's list of single rates and
    /// ranges. A range (software devices give "8,000 to 768,000") becomes
    /// the usual rates inside it.
    static func rates(from ranges: [(low: Double, high: Double)]) -> [Double] {
        let usual: [Double] = [8_000, 11_025, 16_000, 22_050, 24_000, 32_000, 44_100, 48_000, 88_200, 96_000, 176_400, 192_000]
        var found = Set<Double>()
        for range in ranges {
            if range.low == range.high {
                found.insert(range.low)
            } else {
                usual.filter { $0 >= range.low && $0 <= range.high }.forEach { found.insert($0) }
            }
        }
        return found.sorted()
    }
}

/// Stops the calls of `InputDeviceListing.watch` when cancelled or released.
public final class InputDeviceWatch: @unchecked Sendable {
    private let lock = NSLock()
    private var stop: (() -> Void)?

    public init(_ stop: @escaping () -> Void) { self.stop = stop }

    public func cancel() {
        lock.lock()
        let action = stop
        stop = nil
        lock.unlock()
        action?()
    }

    deinit { cancel() }
}

/// Where the list of microphones comes from. `SystemInputDevices` asks the
/// Mac; `ScriptedInputDevices` stands in for it in tests.
public protocol InputDeviceListing: AnyObject {
    /// Every device that can be recorded from, in the system's order.
    func devices() -> [InputDevice]
    /// Calls `onChange` with the new list whenever a device comes or goes or
    /// the system's default changes. Keep the returned object for as long as
    /// the calls are wanted.
    func watch(_ onChange: @escaping ([InputDevice]) -> Void) -> InputDeviceWatch
    /// The level the Mac has set for this device's input, from 0 to 1. Nil
    /// when the device does not let the Mac set it (it is set on the sound
    /// card itself).
    func inputLevel(uid: String) -> Double?
    /// Sets that level. False when the device refused. This is the device's
    /// own input level, the one System Settings shows; it is the one thing
    /// about a microphone that cannot be changed for one app alone.
    @discardableResult func setInputLevel(_ level: Double, uid: String) -> Bool
}

public extension InputDeviceListing {

    var systemDefault: InputDevice? { devices().first { $0.isSystemDefault } }

    func device(uid: String) -> InputDevice? { devices().first { $0.uid == uid } }

    /// The list now, then again after every change, for `for await`.
    func changes() -> AsyncStream<[InputDevice]> {
        AsyncStream { continuation in
            continuation.yield(self.devices())
            let watch = self.watch { continuation.yield($0) }
            continuation.onTermination = { _ in watch.cancel() }
        }
    }
}

public final class SystemInputDevices: InputDeviceListing {

    public init() {}

    public func devices() -> [InputDevice] { Self.read() }

    public func watch(_ onChange: @escaping ([InputDevice]) -> Void) -> InputDeviceWatch {
        let system = AudioObjectID(kAudioObjectSystemObject)
        var last = Self.read()
        // One plug or unplug raises both notices; only a real change is passed on.
        let block: AudioObjectPropertyListenerBlock = { _, _ in
            let now = Self.read()
            guard now != last else { return }
            last = now
            onChange(now)
        }
        var devices = Self.address(kAudioHardwarePropertyDevices)
        var chosen = Self.address(kAudioHardwarePropertyDefaultInputDevice)
        AudioObjectAddPropertyListenerBlock(system, &devices, DispatchQueue.main, block)
        AudioObjectAddPropertyListenerBlock(system, &chosen, DispatchQueue.main, block)
        return InputDeviceWatch {
            var devices = Self.address(kAudioHardwarePropertyDevices)
            var chosen = Self.address(kAudioHardwarePropertyDefaultInputDevice)
            AudioObjectRemovePropertyListenerBlock(system, &devices, DispatchQueue.main, block)
            AudioObjectRemovePropertyListenerBlock(system, &chosen, DispatchQueue.main, block)
        }
    }

    /// Whether Core Audio still counts the device as present and usable.
    static func isAlive(_ deviceID: AudioObjectID) -> Bool {
        (number(deviceID, address(kAudioDevicePropertyDeviceIsAlive)) ?? 0) != 0
    }

    public func inputLevel(uid: String) -> Double? {
        guard let device = Self.read().first(where: { $0.uid == uid }) else { return nil }
        let levels = Self.levelAddresses(device).compactMap { Self.scalar(device.deviceID, $0) }
        guard !levels.isEmpty else { return nil }
        return Double(levels.reduce(0, +)) / Double(levels.count)
    }

    @discardableResult
    public func setInputLevel(_ level: Double, uid: String) -> Bool {
        guard let device = Self.read().first(where: { $0.uid == uid }) else { return false }
        var value = Float32(min(1, max(0, level)))
        var done = false
        for var address in Self.levelAddresses(device) {
            let size = UInt32(MemoryLayout<Float32>.size)
            if AudioObjectSetPropertyData(device.deviceID, &address, 0, nil, size, &value) == noErr { done = true }
        }
        return done
    }

    /// Where a device keeps its input level: one control for the whole
    /// device when it has one, otherwise one for each channel.
    private static func levelAddresses(_ device: InputDevice) -> [AudioObjectPropertyAddress] {
        let whole = address(kAudioDevicePropertyVolumeScalar, scope: kAudioObjectPropertyScopeInput)
        if settable(device.deviceID, whole) { return [whole] }
        return (1...max(1, device.inputChannels))
            .map { address(kAudioDevicePropertyVolumeScalar, scope: kAudioObjectPropertyScopeInput, element: AudioObjectPropertyElement($0)) }
            .filter { settable(device.deviceID, $0) }
    }

    private static func scalar(_ id: AudioObjectID, _ address: AudioObjectPropertyAddress) -> Float32? {
        var address = address
        var value: Float32 = 0
        var size = UInt32(MemoryLayout<Float32>.size)
        guard AudioObjectHasProperty(id, &address),
              AudioObjectGetPropertyData(id, &address, 0, nil, &size, &value) == noErr else { return nil }
        return value
    }

    // MARK: Reading Core Audio

    static func read() -> [InputDevice] {
        let system = AudioObjectID(kAudioObjectSystemObject)
        var list = address(kAudioHardwarePropertyDevices)
        var size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(system, &list, 0, nil, &size) == noErr, size > 0 else { return [] }
        var ids = [AudioObjectID](repeating: 0, count: Int(size) / MemoryLayout<AudioObjectID>.size)
        guard AudioObjectGetPropertyData(system, &list, 0, nil, &size, &ids) == noErr else { return [] }
        let chosen = number(system, address(kAudioHardwarePropertyDefaultInputDevice))

        var found: [InputDevice] = []
        for id in ids {
            let channels = inputChannels(id)
            guard channels > 0,
                  let uid = text(id, address(kAudioDevicePropertyDeviceUID)), !uid.isEmpty else { continue }
            let name = text(id, address(kAudioObjectPropertyName)) ?? "Microphone"
            // An engine that has touched its input leaves a private combined
            // device behind for a while; it is not something to record from.
            guard !name.hasPrefix("CADefaultDeviceAggregate"), !uid.hasPrefix("CADefaultDeviceAggregate") else { continue }
            let volume = address(kAudioDevicePropertyVolumeScalar, scope: kAudioObjectPropertyScopeInput)
            let firstChannelVolume = address(kAudioDevicePropertyVolumeScalar, scope: kAudioObjectPropertyScopeInput, element: 1)
            found.append(InputDevice(
                uid: uid,
                deviceID: id,
                name: name,
                kind: InputDevice.Kind(transport: number(id, address(kAudioDevicePropertyTransportType)) ?? 0),
                inputChannels: channels,
                sampleRates: sampleRates(id),
                currentSampleRate: decimal(id, address(kAudioDevicePropertyNominalSampleRate)) ?? 0,
                hasSettableVolume: settable(id, volume) || settable(id, firstChannelVolume),
                isSystemDefault: id == chosen))
        }
        return found
    }

    static func address(_ selector: AudioObjectPropertySelector,
                        scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal,
                        element: AudioObjectPropertyElement = kAudioObjectPropertyElementMain) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: selector, mScope: scope, mElement: element)
    }

    private static func number(_ id: AudioObjectID, _ address: AudioObjectPropertyAddress) -> UInt32? {
        var address = address
        var value: UInt32 = 0
        var size = UInt32(MemoryLayout<UInt32>.size)
        guard AudioObjectHasProperty(id, &address),
              AudioObjectGetPropertyData(id, &address, 0, nil, &size, &value) == noErr else { return nil }
        return value
    }

    private static func decimal(_ id: AudioObjectID, _ address: AudioObjectPropertyAddress) -> Double? {
        var address = address
        var value: Float64 = 0
        var size = UInt32(MemoryLayout<Float64>.size)
        guard AudioObjectHasProperty(id, &address),
              AudioObjectGetPropertyData(id, &address, 0, nil, &size, &value) == noErr else { return nil }
        return value
    }

    private static func text(_ id: AudioObjectID, _ address: AudioObjectPropertyAddress) -> String? {
        var address = address
        var value: Unmanaged<CFString>?
        var size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
        guard AudioObjectHasProperty(id, &address) else { return nil }
        let status = withUnsafeMutablePointer(to: &value) {
            AudioObjectGetPropertyData(id, &address, 0, nil, &size, $0)
        }
        guard status == noErr, let value else { return nil }
        return value.takeRetainedValue() as String
    }

    private static func settable(_ id: AudioObjectID, _ address: AudioObjectPropertyAddress) -> Bool {
        var address = address
        var answer: DarwinBoolean = false
        guard AudioObjectHasProperty(id, &address),
              AudioObjectIsPropertySettable(id, &address, &answer) == noErr else { return false }
        return answer.boolValue
    }

    private static func inputChannels(_ id: AudioObjectID) -> Int {
        var address = address(kAudioDevicePropertyStreamConfiguration, scope: kAudioObjectPropertyScopeInput)
        var size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(id, &address, 0, nil, &size) == noErr, size > 0 else { return 0 }
        let memory = UnsafeMutableRawPointer.allocate(byteCount: Int(size), alignment: 16)
        defer { memory.deallocate() }
        guard AudioObjectGetPropertyData(id, &address, 0, nil, &size, memory) == noErr else { return 0 }
        let buffers = UnsafeMutableAudioBufferListPointer(memory.assumingMemoryBound(to: AudioBufferList.self))
        return buffers.reduce(0) { $0 + Int($1.mNumberChannels) }
    }

    private static func sampleRates(_ id: AudioObjectID) -> [Double] {
        var address = address(kAudioDevicePropertyAvailableNominalSampleRates)
        var size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(id, &address, 0, nil, &size) == noErr, size > 0 else { return [] }
        var ranges = [AudioValueRange](repeating: AudioValueRange(), count: Int(size) / MemoryLayout<AudioValueRange>.size)
        guard AudioObjectGetPropertyData(id, &address, 0, nil, &size, &ranges) == noErr else { return [] }
        return InputDevice.rates(from: ranges.map { ($0.mMinimum, $0.mMaximum) })
    }
}

/// A list of microphones a test controls: plug one in, pull one out, change
/// the default, and every watcher hears of it at once.
public final class ScriptedInputDevices: InputDeviceListing {

    private var list: [InputDevice]
    private var watchers: [UUID: ([InputDevice]) -> Void] = [:]

    /// The input level of each device that lets the Mac set it, by identifier.
    public private(set) var levels: [String: Double] = [:]

    public init(_ devices: [InputDevice] = []) { list = devices }

    public func devices() -> [InputDevice] { list }

    public func inputLevel(uid: String) -> Double? {
        guard let device = list.first(where: { $0.uid == uid }), device.hasSettableVolume else { return nil }
        return levels[uid] ?? 0.5
    }

    @discardableResult
    public func setInputLevel(_ level: Double, uid: String) -> Bool {
        guard let device = list.first(where: { $0.uid == uid }), device.hasSettableVolume else { return false }
        levels[uid] = min(1, max(0, level))
        return true
    }

    public func watch(_ onChange: @escaping ([InputDevice]) -> Void) -> InputDeviceWatch {
        let key = UUID()
        watchers[key] = onChange
        return InputDeviceWatch { [weak self] in self?.watchers[key] = nil }
    }

    public func set(_ devices: [InputDevice]) {
        guard devices != list else { return }
        list = devices
        watchers.values.forEach { $0(devices) }
    }

    public func plugIn(_ device: InputDevice) {
        set(list.filter { $0.uid != device.uid } + [device])
    }

    public func unplug(uid: String) {
        set(list.filter { $0.uid != uid })
    }

    public func makeDefault(uid: String) {
        set(list.map { device in
            var device = device
            device.isSystemDefault = device.uid == uid
            return device
        })
    }
}
