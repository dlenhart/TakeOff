import AppKit
import Carbon.HIToolbox
import Foundation
import Testing
@testable import TakeOff

@MainActor
struct ShortcutTests {
    @Test func shortcutWithoutModifierIsRejected() {
        #expect(throws: ShortcutError.missingModifier) { try Shortcut(keyCode: UInt32(kVK_Space), modifiers: 0) }
        #expect(throws: ShortcutError.missingModifier) { try Shortcut(keyCode: UInt32(kVK_Space), modifiers: UInt32(shiftKey)) }
    }

    @Test(arguments: [cmdKey, controlKey, optionKey])
    func eachRequiredModifierIsEnoughOnItsOwn(modifier: Int) throws {
        let shortcut = try Shortcut(keyCode: UInt32(kVK_ANSI_J), modifiers: UInt32(modifier))
        #expect(shortcut.modifiers == UInt32(modifier))
    }

    @Test func theStandardShortcutIsCommandShiftSpace() {
        #expect(Shortcut.standard.keyCode == UInt32(kVK_Space))
        #expect(Shortcut.standard.modifiers == UInt32(cmdKey | shiftKey))
    }

    @Test func aShortcutSurvivesEncodingAndDecoding() throws {
        let shortcut = try makeCommandOptionK()
        let decoded = try JSONDecoder().decode(Shortcut.self, from: JSONEncoder().encode(shortcut))
        #expect(decoded == shortcut)
    }

    /// An edited preferences file must not smuggle in a shortcut that captures plain typing.
    @Test func decodingAStoredShortcutWithoutModifierFails() {
        let data = Data(#"{"keyCode":49,"modifiers":512}"#.utf8)
        #expect(throws: ShortcutError.missingModifier) { try JSONDecoder().decode(Shortcut.self, from: data) }
    }

    @Test func newIsRegisteredBeforeOldIsRemoved() throws {
        let registrar = FakeHotKeyRegistrar()
        let globalShortcut = registrar.makeGlobalShortcut()
        try globalShortcut.replace(with: .standard)
        registrar.events = []
        try globalShortcut.replace(with: makeCommandOptionK())
        #expect(registrar.events == ["register", "unregister"])
        #expect(registrar.registered == [try makeCommandOptionK()])
        #expect(globalShortcut.activeShortcut == (try makeCommandOptionK()))
    }

    @Test func aRefusedReplacementLeavesTheOldShortcutRegistered() throws {
        let registrar = FakeHotKeyRegistrar()
        let globalShortcut = registrar.makeGlobalShortcut()
        try globalShortcut.replace(with: .standard)
        registrar.refusedShortcuts = [try makeCommandOptionK()]
        #expect(throws: ShortcutError.unavailable(status: OSStatus(eventHotKeyExistsErr))) {
            try globalShortcut.replace(with: makeCommandOptionK())
        }
        #expect(registrar.registered == [.standard])
        #expect(globalShortcut.activeShortcut == .standard)
    }

    /// R4: registering the active combination again would collide with its own exclusive registration.
    @Test func replacingWithTheActiveShortcutDoesNothing() throws {
        let registrar = FakeHotKeyRegistrar()
        let globalShortcut = registrar.makeGlobalShortcut()
        try globalShortcut.replace(with: .standard)
        try globalShortcut.replace(with: .standard)
        #expect(registrar.events == ["register"])
    }

    @Test func pressesReachTheHandler() {
        let globalShortcut = FakeHotKeyRegistrar().makeGlobalShortcut()
        var pressCount = 0
        globalShortcut.onPressed = { pressCount += 1 }
        globalShortcut.deliverPress()
        globalShortcut.deliverPress()
        #expect(pressCount == 2)
    }
}

@MainActor
struct ShortcutTextTests {
    @Test func modifiersComeInMenuOrderBeforeTheKey() throws {
        #expect(ShortcutText.text(for: .standard) == "⇧⌘Space")
        let everyModifier = try Shortcut(keyCode: UInt32(kVK_F5), modifiers: UInt32(cmdKey | controlKey | optionKey | shiftKey))
        #expect(ShortcutText.text(for: everyModifier) == "⌃⌥⇧⌘F5")
    }

    @Test func invisibleKeysHaveNames() throws {
        #expect(ShortcutText.text(for: try Shortcut(keyCode: UInt32(kVK_Return), modifiers: UInt32(optionKey))) == "⌥↩")
        #expect(ShortcutText.text(for: try Shortcut(keyCode: UInt32(kVK_LeftArrow), modifiers: UInt32(controlKey))) == "⌃←")
    }

    @Test func theStandardShortcutIsSpelledOut() {
        #expect(ShortcutText.spelledOutText(for: .standard) == "Shift + Cmd + Space")
    }

    @Test func everyModifierIsSpelledOutInMenuOrder() throws {
        let everyModifier = try Shortcut(keyCode: UInt32(kVK_F5), modifiers: UInt32(cmdKey | controlKey | optionKey | shiftKey))
        #expect(ShortcutText.spelledOutText(for: everyModifier) == "Ctrl + Option + Shift + Cmd + F5")
    }

    @Test func symbolKeysAreSpelledAsWords() throws {
        #expect(ShortcutText.spelledOutText(for: try Shortcut(keyCode: UInt32(kVK_Return), modifiers: UInt32(optionKey))) == "Option + Return")
        #expect(ShortcutText.spelledOutText(for: try Shortcut(keyCode: UInt32(kVK_LeftArrow), modifiers: UInt32(controlKey))) == "Ctrl + Left Arrow")
    }

    /// No layout names keycode 200, so both forms fall back to the number.
    @Test func aKeyWithoutANameIsWrittenAsItsNumberInBothForms() throws {
        let unnamed = try Shortcut(keyCode: 200, modifiers: UInt32(cmdKey))
        #expect(ShortcutText.text(for: unnamed) == "⌘Key 200")
        #expect(ShortcutText.spelledOutText(for: unnamed) == "Cmd + Key 200")
    }

    /// Letter keys come from the keyboard layout, so only their presence is checked, not which letter.
    @Test func letterKeysAreNamedByTheLayoutInUpperCase() throws {
        let text = ShortcutText.text(for: try makeCommandOptionK())
        #expect(text.hasPrefix("⌥⌘"))
        let keyName = text.dropFirst(2)
        #expect(keyName.count == 1)
        #expect(keyName == keyName.uppercased())
    }
}

@MainActor
struct ShortcutRecorderTests {
    @Test func appKitModifierFlagsBecomeCarbonBits() {
        #expect(ShortcutRecorderView.carbonModifiers(from: [.command, .shift]) == UInt32(cmdKey | shiftKey))
        #expect(ShortcutRecorderView.carbonModifiers(from: [.control, .option]) == UInt32(controlKey | optionKey))
        #expect(ShortcutRecorderView.carbonModifiers(from: [.capsLock, .function, .numericPad]) == 0)
    }
}
