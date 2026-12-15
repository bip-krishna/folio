import Foundation
import Testing
@testable import Folio

struct MagicAdviceTests {
    @Test func promptBoundsTheSelectionAndIncludesTableSize() {
        let prompt = MagicAdvice.prompt(kind: .table(rows: 3, columns: 2), labels: ["City", "Cost"],
                                       handwriting: String(repeating: "Sample ", count: 300) + "outside")
        #expect(prompt.contains("3 × 2 table"))
        #expect(prompt.contains("City Cost Sample"))
        #expect(!prompt.contains("outside"))
        #expect(prompt.count < 700)
    }

    @Test func hintsWorkWithoutAnIntelligenceModel() {
        let advice = MagicAdvice.fallback(for: .table(rows: 3, columns: 3), reason: "Unavailable")
        #expect(advice.title.contains("Quick tip"))
        #expect(advice.text.contains("headings"))
        #expect(MagicAdvice.fallback(for: .circle, reason: "Unavailable") != advice)
    }
}
