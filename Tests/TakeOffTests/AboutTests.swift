import Foundation
import Testing
@testable import TakeOff

struct AboutTests {
    @Test func theAboutLinesAreExact() {
        #expect(UserText.About.productLine == "TakeOff Launcher")
        #expect(UserText.About.copyrightLine == "© 2026 Drew D. Lenhart")
        #expect(UserText.About.companyLine == "dd/l software")
    }

    @Test(arguments: [("1.0.0", "Version 1.0.0"), ("", "Version dev")])
    func theVersionLineNamesTheBundleVersion(bundleVersion: String, expected: String) {
        #expect(UserText.About.versionLine(bundleVersion: bundleVersion) == expected)
    }

    @Test func noBundleVersionIsDev() {
        #expect(UserText.About.versionLine(bundleVersion: nil) == "Version dev")
    }
}

struct WindowPlacementTests {
    @Test func aWindowIsCenteredOnTheMainScreen() {
        let origin = WindowPlacement.centeredOrigin(of: CGSize(width: 300, height: 260), in: CGRect(x: 0, y: 0, width: 1512, height: 982))
        #expect(origin == CGPoint(x: 606, y: 361))
    }

    /// A second display sits left of and above the main one, so its frame has a negative x and a positive y.
    @Test func aWindowIsCenteredOnAnOffsetScreen() {
        let origin = WindowPlacement.centeredOrigin(of: CGSize(width: 460, height: 240), in: CGRect(x: -1920, y: 982, width: 1920, height: 1080))
        #expect(origin == CGPoint(x: -1190, y: 1402))
    }

    @Test func halfPointsAreRoundedToWholePoints() {
        let origin = WindowPlacement.centeredOrigin(of: CGSize(width: 301, height: 261), in: CGRect(x: 0, y: 0, width: 1000, height: 800))
        #expect(origin == CGPoint(x: 350, y: 270))
    }
}
