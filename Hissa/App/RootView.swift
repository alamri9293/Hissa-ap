import SwiftUI

/// Hosts the first-launch name card, the cinematic greeting that plays on every launch,
/// and the main interface underneath it.
struct RootView: View {
    @AppStorage(SettingsKeys.userName) private var userName = ""
    @AppStorage(SettingsKeys.language) private var languageRaw = AppLanguage.system.rawValue
    @State private var showSplash = true
    @Namespace private var greetingNamespace

    var body: some View {
        let code = LocalizationBundle.resolvedLanguageCode()
        ZStack {
            Theme.background.ignoresSafeArea()

            HomeView(greetingNamespace: greetingNamespace, isSplashActive: showSplash || userName.isEmpty)
                .opacity(showSplash || userName.isEmpty ? 0 : 1)
                .allowsHitTesting(!(showSplash || userName.isEmpty))

            if userName.isEmpty {
                OnboardingNameView { name in
                    withAnimation(.spring(response: 0.7, dampingFraction: 0.82)) {
                        userName = name
                        showSplash = true
                    }
                }
                .transition(.opacity.combined(with: .scale(scale: 1.04)))
                .zIndex(3)
            } else if showSplash {
                CinematicSplashView(name: userName, namespace: greetingNamespace) {
                    withAnimation(.spring(response: 0.7, dampingFraction: 0.82)) {
                        showSplash = false
                    }
                }
                .transition(.opacity)
                .zIndex(2)
            }
        }
        .id(code + "|" + languageRaw)
        .environment(\.layoutDirection, code == "ar" ? .rightToLeft : .leftToRight)
        .environment(\.locale, Locale(identifier: code))
        .preferredColorScheme(.dark)
        .tint(Theme.cyan)
    }
}
