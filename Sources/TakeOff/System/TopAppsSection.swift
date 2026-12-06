import AppKit
import SwiftUI
import TakeOffCore

/// The settings form's "Top apps" section: the switch, and when on, the picks and the button that opens the picker.
struct TopAppsSection: View {
    /// The state shown and the commands for the user's changes.
    let model: SettingsWindowModel

    private static let iconSize: CGFloat = 24

    /// The section's rows.
    var body: some View {
        Section("Top apps") {
            Toggle(
                "User sets top used apps (max 10)",
                isOn: Binding(get: { model.isUsingChosenTopApps }, set: { model.setUsingChosenTopApps($0) })
            )
            .foregroundStyle(.takeOffPrimaryText)
            .raisedRowBackground()
            if model.isUsingChosenTopApps {
                LabeledContent("Choose up to ten apps") {
                    Button("Select apps…") { model.showAppPicker() }
                }
                .foregroundStyle(.takeOffPrimaryText)
                .raisedRowBackground()
                chosenAppsRow.raisedRowBackground()
            }
        }
    }

    @ViewBuilder
    private var chosenAppsRow: some View {
        if model.chosenApplications.isEmpty {
            Text("No apps chosen yet.")
                .font(.callout)
                .foregroundStyle(.takeOffMutedText)
        } else {
            HStack(spacing: 6) {
                ForEach(model.chosenApplications, id: \.identity) { application in
                    SmallIconView(icon: model.smallIcons.icon(for: application), size: Self.iconSize)
                        .help(application.name)
                }
                Spacer()
                Text(model.chosenCountText)
                    .font(.callout)
                    .foregroundStyle(.takeOffMutedText)
            }
        }
    }
}
