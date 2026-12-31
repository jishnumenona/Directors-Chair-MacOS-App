// DC-0199: the list of microphones. The Mac's own list is read for real
// (reading it opens nothing and asks for nothing); plugging and unplugging
// are played out on a scripted list.

import XCTest
@testable import DirectorsChairServices

final class InputDevicesTests: XCTestCase {

    private func code(_ letters: String) -> UInt32 {
        letters.utf8.reduce(0) { ($0 << 8) | UInt32($1) }
    }

    func testEveryKindOfConnectionHasPlainWords() {
        let expected: [(String, InputDevice.Kind)] = [
            ("bltn", .builtIn), ("usb ", .usb), ("blue", .bluetooth), ("blea", .bluetooth), ("thun", .thunderbolt),
            ("hdmi", .display), ("dprt", .display), ("airp", .airPlay), ("1394", .fireWire), ("pci ", .card),
            ("eavb", .network), ("virt", .software), ("grup", .combined), ("ccwd", .iPhone), ("ccwl", .iPhone),
            ("zzzz", .other)
        ]
        for (letters, kind) in expected {
            XCTAssertEqual(InputDevice.Kind(transport: code(letters)), kind, letters)
        }
        XCTAssertEqual(InputDevice.Kind(transport: 0), .other)
        XCTAssertEqual(InputDevice.Kind.builtIn.plainWords, "Built into this Mac")
        XCTAssertEqual(InputDevice.Kind.iPhone.plainWords, "iPhone used as a microphone")
        XCTAssertEqual(Set(InputDevice.Kind.allCases.map(\.plainWords)).count, InputDevice.Kind.allCases.count)
        XCTAssertFalse(InputDevice.Kind.allCases.contains { $0.plainWords.isEmpty })
    }

    func testSampleRatesFromSingleRatesAndRanges() {
        XCTAssertEqual(InputDevice.rates(from: [(44_100, 44_100), (48_000, 48_000), (96_000, 96_000), (88_200, 88_200)]),
                       [44_100, 48_000, 88_200, 96_000])
        XCTAssertEqual(InputDevice.rates(from: [(48_000, 48_000)]), [48_000])
        // A software device offering "anything from 8,000 to 768,000".
        XCTAssertEqual(InputDevice.rates(from: [(8_000, 768_000)]),
                       [8_000, 11_025, 16_000, 22_050, 24_000, 32_000, 44_100, 48_000, 88_200, 96_000, 176_400, 192_000])
        XCTAssertEqual(InputDevice.rates(from: [(40_000, 50_000), (44_100, 44_100)]), [44_100, 48_000])
        XCTAssertEqual(InputDevice.rates(from: []), [])
    }

    func testTheMacsOwnListIsWellFormed() {
        let listing = SystemInputDevices()
        let devices = listing.devices()
        for device in devices {
            XCTAssertFalse(device.uid.isEmpty)
            XCTAssertFalse(device.name.isEmpty)
            XCTAssertGreaterThanOrEqual(device.inputChannels, 1, "only devices that can be recorded from are listed")
            XCTAssertFalse(device.name.hasPrefix("CADefaultDeviceAggregate"), "the engine's private device is left out")
            XCTAssertEqual(device.sampleRates, device.sampleRates.sorted())
            XCTAssertEqual(device.id, device.uid)
            XCTAssertEqual(listing.device(uid: device.uid), device)
        }
        XCTAssertEqual(Set(devices.map(\.uid)).count, devices.count, "each device once")
        XCTAssertLessThanOrEqual(devices.filter(\.isSystemDefault).count, 1)
        if !devices.isEmpty, let chosen = listing.systemDefault {
            XCTAssertTrue(devices.contains(chosen))
        }
        XCTAssertNil(listing.device(uid: "no-such-device"))
        XCTAssertEqual(listing.devices(), devices, "asking twice gives the same list")
        // Names are the owner's own, so only the shape of the list is printed.
        let shape = devices.map { "\($0.kind.rawValue) \($0.inputChannels)ch rates \($0.sampleRates.map { Int($0) }) now \(Int($0.currentSampleRate)) volume \($0.hasSettableVolume ? "settable" : "fixed")\($0.isSystemDefault ? " DEFAULT" : "")" }
        print("[devices] \(devices.count) to record from: \(shape)")
        print("[devices] microphone access for this process: \(SystemMicrophonePermission().access.rawValue) (read without asking)")
    }

    func testWatchingTheMacAndLettingGo() async {
        let listing = SystemInputDevices()
        var calls = 0
        let watch = listing.watch { _ in calls += 1 }
        watch.cancel()
        watch.cancel()                                      // twice is harmless
        do {
            _ = listing.watch { _ in calls += 1 }           // released at once: stops by itself
        }
        XCTAssertEqual(calls, 0, "nothing was plugged in or out")

        // The stream gives the list as it stands first.
        var first: [InputDevice]?
        for await list in listing.changes() {
            first = list
            break
        }
        XCTAssertEqual(first, listing.devices())
    }

    func testAScriptedListTellsEveryWatcherOfEveryChange() async {
        let builtIn = InputDevice(uid: "built-in", name: "Built-in Microphone", kind: .builtIn, isSystemDefault: true)
        let interface = InputDevice(uid: "interface", name: "Studio Interface", kind: .usb, inputChannels: 8,
                                    sampleRates: [44_100, 48_000, 96_000], hasSettableVolume: true)
        let listing = ScriptedInputDevices([builtIn])
        XCTAssertEqual(listing.systemDefault, builtIn)

        var heard: [[String]] = []
        let watch = listing.watch { heard.append($0.map(\.uid)) }
        var other = 0
        let second = listing.watch { _ in other += 1 }

        listing.plugIn(interface)
        XCTAssertEqual(heard, [["built-in", "interface"]])
        listing.plugIn(interface)
        XCTAssertEqual(heard.count, 1, "nothing changed, nothing said")
        listing.makeDefault(uid: "interface")
        XCTAssertEqual(listing.systemDefault?.uid, "interface")
        XCTAssertEqual(heard.count, 2)
        listing.unplug(uid: "built-in")
        XCTAssertEqual(heard.last, ["interface"])
        XCTAssertEqual(other, 3)

        watch.cancel()
        listing.unplug(uid: "interface")
        XCTAssertEqual(heard.count, 3, "a cancelled watch hears no more")
        XCTAssertEqual(other, 4)
        second.cancel()

        // The stream: the list now, then each change.
        let stream = listing.changes()
        let reader = Task { () -> [[String]] in
            var seen: [[String]] = []
            for await list in stream {
                seen.append(list.map(\.uid))
                if seen.count == 3 { break }
            }
            return seen
        }
        listing.plugIn(builtIn)
        listing.plugIn(interface)
        let seen = await reader.value
        XCTAssertEqual(seen, [[], ["built-in"], ["built-in", "interface"]])
    }
}
