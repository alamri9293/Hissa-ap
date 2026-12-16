import SwiftData
import SwiftUI

struct HomeView: View {
    let greetingNamespace: Namespace.ID
    let isSplashActive: Bool

    enum EditorTarget: Identifiable {
        case new
        case edit(Course)

        var id: String {
            switch self {
            case .new: return "new"
            case .edit(let course): return course.id.uuidString
            }
        }
    }

    @Environment(\.modelContext) private var modelContext
    @Query(sort: \Course.createdAt, order: .forward) private var courses: [Course]
    @AppStorage(SettingsKeys.userName) private var userName = ""

    @State private var path = NavigationPath()
    @State private var editorTarget: EditorTarget?
    @State private var showSettings = false
    @State private var recordingCourse: Course?
    @State private var showRecordPicker = false
    @State private var courseToDelete: Course?
    @State private var appeared = false

    private let columns = [GridItem(.flexible(), spacing: 14), GridItem(.flexible(), spacing: 14)]

    private var allLectures: [Lecture] {
        courses.flatMap(\.lectures)
    }

    var body: some View {
        NavigationStack(path: $path) {
            ZStack {
                AuraBackground()

                ScrollView {
                    VStack(alignment: .leading, spacing: 24) {
                        header
                        stats
                        quickRecordCard
                        coursesSection
                    }
                    .padding(.horizontal, 20)
                    .padding(.top, 8)
                    .padding(.bottom, 48)
                }
                .scrollIndicators(.hidden)
            }
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: Course.self) { course in
                CourseDetailView(course: course)
            }
            .navigationDestination(for: Lecture.self) { lecture in
                LectureDetailView(lecture: lecture)
            }
        }
        .sheet(item: $editorTarget) { target in
            switch target {
            case .new:
                CourseEditorSheet(course: nil, allowsDelete: false)
            case .edit(let course):
                CourseEditorSheet(course: course, allowsDelete: false)
            }
        }
        .sheet(isPresented: $showSettings) {
            SettingsView()
        }
        .fullScreenCover(item: $recordingCourse) { course in
            RecordingView(course: course)
        }
        .confirmationDialog(L("home.record.pick"), isPresented: $showRecordPicker, titleVisibility: .visible) {
            ForEach(coursesByActivity) { course in
                Button(course.name) {
                    recordingCourse = course
                }
            }
            Button(L("common.cancel"), role: .cancel) {}
        }
        .confirmationDialog(
            L("course.delete.title"),
            isPresented: Binding(get: { courseToDelete != nil }, set: { if !$0 { courseToDelete = nil } }),
            titleVisibility: .visible
        ) {
            Button(L("course.delete.confirm"), role: .destructive) {
                if let course = courseToDelete {
                    delete(course)
                }
                courseToDelete = nil
            }
            Button(L("common.cancel"), role: .cancel) {
                courseToDelete = nil
            }
        } message: {
            Text(L("course.delete.message"))
        }
        .onAppear {
            appeared = true
        }
    }

    // MARK: - Sections

    private var header: some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 8) {
                Text(Date.now, format: .dateTime.weekday(.wide).day().month(.wide))
                    .font(.system(size: 14, weight: .semibold, design: .rounded))
                    .foregroundStyle(Theme.textSecondary)
                    .textCase(nil)
                Text(Greeting.line(name: userName))
                    .font(.system(size: 30, weight: .bold, design: .rounded))
                    .foregroundStyle(Theme.signatureGradient)
                    .lineLimit(2)
                    .minimumScaleFactor(0.7)
                    .shadow(color: Theme.electricViolet.opacity(0.45), radius: 14)
                    .matchedGeometryEffect(id: "greeting", in: greetingNamespace, isSource: !isSplashActive)
                Text(Greeting.subtitle())
                    .font(.system(size: 15, weight: .medium, design: .rounded))
                    .foregroundStyle(Theme.textSecondary)
            }
            Spacer(minLength: 8)
            CircleIconButton(systemName: "gearshape.fill") {
                showSettings = true
            }
        }
        .padding(.top, 12)
    }

    private var stats: some View {
        let lectures = allLectures
        let totalSeconds = lectures.reduce(0) { $0 + $1.duration }
        let photoCount = lectures.reduce(0) { $0 + $1.photos.count }
        let markerCount = lectures.reduce(0) { $0 + $1.markers.count }
        return HStack(spacing: 10) {
            StatPill(systemName: "waveform", value: "\(lectures.count)", label: L("home.stats.lectures"), tint: Theme.electricViolet)
            StatPill(systemName: "clock.fill", value: TimeFormat.duration(totalSeconds), label: L("home.stats.hours"), tint: Theme.cyan)
            StatPill(systemName: "star.fill", value: "\(markerCount)", label: L("home.stats.markers"), tint: Theme.amber)
            StatPill(systemName: "photo.fill", value: "\(photoCount)", label: L("home.stats.photos"), tint: Theme.rose)
        }
        .staggeredAppear(index: 0, isVisible: appeared)
    }

    private var quickRecordCard: some View {
        Button {
            startQuickRecording()
        } label: {
            HStack(spacing: 16) {
                ZStack {
                    Circle()
                        .fill(RadialGradient(colors: [Theme.recordRed, Theme.recordRed.opacity(0.4)], center: .center, startRadius: 2, endRadius: 30))
                        .frame(width: 58, height: 58)
                        .shadow(color: Theme.recordRed.opacity(0.7), radius: 16)
                    Image(systemName: "mic.fill")
                        .font(.system(size: 24, weight: .bold))
                        .foregroundStyle(Color.white)
                        .symbolEffect(.pulse, options: .repeating)
                }
                VStack(alignment: .leading, spacing: 4) {
                    Text(L("home.record.title"))
                        .font(.system(size: 19, weight: .bold, design: .rounded))
                        .foregroundStyle(Theme.textPrimary)
                    Text(courses.isEmpty ? L("home.record.subtitle.empty") : L("home.record.subtitle"))
                        .font(.system(size: 13, weight: .medium, design: .rounded))
                        .foregroundStyle(Theme.textSecondary)
                        .multilineTextAlignment(.leading)
                }
                Spacer()
                Image(systemName: "chevron.forward")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(Theme.textTertiary)
            }
            .padding(18)
            .glassCard(cornerRadius: 26, glow: Theme.recordRed, strength: 0.8)
        }
        .buttonStyle(PressableButtonStyle())
        .staggeredAppear(index: 1, isVisible: appeared)
    }

    private var coursesSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                SectionTitle(title: L("home.courses"), trailing: courses.isEmpty ? nil : "\(courses.count)")
                Button {
                    Haptics.impact(.light)
                    editorTarget = .new
                } label: {
                    Image(systemName: "plus")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(Color.white)
                        .frame(width: 34, height: 34)
                        .background(Theme.signatureGradient, in: Circle())
                        .shadow(color: Theme.electricViolet.opacity(0.6), radius: 10)
                }
                .buttonStyle(PressableButtonStyle(scale: 0.88))
            }

            if courses.isEmpty {
                emptyCourses
            } else {
                LazyVGrid(columns: columns, spacing: 14) {
                    ForEach(Array(courses.enumerated()), id: \.element.id) { index, course in
                        NavigationLink(value: course) {
                            CourseCard(course: course)
                        }
                        .buttonStyle(PressableButtonStyle())
                        .contextMenu {
                            Button {
                                recordingCourse = course
                            } label: {
                                Label(L("course.record"), systemImage: "mic.fill")
                            }
                            Button {
                                editorTarget = .edit(course)
                            } label: {
                                Label(L("course.edit"), systemImage: "pencil")
                            }
                            Button(role: .destructive) {
                                courseToDelete = course
                            } label: {
                                Label(L("course.delete"), systemImage: "trash")
                            }
                        }
                        .staggeredAppear(index: index + 2, isVisible: appeared)
                    }
                }
            }
        }
    }

    private var emptyCourses: some View {
        VStack(spacing: 14) {
            GlowIcon(systemName: "books.vertical.fill", colors: [Theme.electricViolet, Theme.cyan], size: 56)
            Text(L("home.empty.title"))
                .font(.system(size: 18, weight: .bold, design: .rounded))
                .foregroundStyle(Theme.textPrimary)
            Text(L("home.empty.subtitle"))
                .font(.system(size: 14, weight: .medium, design: .rounded))
                .foregroundStyle(Theme.textSecondary)
                .multilineTextAlignment(.center)
            GlowCapsuleButton(title: L("home.empty.action"), systemImage: "plus") {
                editorTarget = .new
            }
            .padding(.top, 4)
        }
        .padding(24)
        .frame(maxWidth: .infinity)
        .glassCard(cornerRadius: 28)
        .staggeredAppear(index: 2, isVisible: appeared)
    }

    // MARK: - Actions

    private var coursesByActivity: [Course] {
        courses.sorted { $0.lastActivity > $1.lastActivity }
    }

    private func startQuickRecording() {
        Haptics.impact(.medium)
        if courses.isEmpty {
            editorTarget = .new
        } else if courses.count == 1 {
            recordingCourse = courses.first
        } else {
            showRecordPicker = true
        }
    }

    private func delete(_ course: Course) {
        for lecture in course.lectures {
            FileStore.deleteLecture(lecture.id)
        }
        withAnimation(.spring(response: 0.5, dampingFraction: 0.8)) {
            modelContext.delete(course)
            try? modelContext.save()
        }
        Haptics.warning()
    }
}
