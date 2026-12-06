import Testing
import TakeOffCore

struct SlotArrangementTests {
    private func arrange(_ letters: String, isFiltered: Bool) -> (order: String, isLooping: Bool) {
        let ranked = letters.map { makeApplication(String($0)) }
        let layout = SlotArrangement.arrange(ranked, isFiltered: isFiltered)
        return (layout.applications.map(\.name).joined(), layout.isLooping)
    }

    @Test func unfilteredNineAlternatesAndLoops() {
        let result = arrange("abcdefghi", isFiltered: false)
        #expect(result.order == "abdfhigec" && result.isLooping)
    }

    @Test func unfilteredTenAlternatesWithEvenCount() {
        #expect(arrange("abcdefghij", isFiltered: false).order == "abdfhjigec")
    }

    @Test func unfilteredElevenAlternates() {
        #expect(arrange("abcdefghijk", isFiltered: false).order == "abdfhjkigec")
    }

    @Test func filteredKeepsRankOrderAndLoops() {
        let result = arrange("abcdefghi", isFiltered: true)
        #expect(result.order == "abcdefghi" && result.isLooping)
    }

    @Test func unfilteredEightKeepsOrderAndDoesNotLoop() {
        let result = arrange("abcdefgh", isFiltered: false)
        #expect(result.order == "abcdefgh" && !result.isLooping)
    }

    @Test func emptyStaysEmpty() {
        #expect(arrange("", isFiltered: false).order == "")
    }
}
