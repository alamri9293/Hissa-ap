import SwiftUI

/// Pure OLED black screen with a barely visible clock. Recording keeps running.
/// Double-tap anywhere to return.
struct StealthModeView: View {
    let isRecording: Bool
    let onExit: () -> Void

    @State private var showHint = true

    var body: some View {
        ZStack {
            Color.black
                .ignoresSafeArea()

            TimelineView(.periodic(from: .now, by: 1)) { context in
                let minute = Calendar.current.component(.minute, from: context.date)
                // Drift slightly every minute to avoid OLED burn-in.
                let driftX = Double((minute * 37) % 41) - 20
                let driftY = Double((minute * 53) % 61) - 30
                VStack(spacing: 10) {
                    Text(context.date, format: .dateTime.hour().minute())
                        .font(.system(size: 64, weight: .thin, design: .rounded).monospacedDigit())
                        .foregroundStyle(Color.white.opacity(0.12))
                    Circle()
                        .fill(Theme.recordRed.opacity(isRecording ? 0.18 : 0.05))
                        .frame(width: 5, height: 5)
                }
                .offset(x: driftX, y: driftY)
                .animation(.easeInOut(duration: 2), value: minute)
            }

            if showHint {
                VStack {
                    Spacer()
                    Text(L("stealth.hint"))
                        .font(.system(size: 13, weight: .medium, design: .rounded))
                        .foregroundStyle(Color.white.opacity(0.35))
                        .padding(.bottom, 40)
                }
                .transition(.opacity)
            }
        }
        .contentShape(Rectangle())
        .onTapGesture(count: 2) {
            onExit()
        }
        .statusBarHidden(true)
        .persistentSystemOverlays(.hidden)
        .onAppear {
            UIApplication.shared.isIdleTimerDisabled = true
            Task {
                try? await Task.sleep(for: .seconds(2.5))
                withAnimation(.easeOut(duration: 1)) {
                    showHint = false
                }
            }
        }
        .onDisappear {
            UIApplication.shared.isIdleTimerDisabled = false
        }
    }
}
