import SwiftData
import SwiftUI

struct CourseDetailView: View {
    let course: Course

    @Environment(\.modelContext) private var modelContext
    @State private var isRecording = false
    @State private var showEditor = false
    @State private var lectureToDelete: Lecture?
    @State private var lectureToRename: Lecture?
    @State private var renameText = ""
    @State private var appeared = false

    private var palette: Theme.CoursePalette { Theme.palette(course.colorIndex) }

    private var lectures: [Lecture] {
        course.lectures.sorted { $0.createdAt > $1.createdAt }
    }

    var body: some View {
        ZStack {
            AuraBackground(intensity: 0.9, tint: palette.primary)

            ScrollView {
                VStack(spacing: 20) {
                    hero
                    recordButton
                    if lectures.isEmpty {
                        emptyState
                    } else {
                        SectionTitle(title: L("course.lectures"), trailing: "\(lectures.count)")
                            .padding(.top, 4)
                        LazyVStack(spacing: 12) {
                            ForEach(Array(lectures.enumerated()), id: \.element.id) { index, lecture in
                                NavigationLink(value: lecture) {
                                    LectureRow(lecture: lecture, tint: palette.primary)
                                }
                                .buttonStyle(PressableButtonStyle(scale: 0.97))
                                .contextMenu {
                                    Button {
                                        renameText = lecture.title
                                        lectureToRename = lecture
                                    } label: {
                                        Label(L("lecture.rename"), systemImage: "pencil")
                                    }
                                    Button(role: .destructive) {
                                        lectureToDelete = lecture
                                    } label: {
                                        Label(L("lecture.delete"), systemImage: "trash")
                                    }
                                }
                                .staggeredAppear(index: index, isVisible: appeared)
                            }
                        }
                    }
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 40)
            }
            .scrollIndicators(.hidden)
        }
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        .toolbarBackground(.hidden, for: .navigationBar)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    showEditor = true
                } label: {
                    Image(systemName: "slider.horizontal.3")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(Color.white)
                }
            }
        }
        .fullScreenCover(isPresented: $isRecording) {
            RecordingView(course: course)
        }
        .sheet(isPresented: $showEditor) {
            CourseEditorSheet(course: course, allowsDelete: false)
        }
        .alert(
            L("lecture.rename"),
            isPresented: Binding(get: { lectureToRename != nil }, set: { if !$0 { lectureToRename = nil } })
        ) {
            TextField(L("lecture.rename.placeholder"), text: $renameText)
            Button(L("common.save")) {
                let value = renameText.trimmingCharacters(in: .whitespacesAndNewlines)
                if let lecture = lectureToRename, !value.isEmpty {
                    lecture.title = String(value.prefix(80))
                    try? modelContext.save()
                    Haptics.success()
                }
                lectureToRename = nil
            }
            Button(L("common.cancel"), role: .cancel) {
                lectureToRename = nil
            }
        }
        .confirmationDialog(
            L("lecture.delete.title"),
            isPresented: Binding(get: { lectureToDelete != nil }, set: { if !$0 { lectureToDelete = nil } }),
            titleVisibility: .visible
        ) {
            Button(L("lecture.delete.confirm"), role: .destructive) {
                if let lecture = lectureToDelete {
                    FileStore.deleteLecture(lecture.id)
                    withAnimation(.spring(response: 0.45, dampingFraction: 0.8)) {
                        modelContext.delete(lecture)
                        try? modelContext.save()
                    }
                    Haptics.warning()
                }
                lectureToDelete = nil
            }
            Button(L("common.cancel"), role: .cancel) {
                lectureToDelete = nil
            }
        } message: {
            Text(L("lecture.delete.message"))
        }
        .onAppear {
            appeared = true
        }
    }

    private var hero: some View {
        VStack(spacing: 14) {
            ZStack {
                Circle()
                    .fill(RadialGradient(colors: [palette.primary.opacity(0.55), .clear], center: .center, startRadius: 0, endRadius: 80))
                    .frame(width: 160, height: 160)
                    .blur(radius: 8)
                Circle()
                    .fill(Theme.gradient(for: palette))
                    .frame(width: 82, height: 82)
                    .shadow(color: palette.primary.opacity(0.8), radius: 22)
                Image(systemName: course.symbol)
                    .font(.system(size: 36, weight: .semibold))
                    .foregroundStyle(Color.white)
                    .symbolEffect(.bounce, value: appeared)
            }
            .frame(height: 130)

            Text(course.name)
                .font(.system(size: 28, weight: .bold, design: .rounded))
                .foregroundStyle(Theme.textPrimary)
                .multilineTextAlignment(.center)

            HStack(spacing: 18) {
                Label(LF("course.lectures_count", course.lectures.count), systemImage: "waveform")
                Label(TimeFormat.duration(course.totalDuration), systemImage: "clock")
            }
            .font(.system(size: 13, weight: .semibold, design: .rounded))
            .foregroundStyle(Theme.textSecondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 4)
    }

    private var recordButton: some View {
        GlowCapsuleButton(
            title: L("course.record.new"),
            systemImage: "mic.fill",
            colors: [Theme.recordRed, palette.primary]
        ) {
            isRecording = true
        }
    }

    private var emptyState: some View {
        VStack(spacing: 12) {
            Image(systemName: "waveform.badge.mic")
                .font(.system(size: 40, weight: .semibold))
                .foregroundStyle(Theme.gradient(for: palette))
                .symbolEffect(.pulse, options: .repeating)
            Text(L("course.empty.title"))
                .font(.system(size: 17, weight: .bold, design: .rounded))
                .foregroundStyle(Theme.textPrimary)
            Text(L("course.empty.subtitle"))
                .font(.system(size: 14, weight: .medium, design: .rounded))
                .foregroundStyle(Theme.textSecondary)
                .multilineTextAlignment(.center)
        }
        .padding(24)
        .frame(maxWidth: .infinity)
        .glassCard(cornerRadius: 26, glow: palette.primary, strength: 0.7)
    }
}
