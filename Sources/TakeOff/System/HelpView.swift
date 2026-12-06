import SwiftUI

/// The content of the help window: three headed groups of lines and an OK button.
struct HelpView: View {
    /// The help text, with the shortcut in use worked in.
    let model: HelpWindowModel
    /// Closes the window through its controller, so closing runs exactly as it does for the close button.
    let onDismiss: () -> Void

    /// The groups, then OK at the bottom right.
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            ForEach(model.groups, id: \.heading) { group in
                VStack(alignment: .leading, spacing: 6) {
                    Text(group.heading)
                        .font(.headline)
                        .foregroundStyle(.takeOffPrimaryText)
                    ForEach(group.lines, id: \.self) { line in
                        lineText(line)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            HStack {
                Spacer()
                Button("OK", action: onDismiss)
                    .keyboardShortcut(.defaultAction)
            }
        }
        .padding(24)
        .frame(width: 460)
        .fixedSize(horizontal: false, vertical: true)
        .background(.takeOffWindowBackground)
    }

    /// The line with its leading label, if any, in bold and the brighter colour, so the eye lands on it first.
    private func lineText(_ line: String) -> Text {
        let parts = HelpText.labelAndText(of: line)
        let text = Text(parts.text).foregroundStyle(.takeOffMutedText)
        guard let label = parts.label else { return text }
        return Text("\(Text(label).bold().foregroundStyle(.takeOffPrimaryText))\(text)")
    }
}
