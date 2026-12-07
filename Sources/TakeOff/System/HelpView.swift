import SwiftUI

/// The help window: headed groups of lines and an OK button.
struct HelpView: View {
    /// The text, with the current shortcut.
    let model: HelpWindowModel
    /// Closes through the controller, same as the close button.
    let onDismiss: () -> Void
    /// Closes this window and opens About in its place.
    let onShowAbout: () -> Void

    /// Groups, then About and OK.
    var body: some View {
        VStack(alignment: .leading, spacing: WindowLayout.helpGroupSpacing) {
            ForEach(model.groups, id: \.heading, content: groupView)
            HStack {
                Spacer()
                Button(UserText.Help.aboutButton, action: onShowAbout)
                Button(UserText.Help.okButton, action: onDismiss)
                    .keyboardShortcut(.defaultAction)
            }
        }
        .padding(WindowLayout.contentPadding)
        .frame(width: WindowLayout.formWidth)
        .fixedSize(horizontal: false, vertical: true)
        .background(.takeOffWindowBackground)
    }

    private func groupView(_ group: UserText.Help.Group) -> some View {
        VStack(alignment: .leading, spacing: WindowLayout.helpLineSpacing) {
            Text(group.heading)
                .font(.headline)
                .foregroundStyle(.takeOffPrimaryText)
            ForEach(group.lines, id: \.self) { line in
                lineText(line)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    // Leading label in bold and brighter.
    private func lineText(_ line: String) -> Text {
        let parts = UserText.Help.labelAndText(of: line)
        let text = Text(parts.text).foregroundStyle(.takeOffMutedText)
        guard let label = parts.label else { return text }
        return Text("\(Text(label).bold().foregroundStyle(.takeOffPrimaryText))\(text)")
    }
}
