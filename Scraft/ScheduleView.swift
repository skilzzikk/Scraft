import SwiftUI

struct ScheduleView: View {
    @EnvironmentObject var store: AppStore
    @State private var selectedDayIndex: Int = defaultDayIndex()
    @State private var showAddLesson = false
    @State private var editingLesson: Lesson? = nil
    @State private var showImportSheet = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    header

                    dayPicker

                    dayContent

                    importBlock
                }
                .padding(16)
                .padding(.bottom, 24)
            }
            .background(Color.scraftBackground)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .principal) {
                    Text("Scraft")
                        .font(.system(size: 20, weight: .bold, design: .serif))
                        .foregroundColor(.scraftInk)
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button {
                        editingLesson = nil
                        showAddLesson = true
                    } label: {
                        Image(systemName: "plus")
                            .foregroundColor(.scraftInk)
                    }
                    .accessibilityLabel("Добавить урок")
                }
            }
            .sheet(isPresented: $showAddLesson) {
                LessonEditorSheet(
                    title: editingLesson == nil ? "Новый урок" : "Редактировать урок",
                    lesson: editingLesson ?? Lesson()
                ) { result in
                    let dayId = store.schedule[safe: selectedDayIndex]?.id
                    guard let dayId else { return }
                    if let editingLesson {
                        var updated = result
                        updated.id = editingLesson.id
                        store.updateLesson(dayId: dayId, lesson: updated)
                    } else {
                        store.addLesson(to: dayId, lesson: result)
                    }
                }
            }
            .sheet(isPresented: $showImportSheet) {
                ScheduleImportSheet()
                    .environmentObject(store)
            }
            .overlay(alignment: .top) {
                if let msg = store.statusMessage {
                    StatusBanner(message: msg) {
                        store.statusMessage = nil
                    }
                    .padding(.top, 8)
                    .padding(.horizontal, 16)
                }
            }
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Расписание")
                .font(.system(size: 32, weight: .bold, design: .serif))
                .foregroundColor(.scraftInk)
            Text("Твой школьный день — в одном месте.")
                .font(.system(size: 14))
                .foregroundColor(.scraftMuted)
        }
        .padding(.top, 4)
    }

    private var dayPicker: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(Array(store.schedule.enumerated()), id: \.element.id) { index, day in
                    let isSelected = index == selectedDayIndex
                    Button {
                        selectedDayIndex = index
                    } label: {
                        Text(shortName(day.name))
                            .font(.system(size: 13, weight: .semibold))
                            .padding(.horizontal, 14)
                            .padding(.vertical, 10)
                            .background(isSelected ? Color.scraftInk : Color.scraftBackground)
                            .foregroundColor(isSelected ? Color.scraftBackground : Color.scraftInk)
                            .overlay(
                                RoundedRectangle(cornerRadius: 10)
                                    .stroke(Color.scraftInk, lineWidth: 1)
                            )
                            .clipShape(RoundedRectangle(cornerRadius: 10))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.vertical, 2)
        }
    }

    private var dayContent: some View {
        let day = store.schedule[safe: selectedDayIndex]
        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                ScraftSectionHeader(
                    title: day?.name ?? "День",
                    subtitle: "\(day?.lessons.count ?? 0) урок(ов)"
                )
                Spacer()
                if let day {
                    Button {
                        // quick add
                        editingLesson = nil
                        showAddLesson = true
                    } label: {
                        Label("Урок", systemImage: "plus")
                            .font(.system(size: 13, weight: .medium))
                            .foregroundColor(.scraftInk)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 8)
                            .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.scraftInk, lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                    .opacity(day.lessons.isEmpty ? 0 : 1)
                }
            }

            if let day, day.lessons.isEmpty {
                ScraftCard {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("Пока нет уроков")
                            .font(.system(size: 17, weight: .semibold))
                            .foregroundColor(.scraftInk)
                        Text("Добавьте урок вручную или импортируйте расписание по ссылке school.mos.ru.")
                            .font(.system(size: 14))
                            .foregroundColor(.scraftMuted)
                            .fixedSize(horizontal: false, vertical: true)
                        HStack(spacing: 10) {
                            ScraftPrimaryButton("Добавить", systemImage: "plus") {
                                editingLesson = nil
                                showAddLesson = true
                            }
                            ScraftGhostButton("Импорт", systemImage: "link") {
                                showImportSheet = true
                            }
                        }
                    }
                }
            } else if let day {
                VStack(spacing: 10) {
                    ForEach(Array(day.lessons.enumerated()), id: \.element.id) { index, lesson in
                        lessonCard(index: index, lesson: lesson, dayId: day.id)
                    }
                }
            }
        }
    }

    private func lessonCard(index: Int, lesson: Lesson, dayId: UUID) -> some View {
        ScraftCard {
            HStack(alignment: .top, spacing: 12) {
                Text("\(index + 1)")
                    .font(.system(size: 13, weight: .bold, design: .monospaced))
                    .foregroundColor(.scraftBackground)
                    .frame(width: 28, height: 28)
                    .background(Color.scraftInk)
                    .clipShape(RoundedRectangle(cornerRadius: 8))

                VStack(alignment: .leading, spacing: 4) {
                    Text(lesson.subject.isEmpty ? "Урок" : lesson.subject)
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundColor(.scraftInk)
                    if !lesson.time.isEmpty {
                        Label(lesson.time, systemImage: "clock")
                            .font(.system(size: 13))
                            .foregroundColor(.scraftMuted)
                    }
                    HStack(spacing: 10) {
                        if !lesson.room.isEmpty {
                            Label(lesson.room, systemImage: "mappin.and.ellipse")
                                .font(.system(size: 12))
                                .foregroundColor(.scraftMuted)
                        }
                        if !lesson.teacher.isEmpty {
                            Label(lesson.teacher, systemImage: "person")
                                .font(.system(size: 12))
                                .foregroundColor(.scraftMuted)
                                .lineLimit(1)
                        }
                    }
                }
                Spacer()
                Menu {
                    Button {
                        editingLesson = lesson
                        showAddLesson = true
                    } label: {
                        Label("Изменить", systemImage: "pencil")
                    }
                    Button(role: .destructive) {
                        store.deleteLesson(dayId: dayId, lessonId: lesson.id)
                    } label: {
                        Label("Удалить", systemImage: "trash")
                    }
                } label: {
                    Image(systemName: "ellipsis")
                        .foregroundColor(.scraftInk)
                        .frame(width: 28, height: 28)
                }
            }
        }
    }

    private var importBlock: some View {
        ScraftCard {
            VStack(alignment: .leading, spacing: 10) {
                Text("Импорт из school.mos.ru")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundColor(.scraftInk)
                Text("Вставьте ссылку на расписание из school.mos.ru или добавьте уроки вручную. Можно открыть страницу во встроенном браузере и после входа скопировать нужную ссылку.")
                    .font(.system(size: 13))
                    .foregroundColor(.scraftMuted)
                    .fixedSize(horizontal: false, vertical: true)
                ScraftGhostButton("Открыть импорт", systemImage: "link.badge.plus") {
                    showImportSheet = true
                }
            }
        }
    }

    private func shortName(_ name: String) -> String {
        switch name.lowercased() {
        case "понедельник": return "Пн"
        case "вторник": return "Вт"
        case "среда": return "Ср"
        case "четверг": return "Чт"
        case "пятница": return "Пт"
        case "суббота": return "Сб"
        case "воскресенье": return "Вс"
        default: return String(name.prefix(2))
        }
    }

    private static func defaultDayIndex() -> Int {
        let weekday = Calendar.current.component(.weekday, from: Date())
        // Calendar: 1=Sun,2=Mon,...,7=Sat
        switch weekday {
        case 2: return 0
        case 3: return 1
        case 4: return 2
        case 5: return 3
        case 6: return 4
        case 7: return 5
        default: return 0
        }
    }
}

struct StatusBanner: View {
    let message: String
    let onClose: () -> Void
    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: "info.circle")
                .foregroundColor(.scraftInk)
            Text(message)
                .font(.system(size: 13))
                .foregroundColor(.scraftInk)
                .fixedSize(horizontal: false, vertical: true)
            Spacer()
            Button(action: onClose) {
                Image(systemName: "xmark")
                    .foregroundColor(.scraftInk)
            }
            .buttonStyle(.plain)
        }
        .padding(12)
        .background(Color.scraftCardAlt)
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.scraftInk, lineWidth: 1))
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }
}

extension Array {
    subscript(safe index: Int) -> Element? {
        guard indices.contains(index) else { return nil }
        return self[index]
    }
}
