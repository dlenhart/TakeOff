import AppKit
import SwiftUI
import TakeOffCore

/// The sheet on the settings window where the user ticks the apps to rank first.
struct AppPickerSheet: View {
    /// The state shown and the commands for the user's changes.
    let model: SettingsWindowModel

    private static let iconSize: CGFloat = 20

    /// The filter, the list (or why there is none), and the footer.
    var body: some View {
        VStack(spacing: 0) {
            TextField("Filter", text: Bindable(model).appPickerQuery)
                .textFieldStyle(.roundedBorder)
                .padding(12)
            content
            footer
        }
        .frame(width: 400, height: 500)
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
            let rows = model.appPickerRows
            List(rows) { row in
                HStack(spacing: 8) {
                    Toggle(
                        isOn: Binding(get: { row.isChosen }, set: { _ in model.toggleChoice(of: row.id) })
                    ) {
                        HStack(spacing: 8) {
                            SmallIconView(icon: model.smallIcons.icon(for: row.application), size: Self.iconSize)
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
            .scrollContentBackground(.hidden)
        }
    }

    private var footer: some View {
        HStack {
            Text(model.chosenCountText)
                .foregroundStyle(.takeOffMutedText)
            Spacer()
            Button("Done") { model.isShowingAppPicker = false }
                .keyboardShortcut(.defaultAction)
        }
        .padding(12)
    }
}
