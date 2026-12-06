import AppKit
import Testing
@testable import TakeOff

struct LauncherLayoutTests {
    @Test func panelIsShorterAndKeepsItsWidth() {
        #expect(LauncherLayout.panelSize == NSSize(width: 900, height: 274))
    }

    @Test func centeredIconIsUnchanged() {
        #expect(LauncherLayout.iconCenterFromTop == 93)
        #expect(LauncherLayout.iconCenterFromTop + CarouselGeometry.centeredIconSize / 2 <= LauncherLayout.titleFrame.minY)
    }

    @Test func framesStackWithoutOverlap() {
        #expect(LauncherLayout.titleFrame.maxY <= LauncherLayout.folderFrame.minY)
        #expect(LauncherLayout.folderFrame.maxY <= LauncherLayout.searchPillFrame.minY)
        #expect(LauncherLayout.searchPillFrame.maxY < LauncherLayout.panelSize.height)
    }

    @Test func titleAndFolderSpanThePanelWidthMinusMargins() {
        for frame in [LauncherLayout.titleFrame, LauncherLayout.folderFrame] {
            #expect(frame.minX == 18)
            #expect(frame.width == LauncherLayout.panelSize.width - 36)
        }
    }

    @Test func searchPillKeepsItsSizeAndIsCentered() {
        #expect(LauncherLayout.searchPillFrame.size == NSSize(width: 300, height: 44))
        #expect(LauncherLayout.searchPillFrame.midX == LauncherLayout.panelSize.width / 2)
    }

    @Test func bottomRowItemsStayInsideAndApart() {
        let panelBounds = NSRect(origin: .zero, size: LauncherLayout.panelSize)
        let gear = LauncherLayout.settingsButtonFrame
        #expect(panelBounds.contains(gear))
        #expect(gear.minX == CGFloat(LauncherLayout.cornerInset))
        #expect(gear.maxY == LauncherLayout.panelSize.height - CGFloat(LauncherLayout.cornerInset))
        #expect(!gear.intersects(LauncherLayout.searchPillFrame))
    }

    @Test func infoButtonSitsRightOfTheGear() {
        let panelBounds = NSRect(origin: .zero, size: LauncherLayout.panelSize)
        let gear = LauncherLayout.settingsButtonFrame
        let info = LauncherLayout.infoButtonFrame
        #expect(info.size == gear.size)
        #expect(info.minY == gear.minY)
        #expect(info.minX == gear.maxX + 8)
        #expect(panelBounds.contains(info))
        #expect(!info.intersects(gear))
        #expect(!info.intersects(LauncherLayout.searchPillFrame))
    }

    @Test func borderIsOnePoint() {
        #expect(LauncherLayout.borderWidth == 1)
    }

    @Test func clearButtonSitsAtTheRightEndOfThePillVerticallyCentred() {
        #expect(LauncherLayout.clearButtonFrame == NSRect(x: 268, y: 12, width: 20, height: 20))
    }

    @Test func searchFieldMarginsLeaveTheSameWidthAsBefore() {
        let width = LauncherLayout.searchPillFrame.width - 2 * LauncherLayout.searchFieldHorizontalInset
        #expect(width == 220)
        #expect(LauncherLayout.clearButtonFrame.minX >= LauncherLayout.searchFieldHorizontalInset + width)
    }
}
