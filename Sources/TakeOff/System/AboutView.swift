import AppKit
import SwiftUI

/// The About window: icon, product, copyright, company, version.
struct AboutView: View {
    var body: some View {
        VStack(spacing: WindowLayout.aboutLineSpacing) {
            Image(nsImage: NSApp.applicationIconImage)
                .resizable()
                .frame(width: WindowLayout.aboutIconSize, height: WindowLayout.aboutIconSize)
            Text(UserText.About.productLine)
                .font(.headline)
                .foregroundStyle(.takeOffPrimaryText)
            Text(UserText.About.copyrightLine)
                .foregroundStyle(.takeOffPrimaryText)
            Text(UserText.About.companyLine)
                .font(.headline)
                .foregroundStyle(.takeOffPrimaryText)
            Text(UserText.About.versionLineForRunningApp)
                .font(.callout)
                .foregroundStyle(.takeOffMutedText)
        }
        .multilineTextAlignment(.center)
        .padding(WindowLayout.contentPadding)
        .frame(width: WindowLayout.aboutWidth)
        .background(.takeOffWindowBackground)
    }
}
