import Foundation

struct Lesson: Identifiable, Codable, Equatable {
    var id: UUID = UUID()
    var time: String
    var subject: String
    var room: String
    var teacher: String

    init(id: UUID = UUID(), time: String = "", subject: String = "", room: String = "", teacher: String = "") {
        self.id = id
        self.time = time
        self.subject = subject
        self.room = room
        self.teacher = teacher
    }
}

struct DaySchedule: Identifiable, Codable, Equatable {
    var id: UUID = UUID()
    var name: String
    var lessons: [Lesson]

    init(id: UUID = UUID(), name: String, lessons: [Lesson] = []) {
        self.id = id
        self.name = name
        self.lessons = lessons
    }
}

struct HomeworkItem: Identifiable, Codable, Equatable {
    var id: UUID = UUID()
    var subject: String
    var task: String
    var dueDate: Date?
    var done: Bool
    var source: String // "manual" or "school.mos.ru"

    init(id: UUID = UUID(), subject: String = "", task: String = "", dueDate: Date? = nil, done: Bool = false, source: String = "manual") {
        self.id = id
        self.subject = subject
        self.task = task
        self.dueDate = dueDate
        self.done = done
        self.source = source
    }
}

enum Weekday: String, CaseIterable, Codable {
    case monday = "Понедельник"
    case tuesday = "Вторник"
    case wednesday = "Среда"
    case thursday = "Четверг"
    case friday = "Пятница"
    case saturday = "Суббота"

    static var ordered: [Weekday] { [.monday, .tuesday, .wednesday, .thursday, .friday, .saturday] }
}
