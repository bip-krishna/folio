import SwiftUI
import Testing
@testable import Folio

@MainActor
struct FolioIconTests {
    // Compare renderings from the same system. Symbol shapes can change across OS versions.
    private func pixels<V: View>(_ view: V) throws -> [UInt8] {
        let image = try #require(ImageRenderer(content: view).cgImage)
        let context = try #require(CGContext(data: nil, width: image.width, height: image.height,
            bitsPerComponent: 8, bytesPerRow: image.width * 4, space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        let bytes = try #require(context.data).assumingMemoryBound(to: UInt8.self)
        return Array(UnsafeBufferPointer(start: bytes, count: image.width * image.height * 4))
    }

    @Test func compactToolsHaveDistinctVisibleArtwork() throws {
        let names = Tool.allCases.filter { $0 != .pen }.map(\.symbol) + InkPenTip.available.map(\.symbol)
        var rendered = Set<[UInt8]>()
        for name in names {
            let image = try pixels(FolioIcon(name, size: 25))
            let visible = stride(from: 3, to: image.count, by: 4).filter { image[$0] > 127 }
            #expect(visible.count > 20, "Missing artwork for \(name)")
            #expect(rendered.insert(image).inserted, "Duplicate artwork for \(name)")
        }
    }

    @Test func highlightsLeaveTheCenterOfEachInkDropUnchanged() throws {
        for color in Pigment.allCases {
            let swatch = try pixels(InkDrop(color: color, diameter: 24))
            let ink = try pixels(Color(cgColor: color.color).frame(width: 24, height: 24))
            let center = (12 * 24 + 12) * 4
            try #require(min(ink.count, swatch.count) >= center + 4)
            for channel in center..<(center + 4) {
                #expect(abs(Int(ink[channel]) - Int(swatch[channel])) <= 2, "Incorrect \(color.label) swatch")
            }
        }
    }
}
