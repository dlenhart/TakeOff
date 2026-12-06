import AppKit
import SwiftUI

/// The content of the About window: icon, product, copyright, company and version, one per line.
struct AboutView: View {
    var body: some View {
        VStack(spacing: 8) {
            Image(nsImage: NSApp.applicationIconImage)
                .resizable()
                .frame(width: 96, height: 96)
            Text(AboutText.productLine)
                .font(.headline)
                .foregroundStyle(.takeOffPrimaryText)
            Text(AboutText.copyrightLine)
                .foregroundStyle(.takeOffPrimaryText)
            Text(AboutText.companyLine)
                .font(.headline)
                .foregroundStyle(.takeOffPrimaryText)
            Text(AboutText.versionLineForRunningApp)
                .font(.callout)
                .foregroundStyle(.takeOffMutedText)
        }
        .multilineTextAlignment(.center)
        .padding(24)
        .frame(width: 300)
        .background(.takeOffWindowBackground)
    }
}
