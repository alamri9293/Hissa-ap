import SwiftUI

/// Quick whiteboard camera. Every shot is stamped with the second of the recording
/// at the moment the shutter is pressed.
struct CameraCaptureView: View {
    let recorder: AudioRecorderService
    let onCapture: (Data, TimeInterval) -> Void
    let onClose: () -> Void

    @Environment(\.openURL) private var openURL
    @State private var camera = CameraService()
    @State private var authorization: Bool?
    @State private var flash = false
    @State private var shots = 0
    @State private var isCapturing = false

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            if authorization == true {
                CameraPreview(session: camera.session)
                    .ignoresSafeArea()
                    .overlay {
                        // Rule-of-thirds guides to help frame the board.
                        GeometryReader { geo in
                            Path { path in
                                let width = geo.size.width
                                let height = geo.size.height
                                for fraction in [1.0 / 3.0, 2.0 / 3.0] {
                                    path.move(to: CGPoint(x: width * fraction, y: 0))
                                    path.addLine(to: CGPoint(x: width * fraction, y: height))
                                    path.move(to: CGPoint(x: 0, y: height * fraction))
                                    path.addLine(to: CGPoint(x: width, y: height * fraction))
                                }
                            }
                            .stroke(Color.white.opacity(0.12), lineWidth: 0.8)
                        }
                        .ignoresSafeArea()
                        .allowsHitTesting(false)
                    }
            } else if authorization == false {
                deniedView
            } else {
                ProgressView()
                    .tint(Color.white)
            }

            Color.white
                .opacity(flash ? 0.85 : 0)
                .ignoresSafeArea()
                .allowsHitTesting(false)

            VStack {
                HStack {
                    CircleIconButton(systemName: "chevron.down") {
                        onClose()
                    }
                    Spacer()
                    HStack(spacing: 8) {
                        Circle()
                            .fill(Theme.recordRed)
                            .frame(width: 8, height: 8)
                            .shadow(color: Theme.recordRed, radius: 5)
                        Text(TimeFormat.clock(recorder.elapsed))
                            .font(.system(size: 15, weight: .bold, design: .rounded).monospacedDigit())
                            .foregroundStyle(Color.white)
                            .contentTransition(.numericText())
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 9)
                    .background(.ultraThinMaterial, in: Capsule())
                    .environment(\.layoutDirection, .leftToRight)
                }
                .padding(.horizontal, 20)
                .padding(.top, 8)

                Spacer()

                Text(L("camera.hint"))
                    .font(.system(size: 13, weight: .semibold, design: .rounded))
                    .foregroundStyle(Color.white.opacity(0.85))
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .background(.ultraThinMaterial, in: Capsule())
                    .padding(.bottom, 18)

                HStack {
                    VStack(spacing: 4) {
                        Text(verbatim: "\(shots)")
                            .font(.system(size: 22, weight: .bold, design: .rounded).monospacedDigit())
                            .foregroundStyle(Theme.cyan)
                            .contentTransition(.numericText())
                        Text(L("camera.shots"))
                            .font(.system(size: 11, weight: .semibold, design: .rounded))
                            .foregroundStyle(Color.white.opacity(0.7))
                    }
                    .frame(width: 80)

                    Spacer()

                    Button(action: shoot) {
                        ZStack {
                            Circle()
                                .strokeBorder(Color.white, lineWidth: 4)
                                .frame(width: 84, height: 84)
                            Circle()
                                .fill(isCapturing ? Theme.cyan : Color.white)
                                .frame(width: 68, height: 68)
                                .scaleEffect(isCapturing ? 0.86 : 1)
                        }
                        .shadow(color: Theme.cyan.opacity(0.6), radius: 14)
                        .animation(.spring(response: 0.25, dampingFraction: 0.6), value: isCapturing)
                    }
                    .buttonStyle(PressableButtonStyle(scale: 0.9))
                    .disabled(authorization != true)

                    Spacer()

                    Button {
                        Haptics.impact(.light)
                        onClose()
                    } label: {
                        Text(L("camera.done"))
                            .font(.system(size: 16, weight: .bold, design: .rounded))
                            .foregroundStyle(Color.white)
                            .frame(width: 80, height: 44)
                            .background(.ultraThinMaterial, in: Capsule())
                    }
                    .buttonStyle(PressableButtonStyle())
                }
                .padding(.horizontal, 24)
                .padding(.bottom, 26)
                .environment(\.layoutDirection, .leftToRight)
            }
        }
        .task {
            let granted = await CameraService.requestAccess()
            authorization = granted
            if granted {
                camera.start()
            }
        }
        .onDisappear {
            camera.stop()
        }
    }

    private var deniedView: some View {
        VStack(spacing: 14) {
            Image(systemName: "camera.fill")
                .font(.system(size: 40, weight: .semibold))
                .foregroundStyle(Theme.cyan)
            Text(L("camera.denied.title"))
                .font(.system(size: 18, weight: .bold, design: .rounded))
                .foregroundStyle(Color.white)
            Text(L("camera.denied.message"))
                .font(.system(size: 14, weight: .medium, design: .rounded))
                .foregroundStyle(Theme.textSecondary)
                .multilineTextAlignment(.center)
            Button(L("record.permission.settings")) {
                if let url = URL(string: UIApplication.openSettingsURLString) {
                    openURL(url)
                }
            }
            .font(.system(size: 15, weight: .bold, design: .rounded))
            .foregroundStyle(Theme.cyan)
        }
        .padding(28)
        .glassCard(cornerRadius: 28, glow: Theme.cyan)
        .padding(24)
    }

    private func shoot() {
        guard !isCapturing, authorization == true else { return }
        isCapturing = true
        let timestamp = recorder.elapsed
        Haptics.impact(.rigid)
        Task {
            withAnimation(.easeOut(duration: 0.06)) {
                flash = true
            }
            try? await Task.sleep(for: .milliseconds(90))
            withAnimation(.easeIn(duration: 0.35)) {
                flash = false
            }
            if let data = await camera.capture() {
                onCapture(data, timestamp)
                withAnimation(.spring(response: 0.4, dampingFraction: 0.7)) {
                    shots += 1
                }
            } else {
                Haptics.error()
            }
            isCapturing = false
        }
    }
}
