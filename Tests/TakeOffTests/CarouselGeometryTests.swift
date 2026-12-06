import Testing
@testable import TakeOff

struct CarouselGeometryTests {
    @Test func theHoverPlateSurroundsTheIconWithProportionalCorners() {
        let centered = CarouselGeometry.hoverPlate(forIconSize: 128)
        #expect(centered.size == 144)
        #expect(abs(centered.cornerRadius - 144 * 0.18) < 1e-9)
        let small = CarouselGeometry.hoverPlate(forIconSize: 40)
        #expect(small.size == 56 && small.cornerRadius < centered.cornerRadius)
    }

    @Test func placesInterpolateBetweenThePrototypesStops() {
        #expect(CarouselGeometry.place(offset: 0.5) == CarouselPlacement(horizontalOffset: 66, size: 108, opacity: 1))
        #expect(CarouselGeometry.place(offset: 0) == CarouselPlacement(horizontalOffset: 0, size: 128, opacity: 1))
        #expect(CarouselGeometry.place(offset: 1) == CarouselPlacement(horizontalOffset: 132, size: 88, opacity: 1))
        #expect(CarouselGeometry.place(offset: -2) == CarouselPlacement(horizontalOffset: -236, size: 72, opacity: 1))
        #expect(CarouselGeometry.place(offset: 3) == CarouselPlacement(horizontalOffset: 324, size: 56, opacity: 1))
        #expect(CarouselGeometry.place(offset: -3.5) == CarouselPlacement(horizontalOffset: -360, size: 48, opacity: 0.5))
    }

    @Test func itemsAtDistanceFourOrFurtherAreInvisibleAtTheEdge() {
        #expect(CarouselGeometry.place(offset: -4).opacity == 0)
        #expect(CarouselGeometry.place(offset: 4) == CarouselPlacement(horizontalOffset: 396, size: 40, opacity: 0))
        #expect(CarouselGeometry.place(offset: -9) == CarouselPlacement(horizontalOffset: -396, size: 40, opacity: 0))
    }

    @Test func drawsSevenItemsAtRestAndEightBetweenItems() {
        let atRest = CarouselGeometry.drawnSlots(position: 0, itemCount: 12, isLooping: true)
        #expect(atRest.map(\.index) == [9, 10, 11, 0, 1, 2, 3])
        #expect(atRest.map(\.offset) == [-3, -2, -1, 0, 1, 2, 3])
        let between = CarouselGeometry.drawnSlots(position: 11.5, itemCount: 12, isLooping: true)
        #expect(between.map(\.index) == [8, 9, 10, 11, 0, 1, 2, 3])
        #expect(between.map(\.offset) == [-3.5, -2.5, -1.5, -0.5, 0.5, 1.5, 2.5, 3.5])
    }

    @Test func neverDrawsAnItemTwiceOrAtDistanceFour() {
        for itemCount in [9, 10, 12] {
            for step in -100...100 {
                let slots = CarouselGeometry.drawnSlots(position: Double(step) * 0.27, itemCount: itemCount, isLooping: true)
                #expect(Set(slots.map(\.index)).count == slots.count)
                #expect(slots.count == 7 || slots.count == 8)
                #expect(slots.allSatisfy { abs($0.offset) < 4 && (0..<itemCount).contains($0.index) })
            }
        }
    }

    @Test func aShortListDrawsEachItemOnceWithoutWrapping() {
        let slots = CarouselGeometry.drawnSlots(position: 1, itemCount: 3, isLooping: false)
        #expect(slots == [CarouselSlot(index: 0, offset: -1), CarouselSlot(index: 1, offset: 0), CarouselSlot(index: 2, offset: 1)])
        #expect(CarouselGeometry.drawnSlots(position: 7, itemCount: 8, isLooping: false).map(\.index) == [4, 5, 6, 7])
        #expect(CarouselGeometry.drawnSlots(position: 0, itemCount: 0, isLooping: false).isEmpty)
    }

    @Test func anEnormousOrNegativePositionIsStillDrawn() {
        #expect(CarouselGeometry.drawnSlots(position: 1e300, itemCount: 10, isLooping: true).count == 7)
        let negative = CarouselGeometry.drawnSlots(position: -25, itemCount: 10, isLooping: true)
        #expect(negative.map(\.index) == [2, 3, 4, 5, 6, 7, 8])
    }

    @Test func findsTheIconUnderAPoint() {
        let slots = CarouselGeometry.drawnSlots(position: 0, itemCount: 12, isLooping: true)
        func index(_ horizontal: Double, _ vertical: Double) -> Int? {
            CarouselGeometry.slot(atHorizontal: horizontal, vertical: vertical, in: slots)?.index
        }
        #expect(index(0, 0) == 0)
        #expect(index(64, -64) == 0)
        #expect(index(132, 44) == 1)
        #expect(index(-132, 0) == 11)
        #expect(index(132, 45) == nil)
        #expect(index(70, 0) == nil)
        #expect(index(0, 65) == nil)
        #expect(index(396, 0) == nil)
    }
}
