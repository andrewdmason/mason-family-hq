import SwiftUI
import XCTest
@testable import Tuttles

/// Talking in the town (HouseBabble.swift): how a line's typed out and where its blips fall, and that the card shows
/// it whole until it's said.
@MainActor
final class HouseBabbleTests: XCTestCase {
    func testABlipStartsEveryWordAndFallsOnEveryOtherLetter() {
        let beats = HouseSpeech.beats("Hello there", voice: .tuttles)
        let blipped = beats.indices.filter { beats[$0].blip != nil }
        // H, l, o of "Hello"; t, e, e of "there" (each word starts afresh).
        XCTAssertEqual(blipped, [0, 2, 4, 6, 8, 10])
        XCTAssertEqual(beats.count, 11)
    }

    func testItWaitsAtTheEndOfASentenceAndRisesForAQuestion() {
        let voice = HouseVoice(pitch: 200)
        let beats = HouseSpeech.beats("Why? No.", voice: voice)
        XCTAssertGreaterThan(beats[3].pause, beats[0].pause * 5, "the question mark holds")
        XCTAssertGreaterThan(beats[0].blip?.lift ?? 0, 0, "the voice goes up before a question mark")
        XCTAssertEqual(beats[5].blip?.lift, 0)
        // A slower voice takes longer over the same line.
        let slow = HouseSpeech.beats("Why? No.", voice: HouseVoice(pitch: 200, pace: 2))
        XCTAssertEqual(slow.reduce(0) { $0 + $1.pause }, beats.reduce(0) { $0 + $1.pause } * 2, accuracy: 0.0001)
    }

    func testTheCardShowsALineWholeUntilItsSaid() {
        let speech = HouseSpeech()
        XCTAssertEqual(String(speech.typed("Hi there").characters), "Hi there")
        XCTAssertFalse(speech.typing)
        // With no voice, it's all there at once.
        speech.say("Just a sign.", voice: nil)
        XCTAssertFalse(speech.typing)
        // With one, it starts with nothing showing (the rest is there, unseen), and finishing shows it all.
        speech.say("Can you hear it?", voice: .tuttles)
        XCTAssertTrue(speech.typing)
        XCTAssertEqual(String(speech.typed("Can you hear it?").characters), "Can you hear it?", "the whole line's laid out")
        speech.finish()
        XCTAssertFalse(speech.typing)
    }

    /// What's not been said yet really is unseen: drawn, a line that's only just started is blank.
    func testWhatsNotBeenSaidIsntDrawn() throws {
        func ink(_ text: AttributedString) throws -> Int {
            let renderer = ImageRenderer(content: Text(text).font(.title).foregroundStyle(.black).padding(4))
            renderer.scale = 1
            let image = try XCTUnwrap(renderer.cgImage)
            let width = image.width, height = image.height
            var pixels = [UInt8](repeating: 0, count: width * height * 4)
            let context = try XCTUnwrap(CGContext(data: &pixels, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                                                  space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
            context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
            return stride(from: 3, to: pixels.count, by: 4).filter { pixels[$0] > 40 }.count
        }
        let speech = HouseSpeech()
        let line = "Can you hear it?"
        let whole = try ink(speech.typed(line))
        speech.say(line, voice: .tuttles)
        XCTAssertGreaterThan(whole, 50)
        XCTAssertEqual(try ink(speech.typed(line)), 0)
        speech.finish()
        XCTAssertEqual(try ink(speech.typed(line)), whole)
    }

    func testEveryVoiceMakesASound() {
        for voice in [HouseVoice.tuttles, .huzz("nana"), .huzz("coco"), .resident("reginald"), .resident("chip"), .named("Somebody")] {
            let samples = HouseBabble.render("Hello, and what's this?", voice: voice)
            let peak = samples.reduce(0) { max($0, abs($1)) }
            XCTAssertGreaterThan(peak, 0.1)
            XCTAssertLessThanOrEqual(peak, 1)
            XCTAssertFalse(samples.contains { $0.isNaN })
        }
    }

    func testTuttlesAndTheNeighboursTalkInTheirOwnVoices() {
        let said = HouseWalkabout.Said(who: "Tuttles", text: "Hm.", voice: .tuttles)
        XCTAssertEqual(said.voice, .tuttles)
        XCTAssertNotEqual(HouseVoice.resident("chip"), HouseVoice.resident("reginald"))
        XCTAssertLessThan(HouseVoice.tuttles.pitch, HouseVoice.resident("reginald").pitch, "nobody in town is lower than Tuttles")
    }
}
