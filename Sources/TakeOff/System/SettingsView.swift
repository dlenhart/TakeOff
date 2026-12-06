import SwiftUI

/// The Settings form: shortcut, top apps, launch at login.
struct SettingsView: View {
    /// State and actions.
    let model: SettingsWindowModel

    /// The form.
    var body: some View {
        Form {
            shortcutSection
            TopAppsSection(model: model)
            startupSection
        }
        .formStyle(.grouped)
        .scrollContentBackground(.hidden)
        .background(.takeOffWindowBackground)
        .frame(width: WindowLayout.formWidth)
        .fixedSize(horizontal: false, vertical: true)
        .sheet(isPresented: Bindable(model).isShowingAppPicker) {
            AppPickerSheet(model: model)
        }
    }

    private var shortcutSection: some View {
        Section(UserText.SettingsForm.shortcutSection) {
            LabeledContent(UserText.SettingsForm.openTakeOff) { recorderButton }
                .foregroundStyle(.takeOffPrimaryText)
                .raisedRowBackground()
            if !model.isRecording {
                Text(UserText.SettingsForm.spelledOutShortcut(model.spelledOutShortcutText))
                    .font(.callout)
                    .foregroundStyle(.takeOffMutedText)
                    .frame(maxWidth: .infinity, alignment: .trailing)
                    .raisedRowBackground()
            }
            Text(model.isRecording ? UserText.SettingsForm.recordingHint : UserText.SettingsForm.recordHint)
                .font(.callout)
                .foregroundStyle(.takeOffMutedText)
                .raisedRowBackground()
            if let shortcutMessage = model.shortcutMessage { errorRow(shortcutMessage) }
        }
    }

    private var recorderButton: some View {
        Button(model.isRecording ? UserText.SettingsForm.recordingPrompt : model.shortcutText, action: toggleRecording)
            .background(
                ShortcutRecorder(
                    isRecording: model.isRecording,
                    onRecord: { model.record(keyCode: $0, modifiers: $1) },
                    onCancel: { model.cancelRecording() }))
    }

    private var startupSection: some View {
        Section(UserText.SettingsForm.startupSection) {
            Toggle(UserText.SettingsForm.launchAtLogin, isOn: Binding(get: { model.isLaunchingAtLogin }, set: { model.setLaunchingAtLogin($0) }))
                .foregroundStyle(.takeOffPrimaryText)
                .raisedRowBackground()
            if let loginMessage = model.loginMessage { errorRow(loginMessage) }
        }
    }

    private func errorRow(_ message: String) -> some View {
        Text(message)
            .foregroundStyle(.red)
            .raisedRowBackground()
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
    /// Raised row colour; applied per row because Sections don't pass it down.
    func raisedRowBackground() -> some View {
        listRowBackground(Color.takeOffRaisedSurface)
    }
}
