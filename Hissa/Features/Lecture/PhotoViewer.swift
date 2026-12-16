import SwiftUI

/// Full-screen paging viewer for whiteboard photos, shown as an overlay so the
/// player underneath keeps its state.
struct PhotoViewer: View {
    let photos: [ScrubberPhoto]
    let onPlayFrom: (TimeInterval) -> Void
    let onClose: () -> Void

    @State private var selection: Int

    init(photos: [ScrubberPhoto], startIndex: Int, onPlayFrom: @escaping (TimeInterval) -> Void, onClose: @escaping () -> Void) {
        self.photos = photos
        self.onPlayFrom = onPlayFrom
        self.onClose = onClose
        _selection = State(initialValue: min(max(0, startIndex), max(0, photos.count - 1)))
    }

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            TabView(selection: $selection) {
                ForEach(photos) { photo in
                    ZoomablePhoto(url: photo.url)
                        .tag(photo.index)
                }
            }
            .tabViewStyle(.page(indexDisplayMode: .never))
            .ignoresSafeArea()

            VStack {
                HStack {
                    CircleIconButton(systemName: "xmark") {
                        onClose()
                    }
                    Spacer()
                    if photos.indices.contains(selection) {
                        Text(verbatim: "\(selection + 1) / \(photos.count)")
                            .font(.system(size: 14, weight: .bold, design: .rounded).monospacedDigit())
                            .foregroundStyle(Color.white)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 8)
                            .background(.ultraThinMaterial, in: Capsule())
                            .contentTransition(.numericText())
                    }
                }
                .padding(.horizontal, 20)
                .padding(.top, 8)
                .environment(\.layoutDirection, .leftToRight)

                Spacer()

                if photos.indices.contains(selection) {
                    let photo = photos[selection]
                    Button {
                        Haptics.impact(.medium)
                        onPlayFrom(max(0, photo.timestamp - 5))
                    } label: {
                        HStack(spacing: 10) {
                            Image(systemName: "play.fill")
                            Text(LF("viewer.play_from", TimeFormat.clock(photo.timestamp)))
                        }
                        .font(.system(size: 16, weight: .bold, design: .rounded))
                        .foregroundStyle(Color.black)
                        .padding(.horizontal, 22)
                        .frame(height: 52)
                        .background(
                            LinearGradient(colors: [Theme.cyan, Theme.mint], startPoint: .leading, endPoint: .trailing),
                            in: Capsule()
                        )
                        .shadow(color: Theme.cyan.opacity(0.6), radius: 16)
                    }
                    .buttonStyle(PressableButtonStyle())
                    .padding(.bottom, 30)
                }
            }
        }
        .statusBarHidden(true)
        .sensoryFeedback(.selection, trigger: selection)
    }
}

private struct ZoomablePhoto: View {
    let url: URL

    @State private var image: UIImage?
    @State private var scale: CGFloat = 1
    @State private var lastScale: CGFloat = 1
    @State private var offset: CGSize = .zero
    @State private var lastOffset: CGSize = .zero

    var body: some View {
        GeometryReader { geo in
            ZStack {
                if let image {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFit()
                        .scaleEffect(scale)
                        .offset(offset)
                        .frame(width: geo.size.width, height: geo.size.height)
                        .gesture(magnification)
                        .simultaneousGesture(scale > 1.01 ? pan : nil)
                        .onTapGesture(count: 2) {
                            withAnimation(.spring(response: 0.4, dampingFraction: 0.8)) {
                                if scale > 1.01 {
                                    reset()
                                } else {
                                    scale = 2.5
                                    lastScale = 2.5
                                }
                            }
                        }
                } else {
                    ProgressView()
                        .tint(Color.white)
                        .frame(width: geo.size.width, height: geo.size.height)
                }
            }
        }
        .task(id: url) {
            image = await ThumbnailLoader.load(url: url, maxPixel: 2400)
        }
    }

    private var magnification: some Gesture {
        MagnifyGesture()
            .onChanged { value in
                scale = min(5, max(1, lastScale * value.magnification))
            }
            .onEnded { _ in
                lastScale = scale
                if scale <= 1.01 {
                    withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) {
                        reset()
                    }
                }
            }
    }

    private var pan: some Gesture {
        DragGesture()
            .onChanged { value in
                offset = CGSize(
                    width: lastOffset.width + value.translation.width,
                    height: lastOffset.height + value.translation.height
                )
            }
            .onEnded { _ in
                lastOffset = offset
            }
    }

    private func reset() {
        scale = 1
        lastScale = 1
        offset = .zero
        lastOffset = .zero
    }
}
