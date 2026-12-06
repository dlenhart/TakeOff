import AppKit
import SwiftUI
import TakeOffCore

/// The Settings sheet where the user ticks their top apps.
struct AppPickerSheet: View {
    /// State and actions.
    let model: SettingsWindowModel

    /// Filter field, app list (or why there isn't one), and footer.
    var body: some View {
        VStack(spacing: 0) {
            TextField(UserText.TopApps.filterPlaceholder, text: Bindable(model).appPickerQuery)
                .textFieldStyle(.roundedBorder)
                .padding(WindowLayout.appPickerPadding)
            content
            footer
        }
        .frame(width: WindowLayout.appPickerSize.width, height: WindowLayout.appPickerSize.height)
        .background(.takeOffWindowBackground)
    }

    @ViewBuilder
    private var content: some View {
        if let catalogStatusText = model.catalogStatusText {
            Text(catalogStatusText)
                .foregroundStyle(.takeOffMutedText)
                .multilineTextAlignment(.center)
                .padding()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            List(model.appPickerRows, rowContent: rowView)
                .scrollContentBackground(.hidden)
        }
    }

    private func rowView(_ row: AppPickerRow) -> some View {
        HStack(spacing: WindowLayout.appPickerRowSpacing) {
            Toggle(isOn: Binding(get: { row.isChosen }, set: { _ in model.toggleChoice(of: row.id) })) {
                HStack(spacing: WindowLayout.appPickerRowSpacing) {
                    SmallIconView(icon: model.smallIcons.icon(for: row.application), size: WindowLayout.appPickerIconSize)
                    Text(row.application.name)
                }
            }
            .toggleStyle(.checkbox)
            .disabled(!row.isSelectable)
            Spacer()
        }
        .foregroundStyle(.takeOffPrimaryText)
        .listRowBackground(Color.takeOffRaisedSurface)
    }

    private var footer: some View {
        HStack {
            Text(model.chosenCountText)
                .foregroundStyle(.takeOffMutedText)
            Spacer()
            Button(UserText.TopApps.done) { model.isShowingAppPicker = false }
                .keyboardShortcut(.defaultAction)
        }
        .padding(WindowLayout.appPickerPadding)
    }
}
