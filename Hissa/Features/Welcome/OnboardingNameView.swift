import SwiftUI

/// First-launch glass card that asks what to call the user.
struct OnboardingNameView: View {
    let onDone: (String) -> Void

    @State private var name = ""
    @State private var appeared = false
    @State private var orbBeat = 0
    @FocusState private var isFocused: Bool

    private var trimmedName: String {
        name.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var body: some View {
        ZStack {
            AuraBackground(intensity: 1.1)

            VStack(spacing: 24) {
                ZStack {
                    Circle()
                        .fill(RadialGradient(colors: [Theme.electricViolet.opacity(0.7), .clear], center: .center, startRadius: 0, endRadius: 60))
                        .frame(width: 120, height: 120)
                        .blur(radius: 10)
                    Image(systemName: "waveform")
                        .font(.system(size: 44, weight: .semibold))
                        .foregroundStyle(Theme.signatureGradient)
                        .symbolEffect(.variableColor.iterative.reversing, options: .repeating)
                        .symbolEffect(.bounce, value: orbBeat)
                }

                VStack(spacing: 10) {
                    Text(L("onboarding.title"))
                        .font(.system(size: 30, weight: .bold, design: .rounded))
                        .foregroundStyle(Theme.textPrimary)
                        .multilineTextAlignment(.center)
                    Text(L("onboarding.subtitle"))
                        .font(.system(size: 15, weight: .medium, design: .rounded))
                        .foregroundStyle(Theme.textSecondary)
                        .multilineTextAlignment(.center)
                }

                TextField(L("onboarding.placeholder"), text: $name)
                    .font(.system(size: 20, weight: .semibold, design: .rounded))
                    .foregroundStyle(Theme.textPrimary)
                    .multilineTextAlignment(.center)
                    .textInputAutocapitalization(.words)
                    .autocorrectionDisabled()
                    .submitLabel(.done)
                    .focused($isFocused)
                    .onSubmit(submit)
                    .padding(.vertical, 16)
                    .padding(.horizontal, 18)
                    .background {
                        RoundedRectangle(cornerRadius: 18, style: .continuous)
                            .fill(Color.white.opacity(0.06))
                    }
                    .overlay {
                        RoundedRectangle(cornerRadius: 18, style: .continuous)
                            .strokeBorder(
                                isFocused ? AnyShapeStyle(Theme.signatureGradient) : AnyShapeStyle(Color.white.opacity(0.12)),
                                lineWidth: isFocused ? 1.5 : 1
                            )
                    }
                    .animation(.spring(response: 0.4, dampingFraction: 0.8), value: isFocused)

                GlowCapsuleButton(
                    title: L("onboarding.continue"),
                    systemImage: "sparkles",
                    isEnabled: !trimmedName.isEmpty,
                    action: submit
                )
            }
            .padding(28)
            .glassCard(cornerRadius: 34, glow: Theme.electricViolet)
            .padding(.horizontal, 22)
            .scaleEffect(appeared ? 1 : 0.9)
            .opacity(appeared ? 1 : 0)
            .blur(radius: appeared ? 0 : 14)
        }
        .onAppear {
            withAnimation(.spring(response: 0.8, dampingFraction: 0.8).delay(0.15)) {
                appeared = true
            }
            Task {
                try? await Task.sleep(for: .milliseconds(700))
                isFocused = true
            }
        }
        .onChange(of: name) { _, _ in
            orbBeat += 1
        }
    }

    private func submit() {
        let value = trimmedName
        guard !value.isEmpty else {
            Haptics.warning()
            return
        }
        isFocused = false
        Haptics.success()
        onDone(String(value.prefix(40)))
    }
}
