import SwiftUI
import UIKit

struct RootView: View {
    @Environment(\.colorScheme) private var systemScheme
    @AppStorage(SettingsKey.theme) private var themeRaw = AppTheme.system.rawValue
    @AppStorage(SettingsKey.tint) private var tintRaw = AppTint.coral.rawValue
    @AppStorage(SettingsKey.motion) private var motion = true

    private var appTheme: AppTheme {
        AppTheme(rawValue: themeRaw) ?? .system
    }

    private var theme: Theme {
        let scheme = appTheme.colorScheme ?? systemScheme
        return Theme(scheme, tint: AppTint(rawValue: tintRaw) ?? .coral)
    }

    var body: some View {
        SnifferView()
            .environment(\.theme, theme)
            .transaction { transaction in
                if !motion {
                    transaction.disablesAnimations = true
                }
            }
            .preferredColorScheme(appTheme.colorScheme)
            .onOpenURL { url in
                let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems
                if let raw = items?.first(where: { $0.name == "url" })?.value {
                    NotificationCenter.default.post(name: .openInBrowser, object: raw)
                }
            }
    }
}

struct RootView_Previews: PreviewProvider {
    static var previews: some View {
        RootView()
    }
}
