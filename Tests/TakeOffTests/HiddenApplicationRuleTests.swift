import Testing
@testable import TakeOff

struct HiddenApplicationRuleTests {
    @Test(arguments: ["uninstall", "Creative Cloud Uninstaller", "UNINSTALL Topaz", "Uninstall Office"])
    func hidesUninstallersByNameInAnyCase(name: String) {
        #expect(HiddenApplicationRule.isHidden(name: name, information: [:]))
    }

    @Test func hidesBackgroundOnlyHelpersWhetherTheFlagIsABooleanOrAString() {
        for flag: Any in [true, "1", "YES"] {
            #expect(HiddenApplicationRule.isHidden(name: "Creative Cloud Helper", information: ["LSBackgroundOnly": flag]))
        }
    }

    @Test func keepsOrdinaryAppsAndMenuBarApps() {
        #expect(!HiddenApplicationRule.isHidden(name: "Safari", information: [:]))
        #expect(!HiddenApplicationRule.isHidden(name: "Install macOS", information: [:]))
        #expect(!HiddenApplicationRule.isHidden(name: "Core Sync", information: ["LSUIElement": true]))
        #expect(!HiddenApplicationRule.isHidden(name: "Safari", information: ["LSBackgroundOnly": false]))
        #expect(!HiddenApplicationRule.isHidden(name: "Safari", information: ["LSBackgroundOnly": "NO"]))
    }
}
