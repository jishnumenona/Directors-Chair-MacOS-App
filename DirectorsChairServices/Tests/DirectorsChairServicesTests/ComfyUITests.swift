// DC-0138: the user's own ComfyUI as an image service. The workflow shapes
// below are cut-down copies of real exported workflows (Z-Image text to
// picture, FLUX.2 klein edit, Qwen edit with two extra pictures, a
// two-stage edit-then-refine, an upscaler).

import XCTest
@testable import DirectorsChairServices

private enum Fixture {
    static let generate = """
    {"1":{"class_type":"UNETLoader","inputs":{"unet_name":"z_image_turbo_bf16.safetensors","weight_dtype":"default"}},
     "2":{"class_type":"CLIPLoader","inputs":{"clip_name":"qwen_3_4b.safetensors","type":"lumina2"}},
     "3":{"class_type":"VAELoader","inputs":{"vae_name":"flux_ae.safetensors"}},
     "4":{"class_type":"ModelSamplingAuraFlow","inputs":{"shift":3.0,"model":["1",0]}},
     "5":{"class_type":"CLIPTextEncode","inputs":{"text":"old prompt","clip":["2",0]}},
     "6":{"class_type":"ConditioningZeroOut","inputs":{"conditioning":["5",0]}},
     "7":{"class_type":"EmptySD3LatentImage","inputs":{"width":1024,"height":1024,"batch_size":1}},
     "8":{"class_type":"KSampler","inputs":{"seed":42,"steps":8,"cfg":1.0,"model":["4",0],"positive":["5",0],"negative":["6",0],"latent_image":["7",0]}},
     "9":{"class_type":"VAEDecode","inputs":{"samples":["8",0],"vae":["3",0]}},
     "10":{"class_type":"SaveImage","inputs":{"filename_prefix":"zimage","images":["9",0]}}}
    """

    /// One picture in; the prompt is joined to a fixed style line; the
    /// size follows the picture; the seed is on a RandomNoise node.
    static let edit = """
    {"1":{"class_type":"UNETLoader","inputs":{"unet_name":"flux-2-klein-4b.safetensors"}},
     "2":{"class_type":"CLIPLoader","inputs":{"clip_name":"qwen_3_4b.safetensors","type":"flux2"}},
     "3":{"class_type":"VAELoader","inputs":{"vae_name":"flux2-vae.safetensors"}},
     "4":{"class_type":"LoadImage","inputs":{"image":"someone.jpg"}},
     "6":{"class_type":"GetImageSize","inputs":{"image":["4",0]}},
     "7":{"class_type":"VAEEncode","inputs":{"pixels":["4",0],"vae":["3",0]}},
     "8":{"class_type":"PrimitiveStringMultiline","inputs":{"value":"old instruction"}},
     "9":{"class_type":"PrimitiveStringMultiline","inputs":{"value":"keep everything else"}},
     "10":{"class_type":"StringConcatenate","inputs":{"string_a":["8",0],"string_b":["9",0],"delimiter":" "}},
     "11":{"class_type":"CLIPTextEncode","inputs":{"clip":["2",0],"text":["10",0]}},
     "12":{"class_type":"ConditioningZeroOut","inputs":{"conditioning":["11",0]}},
     "13":{"class_type":"ReferenceLatent","inputs":{"conditioning":["11",0],"latent":["7",0]}},
     "14":{"class_type":"ReferenceLatent","inputs":{"conditioning":["12",0],"latent":["7",0]}},
     "15":{"class_type":"EmptyFlux2LatentImage","inputs":{"width":["6",0],"height":["6",1],"batch_size":1}},
     "18":{"class_type":"RandomNoise","inputs":{"noise_seed":42}},
     "19":{"class_type":"CFGGuider","inputs":{"cfg":1.0,"model":["1",0],"positive":["13",0],"negative":["14",0]}},
     "20":{"class_type":"SamplerCustomAdvanced","inputs":{"noise":["18",0],"guider":["19",0],"latent_image":["15",0]}},
     "21":{"class_type":"VAEDecode","inputs":{"samples":["20",0],"vae":["3",0]}},
     "22":{"class_type":"SaveImage","inputs":{"images":["21",0],"filename_prefix":"klein"}}}
    """

    static let multiReference = """
    {"1":{"class_type":"UnetLoaderGGUF","inputs":{"unet_name":"qwen-image-edit-2511-Q4_K_M.gguf"}},
     "2":{"class_type":"LoraLoaderModelOnly","inputs":{"lora_name":"Lightning-4steps.safetensors","model":["1",0]}},
     "4":{"class_type":"CLIPLoader","inputs":{"clip_name":"qwen_2.5_vl_7b_fp8_scaled.safetensors","type":"qwen_image"}},
     "5":{"class_type":"VAELoader","inputs":{"vae_name":"qwen_image_vae.safetensors"}},
     "6":{"class_type":"LoadImage","inputs":{"image":"a.png"}},
     "7":{"class_type":"LoadImage","inputs":{"image":"b.png"}},
     "8":{"class_type":"LoadImage","inputs":{"image":"c.png"}},
     "10":{"class_type":"VAEEncode","inputs":{"pixels":["6",0],"vae":["5",0]}},
     "11":{"class_type":"TextEncodeQwenImageEditPlus","inputs":{"prompt":"old","clip":["4",0],"vae":["5",0],"image1":["6",0],"image2":["7",0],"image3":["8",0]}},
     "12":{"class_type":"TextEncodeQwenImageEditPlus","inputs":{"prompt":"","clip":["4",0]}},
     "13":{"class_type":"KSampler","inputs":{"seed":42,"steps":3,"model":["2",0],"positive":["11",0],"negative":["12",0],"latent_image":["10",0]}},
     "14":{"class_type":"VAEDecode","inputs":{"samples":["13",0],"vae":["5",0]}},
     "15":{"class_type":"SaveImage","inputs":{"filename_prefix":"qwen","images":["14",0]}}}
    """

    /// Edit, save, then refine and save again: the second save is the result.
    static let twoStage = """
    {"1":{"class_type":"LoadImage","inputs":{"image":"x.png"}},
     "2":{"class_type":"UNETLoader","inputs":{"unet_name":"klein.safetensors"}},
     "7":{"class_type":"VAEEncode","inputs":{"pixels":["1",0]}},
     "8":{"class_type":"CLIPTextEncode","inputs":{"text":"edit"}},
     "9":{"class_type":"CLIPTextEncode","inputs":{"text":"bad things"}},
     "16":{"class_type":"CFGGuider","inputs":{"model":["2",0],"positive":["8",0],"negative":["9",0]}},
     "17":{"class_type":"SamplerCustomAdvanced","inputs":{"guider":["16",0],"latent_image":["7",0]}},
     "18":{"class_type":"VAEDecode","inputs":{"samples":["17",0]}},
     "19":{"class_type":"SaveImage","inputs":{"filename_prefix":"stage1","images":["18",0]}},
     "20":{"class_type":"UNETLoader","inputs":{"unet_name":"zimage.safetensors"}},
     "25":{"class_type":"VAEEncode","inputs":{"pixels":["18",0]}},
     "26":{"class_type":"CLIPTextEncode","inputs":{"text":"scene"}},
     "27":{"class_type":"ConditioningZeroOut","inputs":{"conditioning":["26",0]}},
     "28":{"class_type":"KSampler","inputs":{"seed":42,"model":["20",0],"positive":["26",0],"negative":["27",0],"latent_image":["25",0]}},
     "29":{"class_type":"VAEDecode","inputs":{"samples":["28",0]}},
     "30":{"class_type":"SaveImage","inputs":{"filename_prefix":"final","images":["29",0]}}}
    """

    static let upscale = """
    {"1":{"class_type":"LoadImage","inputs":{"image":"x.png"}},
     "2":{"class_type":"UpscaleModelLoader","inputs":{"model_name":"4x.safetensors"}},
     "3":{"class_type":"ImageUpscaleWithModel","inputs":{"upscale_model":["2",0],"image":["1",0]}},
     "5":{"class_type":"SaveImage","inputs":{"images":["3",0],"filename_prefix":"up"}}}
    """

    static func workflow(_ text: String) -> ComfyWorkflow { ComfyWorkflow(json: Data(text.utf8)) }

    static func inputs(_ data: Data, _ node: String) -> [String: Any] {
        let object = try! JSONSerialization.jsonObject(with: data) as! [String: Any]
        return (object[node] as? [String: Any])?["inputs"] as? [String: Any] ?? [:]
    }
}

final class ComfyWorkflowTests: XCTestCase {
    func testTextToPictureIsReadFromTheWiring() throws {
        let workflow = Fixture.workflow(Fixture.generate)
        XCTAssertEqual(workflow.kind, .generate)
        XCTAssertEqual(workflow.promptSlots, [.init(node: "5", input: "text")])
        XCTAssertEqual(workflow.seedSlots, [.init(node: "8", input: "seed")])
        XCTAssertEqual(workflow.sizeNodes, ["7"])
        XCTAssertEqual(workflow.outputNode, "10")
        XCTAssertEqual(workflow.modelName, "z_image_turbo_bf16")

        let filled = try workflow.filled(prompt: "a lighthouse", seed: 7, width: 1344, height: 768, images: [])
        XCTAssertEqual(Fixture.inputs(filled, "5")["text"] as? String, "a lighthouse")
        XCTAssertEqual(Fixture.inputs(filled, "8")["seed"] as? Int, 7)
        XCTAssertEqual(Fixture.inputs(filled, "7")["width"] as? Int, 1344)
        XCTAssertEqual(Fixture.inputs(filled, "7")["height"] as? Int, 768)
        // Everything the user tuned stays as they left it.
        XCTAssertEqual(Fixture.inputs(filled, "8")["steps"] as? Int, 8)
    }

    func testAnEditKeepsItsStyleLineAndLeavesTheSizeToThePicture() throws {
        let workflow = Fixture.workflow(Fixture.edit)
        XCTAssertEqual(workflow.kind, .edit)
        XCTAssertEqual(workflow.imageNodes, ["4"])
        XCTAssertEqual(workflow.promptSlots, [.init(node: "8", input: "value")])
        XCTAssertEqual(workflow.seedSlots, [.init(node: "18", input: "noise_seed")])
        XCTAssertTrue(workflow.sizeNodes.isEmpty, "a size wired to the picture is not a size the app sets")

        let filled = try workflow.filled(prompt: "make the coat red", seed: 9, width: 1024, height: 1024,
                                         images: ["directors-chair/in.png"])
        XCTAssertEqual(Fixture.inputs(filled, "8")["value"] as? String, "make the coat red")
        XCTAssertEqual(Fixture.inputs(filled, "9")["value"] as? String, "keep everything else")
        XCTAssertEqual(Fixture.inputs(filled, "4")["image"] as? String, "directors-chair/in.png")
        XCTAssertNotNil(Fixture.inputs(filled, "15")["width"] as? [Any])
    }

    func testUnusedExtraPicturesAreDisconnected() throws {
        let workflow = Fixture.workflow(Fixture.multiReference)
        XCTAssertEqual(workflow.kind, .edit)
        XCTAssertEqual(workflow.pictureSlots, 3)
        XCTAssertEqual(workflow.promptSlots, [.init(node: "11", input: "prompt")], "the empty negative text is not the prompt")

        let two = try workflow.filled(prompt: "p", seed: 1, width: nil, height: nil, images: ["a", "b"])
        let encode = Fixture.inputs(two, "11")
        XCTAssertNotNil(encode["image2"])
        XCTAssertNil(encode["image3"], "the third picture's link is removed")
        XCTAssertTrue(Fixture.inputs(two, "8").isEmpty, "and so is its node")
        XCTAssertEqual(Fixture.inputs(two, "7")["image"] as? String, "b")
    }

    func testARequiredPictureSlotGetsTheFirstPictureAgain() throws {
        // Both LoadImage nodes feed inputs that cannot be left empty.
        let text = Fixture.edit.replacingOccurrences(
            of: "\"6\":{\"class_type\":\"GetImageSize\",\"inputs\":{\"image\":[\"4\",0]}}",
            with: "\"5\":{\"class_type\":\"LoadImage\",\"inputs\":{\"image\":\"other.png\"}},\"6\":{\"class_type\":\"GetImageSize\",\"inputs\":{\"image\":[\"5\",0]}}")
        let workflow = Fixture.workflow(text)
        XCTAssertEqual(workflow.pictureSlots, 2)
        let filled = try workflow.filled(prompt: "p", seed: 1, width: nil, height: nil, images: ["only.png"])
        XCTAssertEqual(Fixture.inputs(filled, "5")["image"] as? String, "only.png")
    }

    func testTheLastOfTwoSavesIsTheResultAndBothStagesGetThePrompt() {
        let workflow = Fixture.workflow(Fixture.twoStage)
        XCTAssertEqual(workflow.kind, .edit)
        XCTAssertEqual(workflow.outputNode, "30")
        XCTAssertEqual(Set(workflow.promptSlots.map(\.node)), ["8", "26"])
        XCTAssertFalse(workflow.promptSlots.contains { $0.node == "9" }, "negative text is never overwritten")
    }

    func testADualGuiderAndABasicGuiderAreSamplersToo() {
        let dual = Fixture.edit
            .replacingOccurrences(of: "\"CFGGuider\"", with: "\"DualCFGGuider\"")
            .replacingOccurrences(of: "\"positive\":[\"13\",0],\"negative\":[\"14\",0]",
                                  with: "\"cond1\":[\"13\",0],\"cond2\":[\"14\",0],\"negative\":[\"12\",0]")
        XCTAssertEqual(Fixture.workflow(dual).promptSlots, [.init(node: "8", input: "value")])
        let basic = Fixture.edit
            .replacingOccurrences(of: "\"CFGGuider\"", with: "\"BasicGuider\"")
            .replacingOccurrences(of: "\"positive\":[\"13\",0],\"negative\":[\"14\",0]", with: "\"conditioning\":[\"13\",0]")
        XCTAssertEqual(Fixture.workflow(basic).kind, .edit)
    }

    // MARK: Reference pictures beyond the one input the workflow was drawn with

    func testAReferenceLatentWorkflowTakesFourPicturesByChaining() throws {
        let workflow = Fixture.workflow(Fixture.edit)
        XCTAssertEqual(workflow.pictureSlots, 4)
        let filled = try workflow.filled(prompt: "p", seed: 1, width: 1344, height: 768,
                                         images: ["place.png", "noor.png", "lamp.png"], compose: true)
        let object = try XCTUnwrap(JSONSerialization.jsonObject(with: filled) as? [String: Any])
        func node(_ id: String) -> [String: Any] { Fixture.inputs(filled, id) }
        func kind(_ id: String) -> String { (object[id] as? [String: Any])?["class_type"] as? String ?? "" }
        func target(_ value: Any?) -> String { ((value as? [Any])?.first as? String) ?? "" }

        let loads = object.keys.filter { kind($0) == "LoadImage" }
        XCTAssertEqual(Set(loads.map { node($0)["image"] as? String }), ["place.png", "noor.png", "lamp.png"])
        XCTAssertEqual(object.keys.filter { kind($0) == "VAEEncode" }.count, 3)
        XCTAssertEqual(object.keys.filter { kind($0) == "ReferenceLatent" }.count, 6, "three per branch, positive and negative")

        // The guider reads the end of each chain; walking back passes all three pictures.
        for (input, original) in [("positive", "13"), ("negative", "14")] {
            var current = target(node("19")[input])
            var seen: [String] = []
            while kind(current) == "ReferenceLatent" {
                let encode = target(node(current)["latent"])
                seen.append(node(target(node(encode)["pixels"]))["image"] as? String ?? "")
                if current == original { break }
                current = target(node(current)["conditioning"])
            }
            XCTAssertEqual(seen, ["lamp.png", "noor.png", "place.png"], input)
            XCTAssertEqual(current, original)
        }
        // Composing: the size no longer follows the first picture.
        XCTAssertEqual(node("15")["width"] as? Int, 1344)
        XCTAssertEqual(node("15")["height"] as? Int, 768)
    }

    func testAnEditKeepsTheSizeWiredToThePicture() throws {
        let filled = try Fixture.workflow(Fixture.edit).filled(prompt: "p", seed: 1, width: 1344, height: 768,
                                                               images: ["a.png", "b.png"], compose: false)
        XCTAssertNotNil(Fixture.inputs(filled, "15")["width"] as? [Any])
    }

    func testAQwenWorkflowTakesThreePicturesThroughItsEncoder() throws {
        // One picture, scaled, into image1 of the positive encoder; the sampler starts from the encoded picture.
        let text = """
        {"4":{"class_type":"CLIPLoader","inputs":{"clip_name":"qwen.safetensors"}},
         "5":{"class_type":"VAELoader","inputs":{"vae_name":"vae.safetensors"}},
         "6":{"class_type":"LoadImage","inputs":{"image":"a.png"}},
         "7":{"class_type":"ImageScaleToTotalPixels","inputs":{"image":["6",0],"megapixels":0.45}},
         "8":{"class_type":"TextEncodeQwenImageEditPlus","inputs":{"clip":["4",0],"vae":["5",0],"image1":["7",0],"prompt":"old"}},
         "9":{"class_type":"TextEncodeQwenImageEditPlus","inputs":{"clip":["4",0],"prompt":""}},
         "10":{"class_type":"VAEEncode","inputs":{"pixels":["7",0],"vae":["5",0]}},
         "11":{"class_type":"KSampler","inputs":{"model":["4",0],"positive":["8",0],"negative":["9",0],"latent_image":["10",0],"seed":1,"denoise":1.0}},
         "12":{"class_type":"VAEDecode","inputs":{"samples":["11",0],"vae":["5",0]}},
         "13":{"class_type":"SaveImage","inputs":{"images":["12",0]}}}
        """
        let workflow = Fixture.workflow(text)
        XCTAssertEqual(workflow.pictureSlots, 3)
        let filled = try workflow.filled(prompt: "p", seed: 1, width: 1024, height: 576,
                                         images: ["a.png", "b.png", "c.png", "d.png"], compose: true)
        let object = try XCTUnwrap(JSONSerialization.jsonObject(with: filled) as? [String: Any])
        let encoder = Fixture.inputs(filled, "8")
        for (key, name) in [("image2", "b.png"), ("image3", "c.png")] {
            let scale = try XCTUnwrap((encoder[key] as? [Any])?.first as? String, key)
            XCTAssertEqual((object[scale] as? [String: Any])?["class_type"] as? String, "ImageScaleToTotalPixels")
            let load = try XCTUnwrap((Fixture.inputs(filled, scale)["image"] as? [Any])?.first as? String)
            XCTAssertEqual(Fixture.inputs(filled, load)["image"] as? String, name)
            XCTAssertEqual(Fixture.inputs(filled, scale)["megapixels"] as? Double, 0.45)
        }
        XCTAssertNil(encoder["image4"], "a fourth picture is left out")
        XCTAssertNil(Fixture.inputs(filled, "9")["image2"], "the negative encoder had no picture and gets none")
        // Composing: the sampler starts from an empty picture of the asked size.
        let start = try XCTUnwrap((Fixture.inputs(filled, "11")["latent_image"] as? [Any])?.first as? String)
        XCTAssertEqual((object[start] as? [String: Any])?["class_type"] as? String, "EmptySD3LatentImage")
        XCTAssertEqual(Fixture.inputs(filled, start)["width"] as? Int, 1024)
        XCTAssertEqual(Fixture.inputs(filled, start)["height"] as? Int, 576)
    }

    func testAMultiLatentWorkflowTakesMorePicturesOnTheSameNode() throws {
        let text = """
        {"1":{"class_type":"UNETLoader","inputs":{"unet_name":"flux3.safetensors"}},
         "4":{"class_type":"LoadImage","inputs":{"image":"a.png"}},
         "8":{"class_type":"CLIPTextEncode","inputs":{"text":"old"}},
         "9":{"class_type":"ConditioningZeroOut","inputs":{"conditioning":["8",0]}},
         "10":{"class_type":"ReferenceMultiLatent","inputs":{"resolution":"resize","resolution.megapixels":1.0,"images.image0":["4",0],"positive":["8",0],"negative":["9",0]}},
         "11":{"class_type":"KSampler","inputs":{"seed":1,"denoise":1.0,"model":["1",0],"positive":["10",0],"negative":["10",1],"latent_image":["10",2]}},
         "12":{"class_type":"VAEDecode","inputs":{"samples":["11",0]}},
         "13":{"class_type":"SaveImage","inputs":{"images":["12",0]}}}
        """
        let workflow = Fixture.workflow(text)
        XCTAssertEqual(workflow.pictureSlots, 4)
        XCTAssertEqual(workflow.promptSlots, [.init(node: "8", input: "text")])
        let filled = try workflow.filled(prompt: "p", seed: 1, width: nil, height: nil, images: ["a.png", "b.png"])
        let second = try XCTUnwrap((Fixture.inputs(filled, "10")["images.image1"] as? [Any])?.first as? String)
        XCTAssertEqual(Fixture.inputs(filled, second)["image"] as? String, "b.png")
        XCTAssertNil(Fixture.inputs(filled, "10")["images.image2"])
        // Several references share about one megapixel; one keeps the workflow's size.
        XCTAssertEqual(Fixture.inputs(filled, "10")["resolution.megapixels"] as? Double, 0.5)
        let four = try workflow.filled(prompt: "p", seed: 1, width: nil, height: nil, images: ["a.png", "b.png", "c.png", "d.png"])
        XCTAssertEqual(Fixture.inputs(four, "10")["resolution.megapixels"] as? Double, 0.25)
        let one = try workflow.filled(prompt: "p", seed: 1, width: nil, height: nil, images: ["a.png"])
        XCTAssertEqual(Fixture.inputs(one, "10")["resolution.megapixels"] as? Double, 1.0)
    }

    func testReferenceSizeIsSharedAndNeverRaised() {
        XCTAssertEqual(ComfyWorkflow.referenceMegapixels(1.0, pictures: 1), 1.0)
        XCTAssertEqual(ComfyWorkflow.referenceMegapixels(1.0, pictures: 3), 0.33)
        XCTAssertEqual(ComfyWorkflow.referenceMegapixels(0.2, pictures: 4), 0.2)
        XCTAssertEqual(ComfyWorkflow.referenceMegapixels(2.0, pictures: 8), 0.25)
    }

    func testAWorkflowAlreadyDrawnWithSeveralPicturesIsNotExtended() {
        XCTAssertEqual(Fixture.workflow(Fixture.multiReference).pictureSlots, 3)
        XCTAssertEqual(Fixture.workflow(Fixture.generate).pictureSlots, 0)
    }

    func testTheLegendSaysWhatEachPictureIs() {
        let legend = ComfyImageEngine.legend(for: ["location:Harbour", "character:Noor", "prop:Brass lamp", ""])
        XCTAssertTrue(legend.hasPrefix("Use the attached pictures only for likeness"))
        XCTAssertTrue(legend.contains("The first picture is the location Harbour"))
        XCTAssertTrue(legend.contains("The second picture is Noor"))
        XCTAssertTrue(legend.contains("The third picture is the prop Brass lamp: keep its exact design."))
        XCTAssertEqual(ComfyImageEngine.legend(for: []), "")
        XCTAssertEqual(ComfyImageEngine.legend(for: [""]), "")
    }

    // MARK: New pictures from an editing workflow

    func testAReferenceLatentWorkflowMakesANewPictureFromTextAlone() throws {
        let workflow = Fixture.workflow(Fixture.edit)
        XCTAssertTrue(workflow.makesNewPictures)
        let filled = try workflow.filled(prompt: "a harbour at dawn", seed: 3, width: 1344, height: 768, images: [])
        let object = try XCTUnwrap(JSONSerialization.jsonObject(with: filled) as? [String: Any])
        func kinds() -> [String] { object.values.compactMap { ($0 as? [String: Any])?["class_type"] as? String } }
        XCTAssertFalse(kinds().contains("LoadImage"), "no picture goes in")
        XCTAssertFalse(kinds().contains("ReferenceLatent"))
        XCTAssertFalse(kinds().contains("VAEEncode"))
        XCTAssertFalse(kinds().contains("GetImageSize"))
        // The guider reads the text conditioning directly.
        XCTAssertEqual((Fixture.inputs(filled, "19")["positive"] as? [Any])?.first as? String, "11")
        XCTAssertEqual((Fixture.inputs(filled, "19")["negative"] as? [Any])?.first as? String, "12")
        XCTAssertEqual(Fixture.inputs(filled, "15")["width"] as? Int, 1344)
        XCTAssertEqual(Fixture.inputs(filled, "15")["height"] as? Int, 768)
        XCTAssertEqual(Fixture.inputs(filled, "8")["value"] as? String, "a harbour at dawn")
        XCTAssertEqual(Fixture.inputs(filled, "9")["value"] as? String, "keep everything else", "the user's style line stays")
        XCTAssertNotNil(object["22"], "the picture is still saved")
    }

    func testAMultiReferenceEncoderWorkflowMakesANewPictureFromTextAlone() throws {
        let workflow = Fixture.workflow(Fixture.multiReference)
        XCTAssertTrue(workflow.makesNewPictures)
        let filled = try workflow.filled(prompt: "p", seed: 1, width: 1024, height: 576, images: [])
        let object = try XCTUnwrap(JSONSerialization.jsonObject(with: filled) as? [String: Any])
        let encoder = Fixture.inputs(filled, "11")
        XCTAssertNil(encoder["image1"]); XCTAssertNil(encoder["image2"]); XCTAssertNil(encoder["image3"])
        XCTAssertEqual(encoder["prompt"] as? String, "p")
        let start = try XCTUnwrap((Fixture.inputs(filled, "13")["latent_image"] as? [Any])?.first as? String)
        XCTAssertEqual((object[start] as? [String: Any])?["class_type"] as? String, "EmptySD3LatentImage")
        XCTAssertEqual(Fixture.inputs(filled, start)["width"] as? Int, 1024)
        XCTAssertFalse(object.values.contains { ($0 as? [String: Any])?["class_type"] as? String == "LoadImage" })
    }

    func testAMultiLatentWorkflowGetsAnEmptyPictureOfTheAskedSize() throws {
        let text = """
        {"1":{"class_type":"UNETLoader","inputs":{"unet_name":"flux3-image-klein-bf16.safetensors"}},
         "4":{"class_type":"LoadImage","inputs":{"image":"a.png"}},
         "8":{"class_type":"CLIPTextEncode","inputs":{"text":"old"}},
         "9":{"class_type":"ConditioningZeroOut","inputs":{"conditioning":["8",0]}},
         "10":{"class_type":"ReferenceMultiLatent","inputs":{"resolution":"resize","resolution.megapixels":1.0,"images.image0":["4",0],"positive":["8",0],"negative":["9",0]}},
         "11":{"class_type":"KSampler","inputs":{"seed":1,"denoise":1.0,"model":["1",0],"positive":["10",0],"negative":["10",1],"latent_image":["10",2]}},
         "12":{"class_type":"VAEDecode","inputs":{"samples":["11",0]}},
         "13":{"class_type":"SaveImage","inputs":{"images":["12",0]}}}
        """
        let workflow = Fixture.workflow(text)
        XCTAssertTrue(workflow.makesNewPictures)
        XCTAssertEqual(workflow.modelPriority, 1)
        for images in [[String](), ["place.png", "noor.png"]] {
            let filled = try workflow.filled(prompt: "p", seed: 1, width: 768, height: 1344, images: images, compose: true)
            let object = try XCTUnwrap(JSONSerialization.jsonObject(with: filled) as? [String: Any])
            let start = try XCTUnwrap((Fixture.inputs(filled, "11")["latent_image"] as? [Any])?.first as? String)
            XCTAssertEqual((object[start] as? [String: Any])?["class_type"] as? String, "EmptyLatentImage", "\(images.count) pictures")
            XCTAssertEqual(Fixture.inputs(filled, start)["height"] as? Int, 1344)
            XCTAssertEqual(Fixture.inputs(filled, "10")["images.image0"] == nil, images.isEmpty)
            XCTAssertEqual((Fixture.inputs(filled, "11")["positive"] as? [Any])?.first as? String, "10")
        }
    }

    func testAWorkflowThatOnlyTransformsAPictureDoesNotMakeNewOnes() {
        XCTAssertFalse(Fixture.workflow(Fixture.upscale).makesNewPictures)
        XCTAssertTrue(Fixture.workflow(Fixture.generate).makesNewPictures)
        // Edit then refine: the first stage can start from text, the second refines its result.
        XCTAssertTrue(Fixture.workflow(Fixture.twoStage).makesNewPictures)
    }

    func testFluxTwoThenFluxThreeComeFirst() {
        XCTAssertEqual(Fixture.workflow(Fixture.edit).modelPriority, 0)
        XCTAssertEqual(Fixture.workflow(Fixture.generate).modelPriority, 2)
        XCTAssertEqual(Fixture.workflow(Fixture.multiReference).modelPriority, 2)
    }

    func testWorkflowsTheAppCannotRunSayWhy() {
        XCTAssertEqual(Fixture.workflow(Fixture.upscale).kind, .enhance)
        let editor = Fixture.workflow("{\"nodes\":[{\"id\":1,\"type\":\"KSampler\"}],\"links\":[]}")
        XCTAssertEqual(editor.kind, .unusable)
        XCTAssertTrue(editor.problem?.contains("Export (API)") ?? false)
        XCTAssertEqual(Fixture.workflow("not json").kind, .unusable)
        XCTAssertEqual(Fixture.workflow("{\"name\":\"something else\"}").kind, .unusable)
    }

    func testExtraPictureInputs() {
        XCTAssertTrue(ComfyWorkflow.isExtraPicture("image2"))
        XCTAssertTrue(ComfyWorkflow.isExtraPicture("images.image1"))
        XCTAssertFalse(ComfyWorkflow.isExtraPicture("image1"))
        XCTAssertFalse(ComfyWorkflow.isExtraPicture("images.image0"))
        XCTAssertFalse(ComfyWorkflow.isExtraPicture("image"))
        XCTAssertFalse(ComfyWorkflow.isExtraPicture("pixels"))
    }
}

/// A folder laid out like a real installation: ComfyUI beside workflows.
private final class ComfySandbox {
    let root: URL
    let install: URL
    let workflows: URL
    let suite = "comfy-tests-\(UUID().uuidString)"
    let defaults: UserDefaults

    init(models: [String] = ["z_image_turbo_bf16.safetensors", "qwen_3_4b.safetensors", "flux_ae.safetensors",
                             "flux-2-klein-4b.safetensors", "flux2-vae.safetensors"]) throws {
        root = FileManager.default.temporaryDirectory.appendingPathComponent("comfy-\(UUID().uuidString)")
        install = root.appendingPathComponent("ComfyUI")
        workflows = root.appendingPathComponent("workflows")
        defaults = UserDefaults(suiteName: suite)!
        let files = FileManager.default
        try files.createDirectory(at: install.appendingPathComponent("models/diffusion_models"), withIntermediateDirectories: true)
        try files.createDirectory(at: install.appendingPathComponent("comfy"), withIntermediateDirectories: true)
        try files.createDirectory(at: workflows, withIntermediateDirectories: true)
        try Data().write(to: install.appendingPathComponent("main.py"))
        for model in models {
            try Data().write(to: install.appendingPathComponent("models/diffusion_models/\(model)"))
        }
        try Data(Fixture.generate.utf8).write(to: workflows.appendingPathComponent("zimage_api.json"))
        try Data(Fixture.edit.utf8).write(to: workflows.appendingPathComponent("klein_edit_api.json"))
        try Data(Fixture.multiReference.utf8).write(to: workflows.appendingPathComponent("qwen_multiref_api.json"))
        try Data(Fixture.upscale.utf8).write(to: workflows.appendingPathComponent("upscale_api.json"))
    }

    var settings: ComfySettings {
        var settings = ComfySettings(defaults: defaults)
        settings.installFolder = install.path
        settings.workflowsFolder = workflows.path
        return settings
    }

    deinit {
        try? FileManager.default.removeItem(at: root)
        defaults.removePersistentDomain(forName: suite)
    }
}

final class ComfySettingsTests: XCTestCase {
    func testAnyFolderNearTheInstallationFindsBothFolders() throws {
        let sandbox = try ComfySandbox()
        for folder in [sandbox.root, sandbox.install, sandbox.workflows] {
            let found = ComfySettings.locate(from: folder)
            XCTAssertEqual(found.install?.standardizedFileURL.path, sandbox.install.standardizedFileURL.path, folder.lastPathComponent)
            XCTAssertEqual(found.workflows?.standardizedFileURL.path, sandbox.workflows.standardizedFileURL.path, folder.lastPathComponent)
        }
        let elsewhere = ComfySettings.locate(from: FileManager.default.temporaryDirectory.appendingPathComponent("nothing-\(UUID())"))
        XCTAssertNil(elsewhere.install)
        XCTAssertNil(elsewhere.workflows)
    }

    func testTheLibrarySaysWhatEachFileIsAndWhatIsMissing() throws {
        let sandbox = try ComfySandbox()
        let entries = ComfyLibrary.workflows(in: sandbox.settings)
        XCTAssertEqual(entries.map(\.fileName), ["klein_edit_api.json", "qwen_multiref_api.json", "upscale_api.json", "zimage_api.json"])
        let byName = Dictionary(uniqueKeysWithValues: entries.map { ($0.fileName, $0) })
        XCTAssertTrue(byName["zimage_api.json"]!.isUsable)
        XCTAssertEqual(byName["zimage_api.json"]!.title, "zimage")
        XCTAssertTrue(byName["klein_edit_api.json"]!.isUsable)
        // The Qwen models are not in this installation.
        XCTAssertFalse(byName["qwen_multiref_api.json"]!.isUsable)
        XCTAssertTrue(byName["qwen_multiref_api.json"]!.summary.contains("qwen-image-edit-2511-Q4_K_M.gguf"))
        XCTAssertFalse(byName["upscale_api.json"]!.isUsable)
        XCTAssertTrue(sandbox.settings.isConfigured)
    }

    func testWithoutTheInstallationModelFilesAreNotChecked() throws {
        let sandbox = try ComfySandbox()
        var settings = sandbox.settings
        settings.installFolder = ""
        let entries = ComfyLibrary.workflows(in: settings)
        XCTAssertTrue(entries.first { $0.fileName == "qwen_multiref_api.json" }!.isUsable)
    }

    func testTheChosenWorkflowFallsBackToTheFirstThatFits() throws {
        let sandbox = try ComfySandbox()
        var settings = sandbox.settings
        XCTAssertEqual(ComfyLibrary.chosen(.edit, in: settings)?.fileName, "klein_edit_api.json")
        settings.editWorkflow = "gone.json"
        XCTAssertEqual(ComfyLibrary.chosen(.edit, in: settings)?.fileName, "klein_edit_api.json")
        settings.installFolder = ""
        settings.editWorkflow = "qwen_multiref_api.json"
        XCTAssertEqual(ComfyLibrary.chosen(.edit, in: settings)?.fileName, "qwen_multiref_api.json")
        // New pictures: every workflow that works from text is offered, FLUX 2 first.
        XCTAssertEqual(ComfyLibrary.choices(.generate, from: ComfyLibrary.workflows(in: settings)).map(\.fileName),
                       ["klein_edit_api.json", "zimage_api.json", "qwen_multiref_api.json"])
        XCTAssertEqual(ComfyLibrary.chosen(.generate, in: settings)?.fileName, "klein_edit_api.json")
        // The user's own choice wins over the order.
        settings.generateWorkflow = "zimage_api.json"
        XCTAssertEqual(ComfyLibrary.chosen(.generate, in: settings)?.fileName, "zimage_api.json")
    }

    func testSettingsSurviveASaveAndStartFromSafeDefaults() throws {
        let sandbox = try ComfySandbox()
        let fresh = ComfySettings(defaults: sandbox.defaults)
        XCTAssertEqual(fresh.serverURL, "http://127.0.0.1:8188")
        XCTAssertTrue(fresh.startWhenNeeded)
        XCTAssertTrue(fresh.unloadAfterEachPicture)
        XCTAssertFalse(fresh.isConfigured)
        var changed = sandbox.settings
        changed.pictureSize = .draft
        changed.useReferencePictures = false
        changed.launchArguments = "--reserve-vram 4"
        changed.save(to: sandbox.defaults)
        XCTAssertEqual(ComfySettings(defaults: sandbox.defaults), changed)
    }

    func testTheStartCommandIsTheOneTheUserWouldType() throws {
        let sandbox = try ComfySandbox()
        var settings = sandbox.settings
        settings.launchArguments = "--reserve-vram 8"
        settings.serverURL = "http://127.0.0.1:8190"
        let command = try ComfyServer.command(for: settings)
        XCTAssertEqual(command.arguments, ["main.py", "--listen", "127.0.0.1", "--port", "8190", "--reserve-vram", "8"])
        XCTAssertEqual(command.folder.path, sandbox.install.path)

        settings.serverURL = "http://192.168.1.20:8188"
        XCTAssertThrowsError(try ComfyServer.command(for: settings)) { error in
            XCTAssertTrue(error.localizedDescription.contains("another computer"))
        }
        settings.installFolder = ""
        XCTAssertThrowsError(try ComfyServer.command(for: settings))
    }
}

final class ComfyPlanTests: XCTestCase {
    private func picture(_ label: String) -> ReferenceImage {
        ReferenceImage(base64: Data(label.utf8).base64EncodedString(), label: label)
    }

    func testANewPictureUsesTheTextWorkflowAtTheChosenSize() throws {
        let sandbox = try ComfySandbox()
        let settings = sandbox.settings
        let entries = ComfyLibrary.workflows(in: settings)
        let plan = try ComfyImageEngine.plan(for: ImageGenerationRequest(prompt: "a harbour", provider: .comfyUI),
                                             settings: settings, entries: entries)
        XCTAssertEqual(plan.entry.fileName, "klein_edit_api.json", "FLUX 2 is preferred unless the user chose otherwise")
        XCTAssertEqual(plan.width, 1344)
        XCTAssertEqual(plan.height, 768)
        XCTAssertTrue(plan.pictures.isEmpty)
        var chosen = settings
        chosen.generateWorkflow = "zimage_api.json"
        XCTAssertEqual(try ComfyImageEngine.plan(for: ImageGenerationRequest(prompt: "a harbour", provider: .comfyUI),
                                                 settings: chosen, entries: entries).entry.fileName, "zimage_api.json")
    }

    func testSizesKeepTheShapeInMultiplesOfSixtyFour() {
        XCTAssertTrue(ComfyImageEngine.size(aspect: 1, area: 1024 * 1024) == (1024, 1024))
        XCTAssertTrue(ComfyImageEngine.size(aspect: 9.0 / 16.0, area: 1024 * 1024) == (768, 1344))
        XCTAssertTrue(ComfyImageEngine.size(aspect: 16.0 / 9.0, area: 768 * 768) == (1024, 576))
        let wide = ComfyImageEngine.size(aspect: 2.39, area: 1024 * 1024)
        XCTAssertEqual(wide.width % 64, 0)
        XCTAssertEqual(wide.height % 64, 0)
    }

    func testReferencePicturesGoThroughTheEditingWorkflowWhenAllowed() throws {
        let sandbox = try ComfySandbox()
        var settings = sandbox.settings
        let entries = ComfyLibrary.workflows(in: settings)
        let request = ImageGenerationRequest(prompt: "two people at a harbour", provider: .comfyUI,
                                             referenceImages: [picture("character:Noor"), picture("location:Harbour")])
        let with = try ComfyImageEngine.plan(for: request, settings: settings, entries: entries)
        XCTAssertEqual(with.entry.fileName, "klein_edit_api.json")
        XCTAssertEqual(with.pictures, [Data("location:Harbour".utf8), Data("character:Noor".utf8)],
                       "both pictures go, the place first")
        XCTAssertTrue(with.compose)
        XCTAssertEqual(with.width, 1344, "a new picture is drawn at the shot's shape, not the first picture's")
        XCTAssertEqual(with.height, 768)
        XCTAssertTrue(with.prompt.hasPrefix("two people at a harbour"))
        XCTAssertTrue(with.prompt.contains("The first picture is the location Harbour"))
        XCTAssertTrue(with.prompt.contains("The second picture is Noor: keep this person's face"))

        settings.useReferencePictures = false
        let without = try ComfyImageEngine.plan(for: request, settings: settings, entries: entries)
        XCTAssertEqual(without.entry.fileName, "klein_edit_api.json")
        XCTAssertTrue(without.pictures.isEmpty)
    }

    // MARK: The workflow's fixed line (28 Dec 2026: FLUX 3 drew a man into an empty office)

    /// The line the owner's photo workflows join to every prompt.
    private static let photoLine = "Keep the person's identity, face, pose, composition and everything not mentioned exactly the same. "
        + "The result must look like a real, unretouched photograph taken with a camera: natural skin with visible pores and fine lines, "
        + "realistic fabric weave and material texture, soft natural lighting with true shadows and highlights, shallow depth of field, "
        + "subtle film grain, true-to-life colors. No smoothing, no airbrushing, not a painting, not CGI, not an illustration."

    func testANewPictureKeepsOnlyTheLookOfTheFixedLine() {
        let withPeople = ComfyWorkflow.lookOnly(Self.photoLine, people: true)
        XCTAssertFalse(withPeople.contains("Keep the person"), "an instruction to an editor has nothing to keep in a new picture")
        XCTAssertFalse(withPeople.contains("composition"))
        XCTAssertTrue(withPeople.hasPrefix("The result must look like a real, unretouched photograph taken with a camera: natural skin"))
        XCTAssertTrue(withPeople.hasSuffix("not a painting, not CGI, not an illustration."))

        let empty = ComfyWorkflow.lookOnly(Self.photoLine, people: false)
        XCTAssertEqual(empty, "The result must look like a real, unretouched photograph taken with a camera: "
            + "realistic fabric weave and material texture, soft natural lighting with true shadows and highlights, "
            + "shallow depth of field, subtle film grain, true-to-life colors. "
            + "No smoothing, no airbrushing, not a painting, not CGI, not an illustration.",
                       "a place with nobody in it is not told about skin")
        XCTAssertEqual(ComfyWorkflow.lookOnly("keep everything else", people: true), "")
        XCTAssertEqual(ComfyWorkflow.lookOnly("Photorealistic, 35mm film still.", people: false), "Photorealistic, 35mm film still.")
        XCTAssertEqual(ComfyWorkflow.lookOnly("Natural skin and real pores. Film grain.", people: false), "Film grain.")
    }

    func testTheFixedLineIsWholeForAnEditAndOnlyItsLookForANewPicture() throws {
        let text = Fixture.edit.replacingOccurrences(of: "keep everything else", with: Self.photoLine)
        let workflow = Fixture.workflow(text)
        XCTAssertEqual(workflow.fixedSlots, [.init(node: "9", input: "value")])
        XCTAssertEqual(workflow.promptSlots, [.init(node: "8", input: "value")], "the prompt still goes in the first half")

        let edited = try workflow.filled(prompt: "make the coat red", seed: 1, width: nil, height: nil, images: ["in.png"])
        XCTAssertEqual(Fixture.inputs(edited, "9")["value"] as? String, Self.photoLine, "an edit keeps the line as the workflow has it")

        let composed = try workflow.filled(prompt: "an empty office", seed: 1, width: 1344, height: 768, images: ["place.png"],
                                           compose: true, fixedLine: .lookOnly(people: false))
        let line = try XCTUnwrap(Fixture.inputs(composed, "9")["value"] as? String)
        XCTAssertFalse(line.contains("person"))
        XCTAssertFalse(line.contains("skin"))
        XCTAssertTrue(line.contains("unretouched photograph"))
        XCTAssertEqual(Fixture.inputs(composed, "8")["value"] as? String, "an empty office")

        let fromText = try workflow.filled(prompt: "a woman, portrait", seed: 1, width: 1024, height: 1024, images: [],
                                           fixedLine: .lookOnly(people: true))
        let portrait = try XCTUnwrap(Fixture.inputs(fromText, "9")["value"] as? String)
        XCTAssertFalse(portrait.contains("Keep the person"))
        XCTAssertTrue(portrait.contains("natural skin"))
        XCTAssertTrue(Fixture.workflow(Fixture.generate).fixedSlots.isEmpty, "a prompt typed straight into the encoder has no fixed line")
    }

    func testAPlaceAndAPropAreAskedForWithNobodyInThem() throws {
        let sandbox = try ComfySandbox()
        let settings = sandbox.settings
        let entries = ComfyLibrary.workflows(in: settings)
        func plan(_ purpose: VisualPurpose?, pictures: [ReferenceImage] = [], edit: Bool = false) throws -> ComfyImageEngine.Plan {
            var request = ImageGenerationRequest(prompt: "the picture", provider: .comfyUI, referenceImages: pictures)
            request.brief = purpose.map { VisualBrief(purpose: $0, subject: "the picture") }
            if edit {
                request.referenceImageBase64 = Data("the picture".utf8).base64EncodedString()
                request.isEdit = true
            }
            return try ComfyImageEngine.plan(for: request, settings: settings, entries: entries)
        }
        let place = try plan(.location)
        XCTAssertEqual(place.fixedLine, .lookOnly(people: false))
        XCTAssertTrue(place.prompt.hasSuffix("there are no people anywhere in the picture."))
        // A place at another time of day is drawn from its own main picture.
        let night = try plan(.location, pictures: [picture("location:Bureau")])
        XCTAssertEqual(night.fixedLine, .lookOnly(people: false))
        XCTAssertTrue(night.prompt.contains("there are no people anywhere in the picture."))
        XCTAssertTrue(night.prompt.contains("The first picture is the location Bureau"))

        let prop = try plan(.prop)
        XCTAssertEqual(prop.fixedLine, .lookOnly(people: false))
        XCTAssertTrue(prop.prompt.contains("no people and no hands"))

        XCTAssertEqual(try plan(.character).fixedLine, .lookOnly(people: true))
        XCTAssertEqual(try plan(.character).prompt, "the picture")
        XCTAssertEqual(try plan(.costume, pictures: [picture("character:Noor")]).fixedLine, .lookOnly(people: true))
        XCTAssertEqual(try plan(.shot, pictures: [picture("location:Harbour"), picture("character:Noor")]).fixedLine,
                       .lookOnly(people: true))
        XCTAssertEqual(try plan(.shot, pictures: [picture("location:Harbour"), picture("prop:Lantern")]).fixedLine,
                       .lookOnly(people: false), "an insert of a lantern on a table: nobody's picture went with it")
        XCTAssertEqual(try plan(.shot).fixedLine, .lookOnly(people: true), "a shot that says nothing either way may hold people")
        XCTAssertEqual(try plan(nil).fixedLine, .lookOnly(people: true))
        XCTAssertEqual(try plan(.shot, pictures: [picture("location:Harbour"), picture("shot:Shot 4")]).fixedLine,
                       .lookOnly(people: true), "another shot of the scene may have its cast in it")

        // The Prop Shop asks without saying what the picture is of; its words say it.
        let shop = try ComfyImageEngine.plan(
            for: ImageGenerationRequest(prompt: "Professional film-production prop concept image: Lantern. Brass.",
                                        provider: .comfyUI),
            settings: settings, entries: entries)
        XCTAssertEqual(shop.fixedLine, .lookOnly(people: false))
        XCTAssertTrue(shop.prompt.hasSuffix("no people and no hands."))

        let edit = try plan(.edit, edit: true)
        XCTAssertEqual(edit.fixedLine, .whole, "editing a picture is what the workflow's line was written for")
        XCTAssertEqual(edit.prompt, "the picture")
    }

    // MARK: A person's turned views (29 Dec 2026: both profiles came out as the front portrait)

    func testATurnedViewOfAPersonIsSaidFirstAndLastInWhatTheCameraSees() throws {
        let sandbox = try ComfySandbox()
        let settings = sandbox.settings
        let entries = ComfyLibrary.workflows(in: settings)
        let words = "Character reference, front-facing portrait: a 36-year-old woman.\n\nSame person as the reference image, exact left profile, identical appearance and lighting."
        // As the surfaces ask: the person's front portrait attached, the angle as the brief's framing.
        func plan(_ angle: String, portrait: Bool = true) throws -> ComfyImageEngine.Plan {
            var request = ImageGenerationRequest(prompt: words, provider: .comfyUI)
            if portrait { request.referenceImageBase64 = Data("front".utf8).base64EncodedString() }
            request.brief = VisualBrief(purpose: .character, subject: "a 36-year-old woman",
                                        framing: StoryboardSubjects.characterFraming(angle: angle))
            return try ComfyImageEngine.plan(for: request, settings: settings, entries: entries)
        }
        let expected: [(angle: String, first: String, last: String)] = [
            ("profile_left", "Side view of the head and shoulders, in profile:", "facing the left edge of the frame, not a front view."),
            ("profile_right", "Side view of the head and shoulders, in profile:", "facing the right edge of the frame, not a front view."),
            ("three_quarter_left", "Three-quarter view of the head and shoulders:", "toward the left edge of the frame, not a front view."),
            ("three_quarter_right", "Three-quarter view of the head and shoulders:", "toward the right edge of the frame, not a front view."),
            ("back", "Back view of the head and shoulders:", "the face is not visible."),
        ]
        for (angle, first, last) in expected {
            for portrait in [true, false] {
                let made = try plan(angle, portrait: portrait)
                XCTAssertTrue(made.prompt.hasPrefix(first), "\(angle): \(made.prompt.prefix(80))")
                XCTAssertTrue(made.prompt.hasSuffix(last), "\(angle): \(made.prompt.suffix(80))")
                XCTAssertTrue(made.prompt.contains(words), "the person's own words stay whole")
                XCTAssertEqual(made.compose, portrait)
                XCTAssertEqual(made.fixedLine, .lookOnly(people: true))
            }
        }
        XCTAssertTrue(try plan("profile_right").prompt.contains("to face the right edge of the frame"))
        // The front portrait is asked for as before.
        XCTAssertEqual(try plan("base").prompt, words)
        XCTAssertEqual(try plan("front", portrait: false).prompt, words)

        // Only a person's own picture: a costume's back view and a shot keep their words.
        var costume = ImageGenerationRequest(prompt: "the costume", provider: .comfyUI)
        costume.brief = VisualBrief(purpose: .costume, subject: "a coat", framing: StoryboardSubjects.costumeFraming(angle: "back"))
        XCTAssertEqual(try ComfyImageEngine.plan(for: costume, settings: settings, entries: entries).prompt, "the costume")
        var shot = ImageGenerationRequest(prompt: "the shot", provider: .comfyUI)
        shot.brief = VisualBrief(purpose: .shot, subject: "a quay", framing: "profile shot, at eye level")
        XCTAssertFalse(try ComfyImageEngine.plan(for: shot, settings: settings, entries: entries).prompt.contains("Side view of the head"))

        // An edit of a person's picture is never reworded.
        var edit = ImageGenerationRequest(prompt: "remove the scarf", provider: .comfyUI)
        edit.referenceImageBase64 = Data("front".utf8).base64EncodedString()
        edit.isEdit = true
        edit.brief = VisualBrief(purpose: .character, subject: "a woman", framing: StoryboardSubjects.characterFraming(angle: "profile_left"))
        XCTAssertEqual(try ComfyImageEngine.plan(for: edit, settings: settings, entries: entries).prompt, "remove the scarf")
    }

    // MARK: A shot's words for ComfyUI (28 Dec 2026: the scene's costume never reached the model)

    func testAShotCarriesItsCastAndWardrobeInWordsAndItsOwnPictureList() throws {
        let sandbox = try ComfySandbox()
        let settings = sandbox.settings
        let entries = ComfyLibrary.workflows(in: settings)
        let cloud = "You are given 4 reference image(s) that define the visual identity of this shot. You MUST faithfully reproduce the appearance of each element shown:\n"
            + "- Image 1 is the LOCATION seen from its camera angle \"Harbour / From the quay\". Match it.\n"
            + "- Image 2 is character Noor. Match their face.\n"
            + "- Image 3 is the costume \"Oilskins\" worn by Noor. Match the clothing.\n"
            + "- Image 4 is the prop \"Lantern\". Match its exact design.\n"
            + "Cinematic film still, professional cinematography. CU shot. Noor lifts the lantern."
        var request = ImageGenerationRequest(
            prompt: cloud, provider: .comfyUI,
            referenceImages: [picture("character:Noor"), picture("costume:Noor:Oilskins"), picture("prop:Lantern"),
                              picture("angle:Harbour / From the quay")])
        request.brief = VisualBrief(purpose: .shot, subject: "Noor lifts the lantern. Setting: Harbour, night. "
            + "One person in the frame: Noor: adult female, wearing Oilskins (yellow oilskin coat, black sea boots)")
        let plan = try ComfyImageEngine.plan(for: request, settings: settings, entries: entries)

        XCTAssertEqual(plan.pictures, [Data("angle:Harbour / From the quay".utf8), Data("character:Noor".utf8), Data("prop:Lantern".utf8)],
                       "the place comes first, as a plain location picture does; the costume sheet is not sent")
        XCTAssertFalse(plan.prompt.contains("You are given"), "the cloud list numbers pictures that are not sent")
        XCTAssertFalse(plan.prompt.contains("Image 3"))
        XCTAssertTrue(plan.prompt.hasPrefix("Cinematic film still, professional cinematography. CU shot. Noor lifts the lantern."))
        XCTAssertTrue(plan.prompt.contains("One person in the frame: Noor: adult female, wearing Oilskins (yellow oilskin coat, black sea boots)"))
        XCTAssertTrue(plan.prompt.contains("The first picture is the location seen from its camera angle Harbour / From the quay: "
            + "frame the new picture from this same viewpoint"))
        XCTAssertTrue(plan.prompt.contains("The second picture is Noor: keep this person's face, hair, skin and build exactly. "
            + "Dress Noor as the text says, not as in this picture."))
        XCTAssertTrue(plan.prompt.contains("The third picture is the prop Lantern: keep its exact design."))

        // The framing in words leads the prompt and has the last word after the pictures are named.
        request.brief?.framing = "close-up, the face fills the frame, at eye level."
        let framed = try ComfyImageEngine.plan(for: request, settings: settings, entries: entries)
        XCTAssertTrue(framed.prompt.hasPrefix("Close-up, the face fills the frame, at eye level. Cinematic film still"))
        XCTAssertTrue(framed.prompt.hasSuffix("The place is where the scene happens; the framing is this: close-up, the face fills the frame, at eye level."))

        // A composition sketch keeps the list its own instruction is in.
        var sketched = request
        sketched.referenceImages?.append(picture("sketch:Shot 4"))
        XCTAssertTrue(try ComfyImageEngine.plan(for: sketched, settings: settings, entries: entries).prompt.contains("You are given 4 reference image(s)"))

        // Nothing said about clothes: the portrait is all there is to go by.
        request.brief = VisualBrief(purpose: .shot, subject: "Noor lifts the lantern. One person in the frame: Noor: adult female")
        XCTAssertFalse(try ComfyImageEngine.plan(for: request, settings: settings, entries: entries).prompt.contains("Dress Noor"))
        request.brief = nil
        let plain = try ComfyImageEngine.plan(for: request, settings: settings, entries: entries)
        XCTAssertFalse(plain.prompt.contains("in the frame"))
        XCTAssertFalse(plain.prompt.contains("Dress Noor"))
    }

    func testOnlyAListOfTheKnownShapeIsTakenOut() {
        XCTAssertEqual(ComfyImageEngine.withoutPictureList("a harbour at night"), "a harbour at night")
        XCTAssertEqual(ComfyImageEngine.withoutPictureList("You are given 1 reference image(s) that define it:\n- Image 1 is the LOCATION (Harbour).\n\nThe shot."),
                       "The shot.")
        // As the app writes it: the shot's words start on the line after the list.
        XCTAssertEqual(ComfyImageEngine.withoutPictureList("You are given 2 reference image(s) that define it:\n- Image 1 is the LOCATION (Harbour).\n- Image 2 is character Noor.\nThe shot.\nIts second line."),
                       "The shot.\nIts second line.")
        let onlyAList = "You are given 1 reference image(s) that define it:\n- Image 1 is the LOCATION (Harbour)."
        XCTAssertEqual(ComfyImageEngine.withoutPictureList(onlyAList), onlyAList, "a prompt is never emptied")
        XCTAssertEqual(ComfyImageEngine.legend(for: ["character:Noor"], dressedByText: true),
                       "Use the attached pictures only for likeness and make one new picture of the scene described above. "
                       + "The first picture is Noor: keep this person's face, hair, skin and build exactly. Dress Noor as the text says, not as in this picture.")
    }

    func testAnEditNeverBecomesAFreshPicture() throws {
        let sandbox = try ComfySandbox()
        var settings = sandbox.settings
        settings.useReferencePictures = false
        let entries = ComfyLibrary.workflows(in: settings)
        let source = Data("the picture".utf8)
        let edit = ImageGenerationRequest(prompt: "remove the car", provider: .comfyUI,
                                          referenceImageBase64: source.base64EncodedString(), isEdit: true)
        let plan = try ComfyImageEngine.plan(for: edit, settings: settings, entries: entries)
        XCTAssertEqual(plan.entry.fileName, "klein_edit_api.json")
        XCTAssertEqual(plan.pictures, [source])
        XCTAssertFalse(plan.compose, "an edit keeps the picture's own shape")
        XCTAssertNil(plan.width)
        XCTAssertEqual(plan.prompt, "remove the car")

        let onlyText = entries.filter { $0.workflow.kind == .generate }
        XCTAssertThrowsError(try ComfyImageEngine.plan(for: edit, settings: settings, entries: onlyText)) { error in
            XCTAssertTrue(error.localizedDescription.contains("edits a picture"))
        }
        XCTAssertThrowsError(try ComfyImageEngine.plan(for: ImageGenerationRequest(prompt: "x", provider: .comfyUI),
                                                       settings: settings, entries: []))
    }
}

// MARK: - A ComfyUI that answers from a script

private final class ComfyStub: URLProtocol, @unchecked Sendable {
    nonisolated(unsafe) static var handler: (@Sendable (URLRequest, Data) -> (Int, Data))?
    nonisolated(unsafe) static var seen: [(path: String, body: Data)] = []
    static let lock = NSLock()

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        var body = request.httpBody ?? Data()
        if let stream = request.httpBodyStream {
            stream.open()
            var buffer = [UInt8](repeating: 0, count: 65_536)
            while stream.hasBytesAvailable {
                let count = stream.read(&buffer, maxLength: buffer.count)
                if count <= 0 { break }
                body.append(buffer, count: count)
            }
            stream.close()
        }
        let path = request.url?.path ?? ""
        Self.lock.lock()
        Self.seen.append((path, body))
        let handler = Self.handler
        Self.lock.unlock()
        let (status, data) = handler?(request, body) ?? (404, Data())
        let response = HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: nil)!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: data)
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}

    static func session() -> URLSession {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [ComfyStub.self]
        return URLSession(configuration: configuration)
    }

    static func json(_ object: Any) -> Data { try! JSONSerialization.data(withJSONObject: object) }

    static func paths() -> [String] {
        lock.lock(); defer { lock.unlock() }
        return seen.map(\.path)
    }

    static func body(of path: String) -> Data? {
        lock.lock(); defer { lock.unlock() }
        return seen.last { $0.path == path }?.body
    }
}

final class ComfyEngineTests: XCTestCase {
    override func setUp() {
        ComfyStub.lock.lock(); ComfyStub.seen = []; ComfyStub.handler = nil; ComfyStub.lock.unlock()
    }

    /// A server that is up, accepts uploads and finishes run "run-1" with one picture.
    private func healthyServer(outcome: [String: Any]? = nil) {
        ComfyStub.handler = { request, _ in
            switch request.url?.path ?? "" {
            case "/system_stats": return (200, ComfyStub.json(["system": ["os": "darwin"]]))
            case "/upload/image": return (200, ComfyStub.json(["name": "in.png", "subfolder": "directors-chair", "type": "input"]))
            case "/prompt": return (200, ComfyStub.json(["prompt_id": "run-1"]))
            case "/history/run-1":
                return (200, ComfyStub.json(["run-1": outcome ?? [
                    "status": ["status_str": "success", "completed": true],
                    "outputs": ["10": ["images": [["filename": "zimage_00001_.png", "subfolder": "", "type": "output"]]],
                                "22": ["images": [["filename": "klein_00001_.png", "subfolder": "", "type": "output"]]]]
                ]]))
            case "/view": return (200, Data("PNG:\(request.url?.query ?? "")".utf8))
            case "/free", "/interrupt": return (200, Data())
            default: return (404, Data())
            }
        }
    }

    private func engine(_ sandbox: ComfySandbox) -> ComfyImageEngine {
        sandbox.settings.save(to: sandbox.defaults)
        return ComfyImageEngine(defaults: sandbox.defaults, session: ComfyStub.session(), pollSeconds: 0.01)
    }

    func testANewPictureIsQueuedFetchedAndTheModelsReleased() async throws {
        let sandbox = try ComfySandbox()
        healthyServer()
        let drawn = try await engine(sandbox).generate(ImageGenerationRequest(prompt: "a harbour at dawn", provider: .comfyUI))
        XCTAssertEqual(drawn.model, "flux-2-klein-4b")
        XCTAssertTrue(String(decoding: drawn.picture, as: UTF8.self).contains("klein_00001_.png"))
        XCTAssertEqual(ComfyStub.paths(), ["/system_stats", "/prompt", "/history/run-1", "/view", "/free"],
                       "a new picture uploads nothing")

        let sent = try XCTUnwrap(ComfyStub.body(of: "/prompt"))
        let body = try XCTUnwrap(JSONSerialization.jsonObject(with: sent) as? [String: Any])
        let graph = try XCTUnwrap(body["prompt"] as? [String: Any])
        let text = ((graph["8"] as? [String: Any])?["inputs"] as? [String: Any])?["value"] as? String
        XCTAssertEqual(text, "a harbour at dawn")
        XCTAssertNil(graph["4"], "the picture input is gone")
        XCTAssertNotNil(body["client_id"] as? String)
    }

    func testAnEditUploadsThePictureFirst() async throws {
        let sandbox = try ComfySandbox()
        healthyServer()
        let source = Data("the picture bytes".utf8)
        let drawn = try await engine(sandbox).generate(ImageGenerationRequest(
            prompt: "remove the car", provider: .comfyUI,
            referenceImageBase64: source.base64EncodedString(), isEdit: true))
        XCTAssertTrue(String(decoding: drawn.picture, as: UTF8.self).contains("klein_00001_.png"))
        XCTAssertEqual(Array(ComfyStub.paths().prefix(3)), ["/system_stats", "/upload/image", "/prompt"])
        let upload = try XCTUnwrap(ComfyStub.body(of: "/upload/image"))
        XCTAssertNotNil(upload.range(of: source))
        let sent = try XCTUnwrap(ComfyStub.body(of: "/prompt"))
        let graph = try XCTUnwrap((JSONSerialization.jsonObject(with: sent) as? [String: Any])?["prompt"] as? [String: Any])
        let image = ((graph["4"] as? [String: Any])?["inputs"] as? [String: Any])?["image"] as? String
        XCTAssertEqual(image, "directors-chair/in.png")
    }

    func testAFailedRunCarriesComfyUIsOwnReason() async throws {
        let sandbox = try ComfySandbox()
        healthyServer(outcome: ["status": ["status_str": "error", "completed": false, "messages": [
            ["execution_start", ["prompt_id": "run-1"]],
            ["execution_error", ["node_type": "KSampler", "exception_message": "MPS backend out of memory\n"]]
        ]], "outputs": [String: Any]()])
        do {
            _ = try await engine(sandbox).generate(ImageGenerationRequest(prompt: "x", provider: .comfyUI))
            XCTFail("expected a failure")
        } catch {
            XCTAssertEqual(error.localizedDescription, "ComfyUI could not make the picture. KSampler: MPS backend out of memory")
        }
        XCTAssertEqual(ComfyStub.paths().last, "/free", "memory is released after a failure too")
    }

    func testARefusedWorkflowNamesTheNodeAndTheMissingFile() {
        let reply: [String: Any] = [
            "error": ["type": "prompt_outputs_failed_validation", "message": "Prompt outputs failed validation"],
            "node_errors": ["1": ["class_type": "UNETLoader", "errors": [[
                "message": "Value not in list", "details": "unet_name: 'gone.safetensors' not in ['a.safetensors']"]]]]
        ]
        XCTAssertEqual(ComfyClient.refusal(reply, status: 400),
                       "UNETLoader: Value not in list (unet_name: 'gone.safetensors' not in ['a.safetensors'])")
        XCTAssertEqual(ComfyClient.refusal(["error": ["message": "No outputs"]], status: 400), "No outputs")
        XCTAssertEqual(ComfyClient.refusal([:], status: 500), "HTTP 500")
    }

    func testAStoppedServerIsReportedWhenTheAppMayNotStartIt() async throws {
        let sandbox = try ComfySandbox()
        var settings = sandbox.settings
        settings.startWhenNeeded = false
        settings.save(to: sandbox.defaults)
        ComfyStub.handler = { _, _ in (502, Data()) }
        let engine = ComfyImageEngine(defaults: sandbox.defaults, session: ComfyStub.session(), pollSeconds: 0.01)
        do {
            _ = try await engine.generate(ImageGenerationRequest(prompt: "x", provider: .comfyUI))
            XCTFail("expected a failure")
        } catch {
            XCTAssertTrue(error.localizedDescription.contains("not running"), error.localizedDescription)
        }
    }
}

// MARK: - Routing

private struct ScriptedComfy: ComfyImageGenerating {
    final class Log: @unchecked Sendable { var requests: [ImageGenerationRequest] = [] }
    let log = Log()
    var failure: ComfyError?

    func generate(_ request: ImageGenerationRequest) async throws -> (picture: Data, model: String) {
        log.requests.append(request)
        if let failure { throw failure }
        return (Data("comfy picture".utf8), "klein")
    }
}

final class ComfyRoutingTests: XCTestCase {
    override func tearDown() {
        AIServiceClient.comfyImageEngine = ComfyImageEngine.shared
    }

    func testComfyUIIsAnImageServiceThatNeedsNoGateway() {
        let option = AIProviderCatalog.options(for: .image).first { $0.wireId == "comfyui" }
        XCTAssertEqual(option?.displayName, "ComfyUI")
        XCTAssertNil(option?.healthKey)
        XCTAssertEqual(option?.requiresComfyUI, true)
        XCTAssertEqual(AIProvider(rawValue: "comfyui"), .comfyUI)
        XCTAssertTrue(AIProvider.comfyUI.runsLocally)
        XCTAssertTrue(AIProvider.onDevice.runsLocally)
        XCTAssertFalse(AIProvider.googleImagen.runsLocally)
        XCTAssertEqual(AIProviderCatalog.defaultOption(for: .image).wireId, "google_imagen", "the default does not move")
        for function in AIFunction.allCases where function != .image {
            XCTAssertFalse(AIProviderCatalog.options(for: function).contains { $0.wireId == "comfyui" })
        }
    }

    func testAComfyUIRequestNeverReachesTheGateway() async throws {
        let scripted = ScriptedComfy()
        AIServiceClient.comfyImageEngine = scripted
        // A client pointed at nothing: any network use would fail the call.
        let client = AIServiceClient(baseURL: "http://127.0.0.1:9")
        let response = try await client.generateImage(ImageGenerationRequest(prompt: "a harbour", provider: .comfyUI))
        XCTAssertEqual(response.images, [Data("comfy picture".utf8)])
        XCTAssertEqual(response.provider, .comfyUI)
        XCTAssertEqual(response.model, "klein")
        XCTAssertEqual(scripted.log.requests.map(\.prompt), ["a harbour"])
    }

    func testAComfyUIFailureReachesTheUserInItsOwnWords() async {
        AIServiceClient.comfyImageEngine = ScriptedComfy(failure: .notRunning("ComfyUI is not running at http://127.0.0.1:8188. Start it and try again."))
        let client = AIServiceClient(baseURL: "http://127.0.0.1:9")
        do {
            _ = try await client.generateImage(ImageGenerationRequest(prompt: "x", provider: .comfyUI))
            XCTFail("expected a failure")
        } catch {
            XCTAssertTrue(error.localizedDescription.contains("ComfyUI is not running"), error.localizedDescription)
        }
    }

    func testAMarkedUpEditGoesToComfyUIAsTheCleanPictureWithPlacesInWords() throws {
        let source = Data("clean source".utf8)
        let edit = AnnotationEdit(source: source,
                                  pins: [AnnotationPin(x: 0.25, y: 0.5, text: "make the door blue", number: 1)],
                                  context: "shot")
        let request = AnnotationEditComposer.request(for: edit, provider: .comfyUI)
        XCTAssertTrue(request.isEdit)
        XCTAssertEqual(request.referenceImageBase64, source.base64EncodedString(), "no circles are drawn on the picture")
        XCTAssertTrue(request.prompt.contains("25% across"))
        XCTAssertFalse(request.prompt.contains("circle"))
        XCTAssertTrue(request.prompt.contains("make the door blue"))
    }
}

// MARK: - A real ComfyUI (opt-in)

/// Runs against a real installation when DC_COMFY_LIVE names a folder that
/// holds ComfyUI and a workflows folder. Starts ComfyUI if it is not up,
/// draws one picture from text and then edits it, and writes both to
/// DC_COMFY_LIVE_OUT (or the temporary folder). Takes minutes.
final class ComfyLiveTests: XCTestCase {
    func testDrawThenEditOnTheRealInstallation() async throws {
        guard let path = ProcessInfo.processInfo.environment["DC_COMFY_LIVE"] else {
            throw XCTSkip("Set DC_COMFY_LIVE to a folder holding ComfyUI and its workflows.")
        }
        let environment = ProcessInfo.processInfo.environment
        let suite = "comfy-live-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let found = ComfySettings.locate(from: URL(fileURLWithPath: path))
        var settings = ComfySettings(defaults: defaults)
        settings.installFolder = try XCTUnwrap(found.install).path
        settings.workflowsFolder = try XCTUnwrap(found.workflows).path
        settings.pictureSize = .draft
        settings.generateWorkflow = environment["DC_COMFY_LIVE_GENERATE"] ?? ""
        settings.editWorkflow = environment["DC_COMFY_LIVE_EDIT"] ?? ""
        settings.save(to: defaults)
        for entry in ComfyLibrary.workflows(in: settings) {
            print("WORKFLOW \(entry.fileName) | \(entry.workflow.kind.rawValue) | usable=\(entry.isUsable) | \(entry.summary)")
        }
        let out = URL(fileURLWithPath: environment["DC_COMFY_LIVE_OUT"] ?? NSTemporaryDirectory())
        let engine = ComfyImageEngine(defaults: defaults)

        var started = Date()
        let drawn = try await engine.generate(ImageGenerationRequest(
            prompt: "Wide shot of an old stone lighthouse on a cliff at dusk, storm clouds, a small figure in a yellow raincoat on the path, cinematic film still",
            provider: .comfyUI, aspectRatio: "16:9"))
        print("DREW with \(drawn.model) in \(Int(Date().timeIntervalSince(started))) s, \(drawn.picture.count) bytes")
        try drawn.picture.write(to: out.appendingPathComponent("comfy-live-draw.png"))
        XCTAssertGreaterThan(drawn.picture.count, 50_000)
        if environment["DC_COMFY_LIVE_ONLY_DRAW"] != nil {
            try drawn.picture.write(to: out.appendingPathComponent("comfy-live-draw-\(drawn.model).png"))
            return
        }

        started = Date()
        let edited = try await engine.generate(ImageGenerationRequest(
            prompt: "Change the raincoat to bright red. Keep everything else exactly the same.",
            provider: .comfyUI, referenceImageBase64: drawn.picture.base64EncodedString(), isEdit: true))
        print("EDITED with \(edited.model) in \(Int(Date().timeIntervalSince(started))) s, \(edited.picture.count) bytes")
        try edited.picture.write(to: out.appendingPathComponent("comfy-live-edit.png"))
        XCTAssertGreaterThan(edited.picture.count, 50_000)
        // A new picture from two reference pictures, at 16:9 whatever their shapes.
        started = Date()
        let person = try await engine.generate(ImageGenerationRequest(
            prompt: "Portrait photograph of a woman in her sixties with short silver hair and round glasses, wearing a navy fisherman's sweater, plain grey background",
            provider: .comfyUI, aspectRatio: "3:4"))
        try person.picture.write(to: out.appendingPathComponent("comfy-live-person.png"))
        print("DREW the person in \(Int(Date().timeIntervalSince(started))) s")
        started = Date()
        let composed = try await engine.generate(ImageGenerationRequest(
            prompt: "Medium shot: the woman stands on the stone path in front of the lighthouse, looking out to sea, wind in her hair.",
            provider: .comfyUI, aspectRatio: "16:9",
            referenceImages: [ReferenceImage(base64: person.picture.base64EncodedString(), label: "character:Maren"),
                              ReferenceImage(base64: drawn.picture.base64EncodedString(), label: "location:Lighthouse")]))
        print("COMPOSED with \(composed.model) in \(Int(Date().timeIntervalSince(started))) s, \(composed.picture.count) bytes")
        try composed.picture.write(to: out.appendingPathComponent("comfy-live-compose.png"))
        XCTAssertGreaterThan(composed.picture.count, 50_000)
        print("STARTED HERE \(await ComfyServer.shared.startedHere)")
        await ComfyServer.shared.stop()
    }
}

/// Opt-in (DC_COMFY_LIVE): asks the real ComfyUI whether it accepts every
/// workflow in its from-text form and its several-references form. Each
/// accepted run is cancelled at once, so this checks the wiring, not the
/// pictures, in seconds.
final class ComfyLiveAcceptanceTests: XCTestCase {
    func testEveryWorkflowIsAcceptedInEachForm() async throws {
        guard let path = ProcessInfo.processInfo.environment["DC_COMFY_LIVE"] else {
            throw XCTSkip("Set DC_COMFY_LIVE to a folder holding ComfyUI and its workflows.")
        }
        let suite = "comfy-accept-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let found = ComfySettings.locate(from: URL(fileURLWithPath: path))
        var settings = ComfySettings(defaults: defaults)
        settings.installFolder = try XCTUnwrap(found.install).path
        settings.workflowsFolder = try XCTUnwrap(found.workflows).path
        try await ComfyServer.shared.ensureRunning(settings)
        let base = try XCTUnwrap(settings.baseURL)
        let client = ComfyClient(base: base)
        // A small grey picture stands in for every reference.
        let pixel = try XCTUnwrap(ImageResampler.resample(
            Data(base64Encoded: "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA60e6kgAAAABJRU5ErkJggg==")!,
            to: ImageTargetSize(width: 256, height: 256)))
        let name = try await client.upload(pixel, name: "dc-acceptance.png")

        func accepted(_ graph: Data) async -> String {
            do {
                let id = try await client.queue(graph)
                var request = URLRequest(url: base.appendingPathComponent("queue"))
                request.httpMethod = "POST"
                request.setValue("application/json", forHTTPHeaderField: "Content-Type")
                request.httpBody = try JSONSerialization.data(withJSONObject: ["delete": [id]])
                _ = try? await URLSession.shared.data(for: request)
                await client.interrupt()
                return "accepted"
            } catch {
                return "REFUSED: \(error.localizedDescription)"
            }
        }
        var refused = 0
        for entry in ComfyLibrary.workflows(in: settings) where entry.isUsable {
            let workflow = entry.workflow
            var lines: [String] = []
            if workflow.makesNewPictures {
                let outcome = await accepted(try workflow.filled(prompt: "a lighthouse", seed: 1, width: 1024, height: 576, images: []))
                lines.append("from text: \(outcome)")
                if outcome != "accepted" { refused += 1 }
            }
            if workflow.kind == .edit {
                let pictures = Array(repeating: name, count: workflow.pictureSlots)
                let edit = await accepted(try workflow.filled(prompt: "make it red", seed: 1, width: nil, height: nil, images: [name]))
                let compose = await accepted(try workflow.filled(prompt: "a lighthouse", seed: 1, width: 1024, height: 576,
                                                                 images: pictures, compose: true))
                lines.append("edit: \(edit)")
                lines.append("\(pictures.count) references: \(compose)")
                if edit != "accepted" { refused += 1 }
                if compose != "accepted" { refused += 1 }
            }
            print("ACCEPT \(entry.fileName) [priority \(workflow.modelPriority)] | " + lines.joined(separator: " | "))
        }
        await client.interrupt()
        await client.releaseMemory()
        print("NEW PICTURE ORDER " + ComfyLibrary.choices(.generate, from: ComfyLibrary.workflows(in: settings)).map(\.fileName).joined(separator: ", "))
        print("EDIT ORDER " + ComfyLibrary.choices(.edit, from: ComfyLibrary.workflows(in: settings)).map(\.fileName).joined(separator: ", "))
        XCTAssertEqual(refused, 0)
        await ComfyServer.shared.stop()
    }
}
