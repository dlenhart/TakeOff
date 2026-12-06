import AppKit
import Testing
import TakeOffCore
@testable import TakeOff

struct LauncherKeyCommandTests {
    @Test(arguments: [
        ("insertTab:", LauncherKeyCommand.step(1)), ("moveRight:", .step(1)), ("insertBacktab:", .step(-1)), ("moveLeft:", .step(-1)),
        ("insertNewline:", .openSelected), ("cancelOperation:", .dismiss),
    ])
    func drivesTheLauncher(selectorName: String, expected: LauncherKeyCommand) {
        #expect(LauncherKeyCommand(NSSelectorFromString(selectorName)) == expected)
    }

    @Test(arguments: ["deleteBackward:", "moveWordRight:", "selectAll:", "moveUp:"])
    func editingCommandsBelongToTheSearchField(selectorName: String) {
        #expect(LauncherKeyCommand(NSSelectorFromString(selectorName)) == nil)
    }
}

struct ScreenSelectionTests {
    private let lower = CGRect(x: 0, y: 0, width: 1000, height: 800)
    private let upper = CGRect(x: 0, y: 800, width: 1000, height: 600)
    private let right = CGRect(x: 1000, y: 0, width: 500, height: 500)

    @Test func includesTheTopPixelRow() {
        #expect(ScreenSelection.index(of: CGPoint(x: 10, y: 1400), inFrames: [lower, upper]) == 1)
        #expect(ScreenSelection.index(of: CGPoint(x: 10, y: 800), inFrames: [upper, lower]) == 1)
        #expect(ScreenSelection.index(of: CGPoint(x: 10, y: 801), inFrames: [lower, upper]) == 1)
    }

    @Test func theLeftEdgeBelongsToTheScreenOnTheRight() {
        #expect(ScreenSelection.index(of: CGPoint(x: 1000, y: 100), inFrames: [lower, right]) == 1)
        #expect(ScreenSelection.index(of: CGPoint(x: 999, y: 100), inFrames: [lower, right]) == 0)
    }

    @Test func aPointOnNoScreenGoesToTheNearestAndNoScreensGiveNone() {
        #expect(ScreenSelection.index(of: CGPoint(x: 1400, y: 900), inFrames: [lower, right]) == 1)
        #expect(ScreenSelection.index(of: CGPoint(x: 10, y: 0), inFrames: [right, lower]) == 1)
        #expect(ScreenSelection.index(of: .zero, inFrames: []) == nil)
    }
}

struct SelectionLabelTests {
    private func label(_ applications: [InstalledApplication], query: String = "") -> SelectionLabel {
        var session = LauncherSession(applications: applications, scores: [:])
        session.updateQuery(query)
        return SelectionLabel(.carousel(session))
    }

    @Test func namesTheSelectedApplication() {
        let label = label([makeLauncherApplication("Notes"), makeLauncherApplication("Xcode")], query: "x")
        #expect(label.title == "Xcode")
        #expect(label.folder == "")
    }

    @Test func aDuplicateNameShowsItsFolder() {
        let first = makeLauncherApplication("Notes", path: "/Applications/Notes.app")
        let second = makeLauncherApplication("Notes", path: "/System/Applications/Notes.app")
        #expect(label([first, second]).folder == "/Applications")
        #expect(label([second, makeLauncherApplication("Notes", path: "/Zoo/Notes.app")]).folder == "/System/Applications")
    }

    @Test func aUserFolderIsAbbreviated() {
        let home = NSHomeDirectory()
        let duplicates = [
            makeLauncherApplication("Notes", path: home + "/Applications/Notes.app"), makeLauncherApplication("Notes", path: "/zzz/Notes.app"),
        ]
        #expect(label(duplicates).folder == "~/Applications")
    }

    @Test func messagesTakeThePlaceOfTheName() {
        let contents: [LauncherContent] = [.loading, .noApplications, .noMatches, .catalogFailed]
        #expect(contents.map { SelectionLabel($0).title } == ["Loading apps", "No apps found", "No matching apps", "Apps could not be loaded"])
        #expect(contents.allSatisfy { SelectionLabel($0).folder.isEmpty })
    }
}

@MainActor
struct CarouselViewTests {
    private let applications = makeLauncherApplications(12)

    private func makeView(_ recorder: DecodeRecorder) -> (CarouselView, IconCache) {
        let icons = IconCache(decoder: recorder.decoder)
        let frame = NSRect(x: 0, y: 0, width: 900, height: 290)
        return (CarouselView(frame: frame, iconCenter: CGPoint(x: 450, y: 197), icons: icons), icons)
    }

    private func session(position: Int = 0, query: String = "") -> LauncherSession {
        var session = LauncherSession(applications: applications, scores: [:])
        session.updateQuery(query)
        for _ in 0..<position { session.step(1) }
        return session
    }

    /// The icon layers; the hover plate is a layer too, but not an icon.
    private func layers(_ view: CarouselView) throws -> [CALayer] {
        (try #require(view.layer).sublayers ?? []).filter { $0 !== view.hoverPlateLayer }
    }

    @Test func noIconIsHighlightedUntilTheMouseMoves() throws {
        let recorder = try DecodeRecorder()
        let (view, _) = makeView(recorder)
        #expect(view.hoverPlateLayer.opacity == 0)
        view.show(LauncherSession(applications: makeLauncherApplications(12), scores: [:]), isAnimated: false)
        #expect(view.hoverPlateLayer.opacity == 0)
        #expect(try #require(view.layer).sublayers?.first === view.hoverPlateLayer)
    }

    private func settle(_ icons: IconCache) async throws {
        try #require(await finishes { await icons.waitUntilIdle() }, "the cache never became idle")
    }

    @Test func drawsOnlyTheItemsNearTheCenterAndAsksForOnlyTheirIcons() async throws {
        let recorder = try DecodeRecorder()
        let (view, icons) = makeView(recorder)
        view.show(session(), isAnimated: false)
        #expect(try layers(view).count == 7)
        try await settle(icons)
        #expect(Set(recorder.decodedPaths) == Set(view.drawnIdentities.map(\.path)))
        #expect(recorder.decodedPaths.count == 7)
        #expect(try layers(view).allSatisfy { $0.position == CGPoint(x: 450, y: 197) && $0.bounds.size == CGSize(width: 128, height: 128) })
    }

    @Test func placesLayersWithoutAnimationUnlessAsked() throws {
        let (view, _) = makeView(try DecodeRecorder())
        view.show(session(), isAnimated: false)
        #expect(try layers(view).allSatisfy { ($0.animationKeys() ?? []).isEmpty })
        let transforms = try layers(view).map { [$0.transform.m41, $0.transform.m11 * 128] }.sorted { $0[0] < $1[0] }
        #expect(transforms.map { $0[0] } == [-324, -236, -132, 0, 132, 236, 324])
        #expect(transforms.map { $0[1] } == [56, 72, 88, 128, 88, 72, 56])
    }

    @Test func animatesStepsFor150MillisecondsAndScrollingStopsThem() throws {
        let (view, _) = makeView(try DecodeRecorder())
        view.show(session(), isAnimated: false)
        view.show(session(position: 1), isAnimated: true)
        for layer in try layers(view) {
            #expect(Set(layer.animationKeys() ?? []) == ["transform", "opacity"])
            #expect(layer.animation(forKey: "transform")?.duration == 0.150)
            #expect(layer.animation(forKey: "transform")?.timingFunction == CAMediaTimingFunction(name: .easeOut))
        }
        view.show(session(position: 2), isAnimated: false)
        #expect(try layers(view).allSatisfy { ($0.animationKeys() ?? []).isEmpty })
    }

    @Test func anItemComingIntoViewStartsInvisibleAtTheEdge() throws {
        let (view, _) = makeView(try DecodeRecorder())
        view.show(session(), isAnimated: false)
        let before = try layers(view)
        view.show(session(position: 1), isAnimated: true)
        let entering = try #require(try layers(view).first { layer in !before.contains { $0 === layer } })
        let opacity = try #require(entering.animation(forKey: "opacity") as? CABasicAnimation)
        let transform = try #require(entering.animation(forKey: "transform") as? CABasicAnimation)
        #expect(opacity.fromValue as? Float == 0)
        #expect((transform.fromValue as? CATransform3D)?.m41 == 396)
        #expect(entering.transform.m41 == 324)
    }

    @Test func itemsThatStayKeepTheirLayerAndOthersAreRemoved() throws {
        let (view, _) = makeView(try DecodeRecorder())
        view.show(session(), isAnimated: false)
        let before = try layers(view)
        view.show(session(position: 1), isAnimated: false)
        let after = try layers(view)
        #expect(after.count == 7)
        #expect(after.filter { layer in before.contains { $0 === layer } }.count == 6)
    }

    @Test func clearingRemovesEverythingSoLateIconsDrawNothing() async throws {
        let (view, icons) = makeView(try DecodeRecorder())
        view.show(session(), isAnimated: true)
        view.clear()
        #expect(try layers(view).isEmpty)
        #expect(view.drawnIdentities.isEmpty)
        view.redrawIcon(for: applications[0].identity)
        #expect(try layers(view).isEmpty)
        try await settle(icons)
    }

    @Test func redrawsOnlyTheNamedIconAndOnlyWhenItIsDrawn() async throws {
        let recorder = try DecodeRecorder()
        let (view, icons) = makeView(recorder)
        view.show(session(query: "App00"), isAnimated: false)
        let layer = try #require(try layers(view).first)
        let generic = try #require(layer.contents as? NSImage)
        try await settle(icons)
        #expect(layer.contents as? NSImage === generic)

        let decodedCount = recorder.decodedPaths.count
        view.redrawIcon(for: applications[5].identity)
        #expect(!icons.isBusy)
        #expect(recorder.decodedPaths.count == decodedCount)

        view.redrawIcon(for: applications[0].identity)
        #expect(layer.contents as? NSImage === icons.icon(for: applications[0].identity))
        #expect(layer.contents as? NSImage !== generic)
    }
}

struct VersionLabelTests {
    @Test func showsTheBundleVersion() {
        #expect(UserText.Launcher.versionLabel(bundleVersion: "1.0.0") == "TakeOff Launcher v1.0.0")
    }

    @Test(arguments: [nil, ""])
    func showsDevWithoutAVersion(bundleVersion: String?) {
        #expect(UserText.Launcher.versionLabel(bundleVersion: bundleVersion) == "TakeOff Launcher dev")
    }
}

@MainActor
struct SettingsButtonTests {
    @Test func sitsInTheBottomLeftCornerAndNeverTakesTheCursor() {
        let view = LauncherContentView(icons: IconCache())
        #expect(view.settingsButton.frame == LauncherLayout.settingsButtonFrame)
        #expect(view.settingsButton.refusesFirstResponder)
        #expect(view.settingsButton.toolTip == "Settings")
        #expect(view.settingsButton.image?.accessibilityDescription == "Settings")
    }

    @Test func clickReportsSettings() {
        let view = LauncherContentView(icons: IconCache())
        var wasReported = false
        view.onSettingsButton = { wasReported = true }
        view.settingsButton.performClick(nil)
        #expect(wasReported)
    }
}

@MainActor
struct InfoButtonTests {
    @Test func infoButtonReportsClicksAndNeverTakesTheCursor() {
        let view = LauncherContentView(icons: IconCache())
        #expect(view.infoButton.frame == LauncherLayout.infoButtonFrame)
        #expect(view.infoButton.refusesFirstResponder)
        #expect(view.infoButton.toolTip == "How to use TakeOff")
        #expect(view.infoButton.image?.accessibilityDescription == "How to use TakeOff")
        var wasReported = false
        view.onInfoButton = { wasReported = true }
        view.infoButton.performClick(nil)
        #expect(wasReported)
    }
}
