import SwiftData
import SwiftUI

struct CourseEditorSheet: View {
    let course: Course?
    let allowsDelete: Bool

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext

    @State private var name: String
    @State private var colorIndex: Int
    @State private var symbol: String
    @FocusState private var nameFocused: Bool

    private let symbolColumns = Array(repeating: GridItem(.flexible(), spacing: 10), count: 4)

    init(course: Course?, allowsDelete: Bool) {
        self.course = course
        self.allowsDelete = allowsDelete
        _name = State(initialValue: course?.name ?? "")
        _colorIndex = State(initialValue: course?.colorIndex ?? Int.random(in: 0..<Theme.coursePalettes.count))
        _symbol = State(initialValue: course?.symbol ?? Theme.courseSymbols[0])
    }

    private var trimmedName: String {
        name.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var body: some View {
        let palette = Theme.palette(colorIndex)
        NavigationStack {
            ZStack {
                AuraBackground(intensity: 0.8, tint: palette.primary)

                ScrollView {
                    VStack(spacing: 22) {
                        preview(palette: palette)

                        VStack(alignment: .leading, spacing: 10) {
                            Text(L("editor.name"))
                                .font(.system(size: 14, weight: .semibold, design: .rounded))
                                .foregroundStyle(Theme.textSecondary)
                            TextField(L("editor.name.placeholder"), text: $name)
                                .font(.system(size: 18, weight: .semibold, design: .rounded))
                                .foregroundStyle(Theme.textPrimary)
                                .focused($nameFocused)
                                .submitLabel(.done)
                                .padding(16)
                                .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                                .overlay {
                                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                                        .strokeBorder(nameFocused ? palette.primary.opacity(0.8) : Color.white.opacity(0.1), lineWidth: 1)
                                }
                        }
                        .padding(18)
                        .glassCard(cornerRadius: 24, glow: palette.primary, strength: 0.6)

                        VStack(alignment: .leading, spacing: 14) {
                            Text(L("editor.color"))
                                .font(.system(size: 14, weight: .semibold, design: .rounded))
                                .foregroundStyle(Theme.textSecondary)
                            HStack(spacing: 0) {
                                ForEach(Theme.coursePalettes.indices, id: \.self) { index in
                                    let option = Theme.coursePalettes[index]
                                    Button {
                                        Haptics.selection()
                                        withAnimation(.spring(response: 0.4, dampingFraction: 0.7)) {
                                            colorIndex = index
                                        }
                                    } label: {
                                        Circle()
                                            .fill(Theme.gradient(for: option))
                                            .frame(width: 30, height: 30)
                                            .overlay {
                                                Circle()
                                                    .strokeBorder(Color.white, lineWidth: colorIndex == index ? 2.5 : 0)
                                                    .padding(-5)
                                            }
                                            .shadow(color: option.primary.opacity(colorIndex == index ? 0.8 : 0), radius: 8)
                                            .scaleEffect(colorIndex == index ? 1.08 : 1)
                                    }
                                    .buttonStyle(.plain)
                                    .frame(maxWidth: .infinity)
                                }
                            }
                        }
                        .padding(18)
                        .glassCard(cornerRadius: 24, glow: palette.primary, strength: 0.6)

                        VStack(alignment: .leading, spacing: 14) {
                            Text(L("editor.icon"))
                                .font(.system(size: 14, weight: .semibold, design: .rounded))
                                .foregroundStyle(Theme.textSecondary)
                            LazyVGrid(columns: symbolColumns, spacing: 10) {
                                ForEach(Theme.courseSymbols, id: \.self) { item in
                                    Button {
                                        Haptics.selection()
                                        withAnimation(.spring(response: 0.35, dampingFraction: 0.7)) {
                                            symbol = item
                                        }
                                    } label: {
                                        Image(systemName: item)
                                            .font(.system(size: 20, weight: .semibold))
                                            .foregroundStyle(symbol == item ? Color.white : Theme.textSecondary)
                                            .frame(maxWidth: .infinity)
                                            .frame(height: 52)
                                            .background {
                                                RoundedRectangle(cornerRadius: 14, style: .continuous)
                                                    .fill(symbol == item ? AnyShapeStyle(Theme.gradient(for: palette)) : AnyShapeStyle(Color.white.opacity(0.05)))
                                            }
                                            .symbolEffect(.bounce, value: symbol == item)
                                    }
                                    .buttonStyle(PressableButtonStyle(scale: 0.9))
                                }
                            }
                        }
                        .padding(18)
                        .glassCard(cornerRadius: 24, glow: palette.primary, strength: 0.6)

                        if allowsDelete, course != nil {
                            Button(role: .destructive) {
                                deleteCourse()
                            } label: {
                                Label(L("course.delete"), systemImage: "trash")
                                    .font(.system(size: 16, weight: .semibold, design: .rounded))
                                    .foregroundStyle(Theme.rose)
                                    .frame(maxWidth: .infinity)
                                    .frame(height: 50)
                                    .glassCard(cornerRadius: 18, glow: Theme.rose, strength: 0.6)
                            }
                            .buttonStyle(PressableButtonStyle())
                        }
                    }
                    .padding(20)
                }
                .scrollIndicators(.hidden)
            }
            .navigationTitle(course == nil ? L("editor.new") : L("editor.edit"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(.hidden, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(L("common.cancel")) {
                        dismiss()
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(L("common.save")) {
                        save()
                    }
                    .fontWeight(.bold)
                    .disabled(trimmedName.isEmpty)
                }
            }
        }
        .presentationCornerRadius(32)
        .presentationBackground(Theme.background)
        .onAppear {
            if course == nil {
                nameFocused = true
            }
        }
    }

    private func preview(palette: Theme.CoursePalette) -> some View {
        HStack(spacing: 16) {
            ZStack {
                Circle()
                    .fill(Theme.gradient(for: palette))
                    .frame(width: 64, height: 64)
                    .shadow(color: palette.primary.opacity(0.7), radius: 18)
                Image(systemName: symbol)
                    .font(.system(size: 28, weight: .semibold))
                    .foregroundStyle(Color.white)
                    .contentTransition(.symbolEffect(.replace))
            }
            VStack(alignment: .leading, spacing: 6) {
                Text(trimmedName.isEmpty ? L("editor.name.placeholder") : trimmedName)
                    .font(.system(size: 22, weight: .bold, design: .rounded))
                    .foregroundStyle(trimmedName.isEmpty ? Theme.textTertiary : Theme.textPrimary)
                    .lineLimit(2)
                Text(LF("course.lectures_count", course?.lectures.count ?? 0))
                    .font(.system(size: 13, weight: .semibold, design: .rounded))
                    .foregroundStyle(palette.primary)
            }
            Spacer()
        }
        .padding(20)
        .glassCard(cornerRadius: 28, glow: palette.primary)
    }

    private func save() {
        let value = String(trimmedName.prefix(60))
        guard !value.isEmpty else { return }
        if let course {
            course.name = value
            course.colorIndex = colorIndex
            course.symbol = symbol
        } else {
            let newCourse = Course(name: value, colorIndex: colorIndex, symbol: symbol)
            modelContext.insert(newCourse)
        }
        try? modelContext.save()
        Haptics.success()
        dismiss()
    }

    private func deleteCourse() {
        guard let course else { return }
        for lecture in course.lectures {
            FileStore.deleteLecture(lecture.id)
        }
        modelContext.delete(course)
        try? modelContext.save()
        Haptics.warning()
        dismiss()
    }
}
