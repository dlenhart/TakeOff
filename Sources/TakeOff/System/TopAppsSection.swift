import AppKit
import SwiftUI
import TakeOffCore

/// The "Top apps" section: the switch and, when on, the picks and the picker button.
struct TopAppsSection: View {
    /// State and actions.
    let model: SettingsWindowModel

    /// The rows.
    var body: some View {
        Section(UserText.TopApps.section) {
            Toggle(
                UserText.TopApps.toggle,
                isOn: Binding(get: { model.isUsingChosenTopApps }, set: { model.setUsingChosenTopApps($0) })
            )
            .foregroundStyle(.takeOffPrimaryText)
            .raisedRowBackground()
            if model.isUsingChosenTopApps {
                LabeledContent(UserText.TopApps.chooseLabel) {
                    Button(UserText.TopApps.selectButton) { model.showAppPicker() }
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
            Text(UserText.TopApps.noneChosen)
                .font(.callout)
                .foregroundStyle(.takeOffMutedText)
        } else {
            HStack(spacing: WindowLayout.topAppsIconSpacing) {
                ForEach(model.chosenApplications, id: \.identity) { application in
                    SmallIconView(icon: model.smallIcons.icon(for: application), size: WindowLayout.topAppsIconSize)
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
