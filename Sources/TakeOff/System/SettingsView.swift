import SwiftUI

/// The settings window's content: the shortcut recorder, launch at login, and the top apps section with its app picker sheet.
struct SettingsView: View {
    /// The state shown and the commands for the user's changes.
    let model: SettingsWindowModel

    /// The form.
    var body: some View {
        Form {
            Section("Shortcut") {
                LabeledContent("Open TakeOff") {
                    Button(model.isRecording ? "Type the new shortcut…" : model.shortcutText, action: toggleRecording)
                        .background(
                            ShortcutRecorder(
                                isRecording: model.isRecording,
                                onRecord: { model.record(keyCode: $0, modifiers: $1) },
                                onCancel: { model.cancelRecording() }))
                }
                .foregroundStyle(.takeOffPrimaryText)
                .raisedRowBackground()
                if !model.isRecording {
                    Text("(\(model.spelledOutShortcutText))")
                        .font(.callout)
                        .foregroundStyle(.takeOffMutedText)
                        .frame(maxWidth: .infinity, alignment: .trailing)
                        .raisedRowBackground()
                }
                Text(model.isRecording
                    ? "Hold Command, Control, or Option and press a key. Esc cancels."
                    : "Click the shortcut to record a new one.")
                    .font(.callout)
                    .foregroundStyle(.takeOffMutedText)
                    .raisedRowBackground()
                if let shortcutMessage = model.shortcutMessage {
                    Text(shortcutMessage)
                        .foregroundStyle(.red)
                        .raisedRowBackground()
                }
            }
            TopAppsSection(model: model)
            Section("Startup") {
                Toggle("Launch at login", isOn: Binding(get: { model.launchesAtLogin }, set: { model.setLaunchesAtLogin($0) }))
                    .foregroundStyle(.takeOffPrimaryText)
                    .raisedRowBackground()
                if let loginMessage = model.loginMessage {
                    Text(loginMessage)
                        .foregroundStyle(.red)
                        .raisedRowBackground()
                }
            }
        }
        .formStyle(.grouped)
        .scrollContentBackground(.hidden)
        .background(.takeOffWindowBackground)
        .frame(width: 460)
        .fixedSize(horizontal: false, vertical: true)
        .sheet(isPresented: Bindable(model).isShowingAppPicker) {
            AppPickerSheet(model: model)
        }
    }

    private func toggleRecording() {
        if model.isRecording {
            model.cancelRecording()
            return
        }
        model.startRecording()
    }
}

extension View {
    /// Fills a settings row with the raised surface colour; applied per row because a Section may not pass it on.
    func raisedRowBackground() -> some View {
        listRowBackground(Color.takeOffRaisedSurface)
    }
}
