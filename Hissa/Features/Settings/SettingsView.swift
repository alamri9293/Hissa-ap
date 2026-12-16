import SwiftUI

struct SettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL

    @AppStorage(SettingsKeys.userName) private var userName = ""
    @AppStorage(SettingsKeys.language) private var languageRaw = AppLanguage.system.rawValue
    @AppStorage(SettingsKeys.geminiModel) private var geminiModel = SettingsKeys.defaultModel
    @AppStorage(SettingsKeys.haptics) private var hapticsEnabled = true

    @State private var nameDraft = ""
    @State private var keyDraft = ""
    @State private var revealKey = false
    @State private var keyLocation = SecretStore.location
    @State private var customModel = ""
    @State private var storageBytes: Int64 = 0
    @State private var toast: String?
    @State private var showClearKeyConfirm = false
    @FocusState private var focusedField: Field?

    private enum Field: Hashable {
        case name
        case key
        case model
    }

    var body: some View {
        NavigationStack {
            ZStack {
                Theme.background.ignoresSafeArea()
                AuraBackground(intensity: 0.45, tint: Theme.electricViolet)

                ScrollView {
                    VStack(spacing: 18) {
                        nameSection
                        geminiSection
                        modelSection
                        preferencesSection
                        storageSection
                        footer
                    }
                    .padding(.horizontal, 20)
                    .padding(.top, 8)
                    .padding(.bottom, 40)
                }
                .scrollIndicators(.hidden)
                .scrollDismissesKeyboard(.interactively)

                if let toast {
                    VStack {
                        Spacer()
                        ToastView(text: toast, systemImage: "checkmark.seal.fill")
                            .padding(.bottom, 28)
                    }
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
            .navigationTitle(L("settings.title"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(.hidden, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(L("common.done")) {
                        commitName()
                        dismiss()
                    }
                    .fontWeight(.bold)
                }
            }
        }
        .presentationBackground(Theme.background)
        .presentationCornerRadius(32)
        .onAppear {
            nameDraft = userName
            keyLocation = SecretStore.location
            if !SettingsKeys.modelPresets.contains(geminiModel) {
                customModel = geminiModel
            }
        }
        .task {
            storageBytes = await Task.detached(priority: .utility) {
                FileStore.totalUsageBytes()
            }.value
        }
        .confirmationDialog(L("settings.key.delete.title"), isPresented: $showClearKeyConfirm, titleVisibility: .visible) {
            Button(L("settings.key.delete"), role: .destructive) {
                SecretStore.clear()
                keyLocation = .none
                keyDraft = ""
                Haptics.warning()
            }
            Button(L("common.cancel"), role: .cancel) {}
        }
    }

    // MARK: - Sections

    private var nameSection: some View {
        SettingsCard(title: L("settings.name.section"), systemImage: "person.crop.circle.fill", colors: [Theme.electricViolet, Theme.cyan]) {
            VStack(alignment: .leading, spacing: 10) {
                TextField(L("onboarding.placeholder"), text: $nameDraft)
                    .font(.system(size: 17, weight: .semibold, design: .rounded))
                    .foregroundStyle(Theme.textPrimary)
                    .textInputAutocapitalization(.words)
                    .submitLabel(.done)
                    .focused($focusedField, equals: .name)
                    .onSubmit(commitName)
                    .padding(.horizontal, 14)
                    .frame(height: 48)
                    .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                Text(Greeting.line(name: nameDraft.trimmingCharacters(in: .whitespaces).isEmpty ? userName : nameDraft))
                    .font(.system(size: 13, weight: .medium, design: .rounded))
                    .foregroundStyle(Theme.textTertiary)
            }
        }
    }

    private var geminiSection: some View {
        SettingsCard(title: L("settings.gemini.section"), systemImage: "key.fill", colors: [Theme.amber, Theme.rose]) {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 8) {
                    Circle()
                        .fill(statusColor)
                        .frame(width: 8, height: 8)
                        .shadow(color: statusColor, radius: 4)
                    Text(statusText)
                        .font(.system(size: 13, weight: .semibold, design: .rounded))
                        .foregroundStyle(Theme.textSecondary)
                }

                HStack(spacing: 8) {
                    Group {
                        if revealKey {
                            TextField(L("settings.key.placeholder"), text: $keyDraft)
                        } else {
                            SecureField(L("settings.key.placeholder"), text: $keyDraft)
                        }
                    }
                    .font(.system(size: 15, weight: .medium, design: .monospaced))
                    .foregroundStyle(Theme.textPrimary)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .focused($focusedField, equals: .key)
                    .submitLabel(.done)
                    .onSubmit(saveKey)
                    .environment(\.layoutDirection, .leftToRight)

                    Button {
                        revealKey.toggle()
                        Haptics.selection()
                    } label: {
                        Image(systemName: revealKey ? "eye.slash.fill" : "eye.fill")
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(Theme.textSecondary)
                            .frame(width: 34, height: 34)
                    }
                    .buttonStyle(PressableButtonStyle(scale: 0.85))
                }
                .padding(.leading, 14)
                .padding(.trailing, 6)
                .frame(height: 50)
                .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 14, style: .continuous))

                HStack(spacing: 10) {
                    PasteButton(payloadType: String.self) { strings in
                        let pasted = strings.first ?? ""
                        Task { @MainActor in
                            keyDraft = pasted.trimmingCharacters(in: .whitespacesAndNewlines)
                        }
                    }
                    .buttonBorderShape(.capsule)
                    .labelStyle(.iconOnly)
                    .tint(Theme.amber)

                    Button(action: saveKey) {
                        Label(L("settings.key.save"), systemImage: "checkmark")
                            .font(.system(size: 14, weight: .bold, design: .rounded))
                            .foregroundStyle(Color.black)
                            .padding(.horizontal, 16)
                            .frame(height: 38)
                            .background(Theme.amber, in: Capsule())
                    }
                    .buttonStyle(PressableButtonStyle())
                    .disabled(keyDraft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    .opacity(keyDraft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? 0.5 : 1)

                    Spacer()

                    if keyLocation != .none {
                        Button(role: .destructive) {
                            showClearKeyConfirm = true
                        } label: {
                            Image(systemName: "trash")
                                .font(.system(size: 15, weight: .semibold))
                                .foregroundStyle(Theme.rose)
                                .frame(width: 38, height: 38)
                                .background(Theme.rose.opacity(0.12), in: Circle())
                        }
                        .buttonStyle(PressableButtonStyle(scale: 0.88))
                        .accessibilityLabel(Text(L("settings.key.delete")))
                    }
                }

                Text(L("settings.key.privacy"))
                    .font(.system(size: 12, weight: .medium, design: .rounded))
                    .foregroundStyle(Theme.textTertiary)
                    .fixedSize(horizontal: false, vertical: true)

                Button {
                    if let url = URL(string: "https://aistudio.google.com/apikey") {
                        openURL(url)
                    }
                } label: {
                    Label(L("settings.key.get"), systemImage: "arrow.up.right.square")
                        .font(.system(size: 13, weight: .bold, design: .rounded))
                        .foregroundStyle(Theme.cyan)
                }
                .buttonStyle(PressableButtonStyle())
            }
        }
    }

    private var modelSection: some View {
        SettingsCard(title: L("settings.model.section"), systemImage: "cpu.fill", colors: [Theme.cyan, Theme.violet]) {
            VStack(alignment: .leading, spacing: 12) {
                ScrollView(.horizontal) {
                    HStack(spacing: 8) {
                        ForEach(SettingsKeys.modelPresets, id: \.self) { preset in
                            let selected = geminiModel == preset
                            Button {
                                geminiModel = preset
                                customModel = ""
                                Haptics.selection()
                            } label: {
                                Text(verbatim: preset)
                                    .font(.system(size: 13, weight: .bold, design: .monospaced))
                                    .foregroundStyle(selected ? Color.black : Theme.textPrimary)
                                    .padding(.horizontal, 12)
                                    .frame(height: 36)
                                    .background(selected ? AnyShapeStyle(Theme.cyan) : AnyShapeStyle(Color.white.opacity(0.07)), in: Capsule())
                            }
                            .buttonStyle(PressableButtonStyle())
                        }
                    }
                }
                .scrollIndicators(.hidden)
                .environment(\.layoutDirection, .leftToRight)

                TextField(L("settings.model.custom"), text: $customModel)
                    .font(.system(size: 14, weight: .medium, design: .monospaced))
                    .foregroundStyle(Theme.textPrimary)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .focused($focusedField, equals: .model)
                    .submitLabel(.done)
                    .onSubmit(commitCustomModel)
                    .padding(.horizontal, 14)
                    .frame(height: 44)
                    .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .environment(\.layoutDirection, .leftToRight)

                Text(LF("settings.model.note", SettingsKeys.fallbackModel))
                    .font(.system(size: 12, weight: .medium, design: .rounded))
                    .foregroundStyle(Theme.textTertiary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var preferencesSection: some View {
        SettingsCard(title: L("settings.preferences.section"), systemImage: "slider.horizontal.3", colors: [Theme.mint, Theme.cyan]) {
            VStack(spacing: 14) {
                HStack {
                    Label(L("settings.language"), systemImage: "globe")
                        .font(.system(size: 15, weight: .semibold, design: .rounded))
                        .foregroundStyle(Theme.textPrimary)
                    Spacer()
                    Picker(L("settings.language"), selection: $languageRaw) {
                        ForEach(AppLanguage.allCases) { language in
                            Text(L(language.titleKey)).tag(language.rawValue)
                        }
                    }
                    .pickerStyle(.menu)
                    .tint(Theme.cyan)
                }

                Divider().overlay(Theme.hairline)

                Toggle(isOn: $hapticsEnabled) {
                    Label(L("settings.haptics"), systemImage: "hand.tap.fill")
                        .font(.system(size: 15, weight: .semibold, design: .rounded))
                        .foregroundStyle(Theme.textPrimary)
                }
                .tint(Theme.electricViolet)
                .onChange(of: hapticsEnabled) { _, newValue in
                    if newValue { Haptics.impact(.medium) }
                }
            }
        }
    }

    private var storageSection: some View {
        SettingsCard(title: L("settings.storage.section"), systemImage: "internaldrive.fill", colors: [Theme.rose, Theme.electricViolet]) {
            HStack {
                Text(L("settings.storage.used"))
                    .font(.system(size: 15, weight: .medium, design: .rounded))
                    .foregroundStyle(Theme.textSecondary)
                Spacer()
                Text(verbatim: TimeFormat.bytes(storageBytes))
                    .font(.system(size: 15, weight: .bold, design: .rounded).monospacedDigit())
                    .foregroundStyle(Theme.textPrimary)
            }
        }
    }

    private var footer: some View {
        VStack(spacing: 6) {
            Text(L("app.name"))
                .font(.system(size: 15, weight: .bold, design: .rounded))
                .foregroundStyle(Theme.signatureGradient)
            Text(L("settings.footer"))
                .font(.system(size: 12, weight: .medium, design: .rounded))
                .foregroundStyle(Theme.textTertiary)
                .multilineTextAlignment(.center)
        }
        .padding(.top, 8)
    }

    // MARK: - Helpers

    private var statusColor: Color {
        switch keyLocation {
        case .keychain: return Theme.mint
        case .localFallback: return Theme.amber
        case .none: return Theme.rose
        }
    }

    private var statusText: String {
        switch keyLocation {
        case .keychain: return L("settings.key.status.keychain")
        case .localFallback: return L("settings.key.status.local")
        case .none: return L("settings.key.status.none")
        }
    }

    private func commitName() {
        let trimmed = String(nameDraft.trimmingCharacters(in: .whitespacesAndNewlines).prefix(40))
        guard !trimmed.isEmpty else {
            nameDraft = userName
            return
        }
        if trimmed != userName {
            userName = trimmed
            showToast(L("settings.name.saved"))
        }
        focusedField = nil
    }

    private func saveKey() {
        let trimmed = keyDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        keyLocation = SecretStore.setAPIKey(trimmed)
        keyDraft = ""
        revealKey = false
        focusedField = nil
        Haptics.success()
        showToast(L("settings.key.saved"))
    }

    private func commitCustomModel() {
        let trimmed = customModel.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        geminiModel = trimmed
        Haptics.success()
        showToast(L("settings.model.saved"))
    }

    private func showToast(_ text: String) {
        withAnimation(.spring(response: 0.4, dampingFraction: 0.8)) {
            toast = text
        }
        Task {
            try? await Task.sleep(for: .seconds(1.6))
            withAnimation(.easeOut(duration: 0.3)) {
                toast = nil
            }
        }
    }
}

private struct SettingsCard<Content: View>: View {
    let title: String
    let systemImage: String
    let colors: [Color]
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 10) {
                GlowIcon(systemName: systemImage, colors: colors, size: 30)
                Text(title)
                    .font(.system(size: 16, weight: .bold, design: .rounded))
                    .foregroundStyle(Theme.textPrimary)
            }
            content
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .glassCard(cornerRadius: 24, glow: colors.first ?? Theme.electricViolet, strength: 0.7)
    }
}
