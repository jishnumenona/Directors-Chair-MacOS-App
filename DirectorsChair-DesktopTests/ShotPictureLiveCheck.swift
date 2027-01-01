// DC-0173: an opt-in, side-by-side check of how shot pictures are drawn
// on this Mac, with the real model. The owner's rule is that a change to
// what the local model is given is only trusted after such a check.
//
//   TEST_RUNNER_DC_SHOT_PICTURES_PROJECT=<project.json>   a project with reference pictures (read only: it is copied)
//   TEST_RUNNER_DC_SHOT_PICTURES_OUT=<folder>             where the pictures and the copy go
//   TEST_RUNNER_DC_SHOT_PICTURES_SHOTS=5,9                shot numbers
//   TEST_RUNNER_DC_SHOT_PICTURES_TIMES=3                  optional: how many pairs per shot (default 1)
//   TEST_RUNNER_DC_SHOT_PICTURES_ANGLE=9                  optional: give this shot a named angle of its place
//                                                         (the place's "wide" picture) to try the angle wording
//
// For each shot it writes shot-<n>-before.png (the references as they were
// chosen before DC-0173: cut to four first, an angle described only by its
// label and sent last) and shot-<n>-after.png, and prints what was sent.

import XCTest
import DirectorsChairCore
@testable import DirectorsChairServices
import DirectorsChairViews
@testable import DirectorsChair_Desktop

final class ShotPictureLiveCheck: XCTestCase {

    func testShotPicturesBeforeAndAfter() async throws {
        let environment = ProcessInfo.processInfo.environment
        guard let source = environment["DC_SHOT_PICTURES_PROJECT"], let outPath = environment["DC_SHOT_PICTURES_OUT"] else {
            throw XCTSkip("Set TEST_RUNNER_DC_SHOT_PICTURES_PROJECT and _OUT to run the live check.")
        }
        let out = URL(fileURLWithPath: outPath)
        let work = out.appendingPathComponent("project copy")
        let files = FileManager.default
        try? files.removeItem(at: work)
        try files.createDirectory(at: out, withIntermediateDirectories: true)
        try files.copyItem(at: URL(fileURLWithPath: source).deletingLastPathComponent(), to: work)
        let projectFile = work.appendingPathComponent("project.json")

        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        var project = try decoder.decode(Project.self, from: Data(contentsOf: projectFile))
        let wanted = (environment["DC_SHOT_PICTURES_SHOTS"] ?? "").split(separator: ",").compactMap { Int($0.trimmingCharacters(in: .whitespaces)) }
        XCTAssertFalse(wanted.isEmpty, "give shot numbers in DC_SHOT_PICTURES_SHOTS")

        // One shot can be given a named angle of its place, to try the angle wording.
        if let angled = Int(environment["DC_SHOT_PICTURES_ANGLE"] ?? "") {
            for s in project.sequences.indices {
                for c in project.sequences[s].scenes.indices {
                    guard let i = project.sequences[s].scenes[c].shots.firstIndex(where: { $0.shotId == angled }),
                          let place = project.sequences[s].scenes[c].location,
                          let l = project.locations.firstIndex(where: { $0.name.caseInsensitiveCompare(place) == .orderedSame }) else { continue }
                    let folder = "assets/locations/\(project.locations[l].name.replacingOccurrences(of: " ", with: "_"))"
                    guard files.fileExists(atPath: work.appendingPathComponent("\(folder)/wide.png").path) else { continue }
                    let angle = LocationAngle(name: "From the doorway", description: "The whole room seen from the doorway.", image: "\(folder)/wide.png")
                    project.locations[l].angles.append(angle)
                    project.sequences[s].scenes[c].shots[i].locationAngleId = angle.id
                    print("SHOT-PICTURES shot \(angled) given the angle “\(angle.name)” of \(project.locations[l].name)")
                }
            }
        }

        let scenes = project.sequences.flatMap(\.scenes)
        let allShots = scenes.flatMap(\.shots)
        for number in wanted {
            guard let scene = scenes.first(where: { $0.shots.contains { $0.shotId == number } }),
                  let shot = scene.shots.first(where: { $0.shotId == number }) else {
                XCTFail("no shot \(number)")
                continue
            }
            // The model starts from a new random seed each time: one pair proves little.
            let times = max(1, Int(environment["DC_SHOT_PICTURES_TIMES"] ?? "") ?? 1)
            // "before" and "after", or other orders to try (DC_SHOT_PICTURES_WAYS):
            //   peoplefirst        people, then the place, then props
            //   placefirst-noprops the place, then people; prop pictures left out
            //   peoplefirst-noprops
            let ways = (environment["DC_SHOT_PICTURES_WAYS"] ?? "before,after").split(separator: ",").map(String.init)
            let standing = AIServiceClient.onDeviceReferenceOrder
            defer { AIServiceClient.onDeviceReferenceOrder = standing }
            for round in 1...times { for way in ways {
                AIServiceClient.onDeviceReferenceOrder = way.hasPrefix("peoplefirst")
                    ? ["character": 0, "location": 1, "angle": 1, "prop": 2, "costume": 3] : standing
                var sent: [String] = []
                let started = Date()
                let made = try await ShotPictureMaker.make(
                    shot, in: scene, characters: project.characters, locations: project.locations, props: project.props,
                    allShots: allShots, projectFile: projectFile, service: .onDevice,
                    adjusting: { references in
                        var chosen = references
                        if way.hasSuffix("noprops") { chosen.removeAll { $0.label.hasPrefix("prop:") } }
                        if way == "before" {
                            // As it was: cut to four before the costume sheets were set aside,
                            // and an angle known only by its label (so it was sent last).
                            chosen = Array(chosen.prefix(4)).map { reference in
                                reference.label.hasPrefix("angle:")
                                    ? ReferenceImage(base64: reference.base64, mimeType: reference.mimeType, label: "the " + reference.label)
                                    : reference
                            }
                        }
                        var request = ImageGenerationRequest(prompt: "", provider: .onDevice)
                        request.referenceImages = chosen
                        request.brief = VisualBrief(purpose: .shot, subject: StoryboardSubjects.subject(
                            for: shot, in: scene, locations: project.locations, characters: project.characters))
                        sent = AIServiceClient.onDeviceReferences(for: request).labels
                        return chosen
                    })
                try made.png.write(to: out.appendingPathComponent("shot-\(number)-\(way)\(times > 1 ? "-\(round)" : "").png"))
                print("SHOT-PICTURES shot \(number) \(way): \(String(format: "%.0f", Date().timeIntervalSince(started))) s, sent \(sent)")
                print("SHOT-PICTURES shot \(number) framing: \(StoryboardSubjects.notes(for: shot) ?? "none") | \(shot.description.prefix(110))")
            } }
        }
    }
}
