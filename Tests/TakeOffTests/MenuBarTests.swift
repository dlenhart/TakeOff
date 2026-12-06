import AppKit
import Testing
@testable import TakeOff

struct MenuBarClickTests {
    private let mouseDownAtTen = MenuBarClick.MouseDownSnapshot(isLauncherOpen: true, eventTimestamp: 10)

    /// The press closed the panel through loss of key status before the action ran; it must stay closed.
    @Test func aPressWhileOpenDismissesEvenThoughThePanelAlreadyClosed() {
        let wasOpen = MenuBarClick.wasLauncherOpen(
            snapshot: mouseDownAtTen, actionEventTimestamp: 10, isActionFromMouseDown: true, isLauncherOpenNow: false)
        #expect(wasOpen)
        #expect(MenuBarClick.action(isMenuRequest: false, wasLauncherOpen: wasOpen) == .dismissLauncher)
    }

    @Test func aPressWhileClosedSummons() {
        let closedAtTen = MenuBarClick.MouseDownSnapshot(isLauncherOpen: false, eventTimestamp: 10)
        let wasOpen = MenuBarClick.wasLauncherOpen(
            snapshot: closedAtTen, actionEventTimestamp: 10, isActionFromMouseDown: true, isLauncherOpenNow: false)
        #expect(MenuBarClick.action(isMenuRequest: false, wasLauncherOpen: wasOpen) == .summonLauncher)
    }

    @Test func aSnapshotFromAnotherPressIsIgnored() {
        let wasOpen = MenuBarClick.wasLauncherOpen(
            snapshot: mouseDownAtTen, actionEventTimestamp: 11, isActionFromMouseDown: true, isLauncherOpenNow: false)
        #expect(!wasOpen)
    }

    /// VoiceOver presses the button without a mouse-down, so the current state decides.
    @Test(arguments: [true, false])
    func aPressWithoutMouseDownUsesTheCurrentState(isLauncherOpenNow: Bool) {
        let wasOpen = MenuBarClick.wasLauncherOpen(
            snapshot: mouseDownAtTen, actionEventTimestamp: 10, isActionFromMouseDown: false, isLauncherOpenNow: isLauncherOpenNow)
        #expect(wasOpen == isLauncherOpenNow)
        let withoutSnapshot = MenuBarClick.wasLauncherOpen(
            snapshot: nil, actionEventTimestamp: nil, isActionFromMouseDown: false, isLauncherOpenNow: isLauncherOpenNow)
        #expect(withoutSnapshot == isLauncherOpenNow)
    }

    @Test(arguments: [true, false])
    func aMenuRequestShowsTheMenuWhateverTheLauncherState(wasLauncherOpen: Bool) {
        #expect(MenuBarClick.action(isMenuRequest: true, wasLauncherOpen: wasLauncherOpen) == .showMenu)
    }
}

@MainActor
struct MenuBarMenuTests {
    private final class Target: NSObject {
        @objc func help() {}
        @objc func about() {}
        @objc func settings() {}
        @objc func rescan() {}
        @objc func quit() {}
    }

    private func makeMenu(_ messages: [String]) -> NSMenu {
        let target = Target()
        return MenuBarMenu.make(
            problemMessages: messages,
            commands: MenuBarMenu.Commands(
                target: target,
                openHelp: #selector(Target.help),
                openAbout: #selector(Target.about),
                openSettings: #selector(Target.settings),
                rescan: #selector(Target.rescan),
                quit: #selector(Target.quit)))
    }

    @Test func withoutProblemsTheMenuHoldsOnlyTheCommands() {
        let titles = makeMenu([]).items.map(\.title)
        #expect(titles == ["How to Use TakeOff", "About TakeOff", "", "Settings…", "Rescan Applications", "", "Quit TakeOff"])
    }

    @Test func problemsComeFirstUnderAHeading() {
        let menu = makeMenu(["First problem.", "Second problem."])
        #expect(menu.items[0].isSectionHeader)
        #expect(menu.items[1].attributedTitle?.string == "First problem.")
        #expect(menu.items[2].attributedTitle?.string == "Second problem.")
        #expect(menu.items[1].action == nil)
        #expect(menu.items[3].isSeparatorItem)
        #expect(menu.items[4].title == "How to Use TakeOff")
        #expect(menu.items[5].title == "About TakeOff")
    }

    @Test func howToUseSitsDirectlyBeforeAboutAndCallsOpenHelp() throws {
        let items = makeMenu([]).items
        let helpIndex = try #require(items.firstIndex { $0.title == "How to Use TakeOff" })
        #expect(items[helpIndex + 1].title == "About TakeOff")
        #expect(items[helpIndex].action == #selector(Target.help))
    }

    @Test func longMessagesAreWrappedBetweenWords() {
        let wrapped = MenuBarMenu.wrapped("one two three four five", maximumLineLength: 9)
        #expect(wrapped == "one two\nthree\nfour five")
    }

    @Test func aWordLongerThanALineStaysWhole() {
        #expect(MenuBarMenu.wrapped("a /Applications/Some.app b", maximumLineLength: 5) == "a\n/Applications/Some.app\nb")
        #expect(MenuBarMenu.wrapped("", maximumLineLength: 5) == "")
    }
}

@MainActor
struct ProblemReporterNotificationTests {
    @Test func everyChangeOfMessagesIsAnnouncedButResolvingNothingIsNot() {
        let reporter = ProblemReporter(presentAlert: { _ in })
        var changeCount = 0
        reporter.onMessagesChange = { changeCount += 1 }
        reporter.report(.catalog, message: "a", isAlert: false)
        reporter.report(.catalog, message: "b", isAlert: true)
        reporter.resolve(.catalog)
        reporter.resolve(.catalog)
        #expect(changeCount == 3)
    }

    @Test func messagesAreListedInProblemOrder() {
        let reporter = ProblemReporter(presentAlert: { _ in })
        reporter.report(.history, message: "history", isAlert: false)
        reporter.report(.shortcut, message: "shortcut", isAlert: false)
        reporter.report(.catalog, message: "catalog", isAlert: false)
        #expect(reporter.orderedMessages == ["shortcut", "catalog", "history"])
    }

    @Test func bringingAnAlertForwardAsksThePresenter() {
        let isAlertOpen = Box(false)
        let reporter = ProblemReporter(presentAlert: { _ in }, bringOpenAlertForward: { isAlertOpen.value })
        #expect(!reporter.bringOpenAlertForward())
        isAlertOpen.value = true
        #expect(reporter.bringOpenAlertForward())
    }
}

@MainActor
struct MenuBarIconTests {
    private let projectRoot = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()

    @Test func theSilhouetteIsAnEighteenPointTemplateWithOneAndTwoTimesPixels() throws {
        let image = MenuBarIcon.silhouette
        #expect(image.isTemplate)
        #expect(image.size == NSSize(width: 18, height: 18))
        let pixelWidths = image.representations.map(\.pixelsWide).sorted()
        #expect(pixelWidths == [18, 36])
        #expect(image.representations.allSatisfy { $0.size == NSSize(width: 18, height: 18) })
    }

    /// The embedded data and the committed PNGs come from one generator run; a mismatch means it was not rerun.
    @Test func theEmbeddedDataMatchesTheCommittedPNGs() throws {
        let oneX = try Data(contentsOf: projectRoot.appending(path: "Resources/MenuBarIcon.png"))
        let twoX = try Data(contentsOf: projectRoot.appending(path: "Resources/MenuBarIcon@2x.png"))
        #expect(Data(base64Encoded: MenuBarIconData.oneXBase64) == oneX)
        #expect(Data(base64Encoded: MenuBarIconData.twoXBase64) == twoX)
    }

    /// A template image is drawn from alpha alone, so the shape must be partly opaque and partly clear.
    @Test func theSilhouetteHasBothOpaqueShapeAndClearBackground() throws {
        let data = try #require(Data(base64Encoded: MenuBarIconData.twoXBase64))
        let representation = try #require(NSBitmapImageRep(data: data))
        var opaqueCount = 0
        var clearCount = 0
        for y in 0..<representation.pixelsHigh {
            for x in 0..<representation.pixelsWide {
                let alpha = try #require(representation.colorAt(x: x, y: y)).alphaComponent
                if alpha > 0.9 { opaqueCount += 1 }
                if alpha < 0.1 { clearCount += 1 }
            }
        }
        #expect(opaqueCount > 100)
        #expect(clearCount > 400)
    }

    @Test func theWarningVariantIsAWiderTemplate() {
        let image = MenuBarIcon.silhouetteWithWarning
        #expect(image.isTemplate)
        #expect(image.size.height == 18)
        #expect(image.size.width > 18)
    }
}
