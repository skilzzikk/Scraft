import Foundation
import SwiftUI

@MainActor
final class AppStore: ObservableObject {
    @Published var schedule: [DaySchedule] = [] {
        didSet { saveSchedule() }
    }
    @Published var homework: [HomeworkItem] = [] {
        didSet { saveHomework() }
    }
    @Published var mosRuScheduleURL: String = "" {
        didSet { UserDefaults.standard.set(mosRuScheduleURL, forKey: "mosRuScheduleURL") }
    }
    @Published var mosRuHomeworkURL: String = "" {
        didSet { UserDefaults.standard.set(mosRuHomeworkURL, forKey: "mosRuHomeworkURL") }
    }
    @Published var isLoadingSchedule = false
    @Published var isLoadingHomework = false
    @Published var statusMessage: String? = nil

    private let scheduleKey = "scraft.schedule.v1"
    private let homeworkKey = "scraft.homework.v1"

    init() {
        load()
        if schedule.isEmpty {
            schedule = Weekday.ordered.map { DaySchedule(name: $0.rawValue, lessons: []) }
        }
        mosRuScheduleURL = UserDefaults.standard.string(forKey: "mosRuScheduleURL") ?? ""
        mosRuHomeworkURL = UserDefaults.standard.string(forKey: "mosRuHomeworkURL") ?? ""
    }

    func load() {
        if let data = UserDefaults.standard.data(forKey: scheduleKey),
           let decoded = try? JSONDecoder().decode([DaySchedule].self, from: data) {
            schedule = decoded
        }
        if let data = UserDefaults.standard.data(forKey: homeworkKey),
           let decoded = try? JSONDecoder().decode([HomeworkItem].self, from: data) {
            homework = decoded
        }
    }

    func saveSchedule() {
        if let data = try? JSONEncoder().encode(schedule) {
            UserDefaults.standard.set(data, forKey: scheduleKey)
        }
    }

    func saveHomework() {
        if let data = try? JSONEncoder().encode(homework) {
            UserDefaults.standard.set(data, forKey: homeworkKey)
        }
    }

    func addLesson(to dayId: UUID, lesson: Lesson) {
        guard let idx = schedule.firstIndex(where: { $0.id == dayId }) else { return }
        schedule[idx].lessons.append(lesson)
    }

    func updateLesson(dayId: UUID, lesson: Lesson) {
        guard let d = schedule.firstIndex(where: { $0.id == dayId }),
              let l = schedule[d].lessons.firstIndex(where: { $0.id == lesson.id }) else { return }
        schedule[d].lessons[l] = lesson
    }

    func deleteLesson(dayId: UUID, lessonId: UUID) {
        guard let d = schedule.firstIndex(where: { $0.id == dayId }) else { return }
        schedule[d].lessons.removeAll { $0.id == lessonId }
    }

    func moveLesson(dayId: UUID, from: IndexSet, to: Int) {
        guard let d = schedule.firstIndex(where: { $0.id == dayId }) else { return }
        schedule[d].lessons.move(fromOffsets: from, toOffset: to)
    }

    func addHomework(_ item: HomeworkItem) {
        homework.insert(item, at: 0)
    }

    func toggleHomework(_ item: HomeworkItem) {
        guard let i = homework.firstIndex(where: { $0.id == item.id }) else { return }
        homework[i].done.toggle()
    }

    func deleteHomework(_ id: UUID) {
        homework.removeAll { $0.id == id }
    }

    func updateHomework(_ item: HomeworkItem) {
        guard let i = homework.firstIndex(where: { $0.id == item.id }) else { return }
        homework[i] = item
    }

    func clearMosHomework() {
        homework.removeAll { $0.source == "mos.ru" }
    }

    // MARK: - Import from mos.ru link
    // The app accepts a mos.ru schedule link or a JSON/ICS/text payload.
    // For mos.ru pages that require auth, the user can paste a share link or
    // use the built-in web import screen; this function also tries to parse
    // structured JSON if the URL returns it.
    func importSchedule(from urlString: String) async {
        let trimmed = urlString.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, let url = URL(string: trimmed) else {
            statusMessage = "Некорректная ссылка."
            return
        }
        isLoadingSchedule = true
        defer { isLoadingSchedule = false }
        do {
            let (data, response) = try await fetch(url: url)
            let contentType = (response as? HTTPURLResponse)?.value(forHTTPHeaderField: "Content-Type") ?? ""
            let text = String(data: data, encoding: .utf8) ?? ""

            if contentType.contains("application/json") || trimmed.hasSuffix(".json") {
                if let parsed = try? parseScheduleJSON(data: data) {
                    mergeSchedule(parsed)
                    statusMessage = "Расписание импортировано из mos.ru."
                    return
                }
            }

            // Try to extract lessons from HTML/text heuristically.
            let parsed = parseScheduleFromText(text)
            if parsed.contains(where: { !$0.lessons.isEmpty }) {
                mergeSchedule(parsed)
                statusMessage = "Расписание импортировано по ссылке."
            } else {
                statusMessage = "Не удалось распознать расписание автоматически. Откройте ссылку в окне импорта и добавьте уроки вручную."
            }
        } catch {
            statusMessage = "Ошибка загрузки: \(error.localizedDescription)"
        }
    }

    func importHomework(from urlString: String) async {
        let trimmed = urlString.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, let url = URL(string: trimmed) else {
            statusMessage = "Некорректная ссылка."
            return
        }
        isLoadingHomework = true
        defer { isLoadingHomework = false }
        do {
            let (data, response) = try await fetch(url: url)
            let contentType = (response as? HTTPURLResponse)?.value(forHTTPHeaderField: "Content-Type") ?? ""
            let text = String(data: data, encoding: .utf8) ?? ""

            if contentType.contains("application/json") || trimmed.hasSuffix(".json") {
                if let items = try? parseHomeworkJSON(data: data), !items.isEmpty {
                    // replace mos.ru homework
                    homework.removeAll { $0.source == "mos.ru" }
                    homework.insert(contentsOf: items, at: 0)
                    statusMessage = "Домашнее задание загружено с mos.ru."
                    return
                }
            }

            let items = parseHomeworkFromText(text)
            if !items.isEmpty {
                homework.removeAll { $0.source == "mos.ru" }
                homework.insert(contentsOf: items, at: 0)
                statusMessage = "Домашнее задание импортировано по ссылке."
            } else {
                statusMessage = "Не удалось распознать ДЗ автоматически. Проверьте ссылку или добавьте вручную."
            }
        } catch {
            statusMessage = "Ошибка загрузки: \(error.localizedDescription)"
        }
    }

    private func fetch(url: URL) async throws -> (Data, URLResponse) {
        var request = URLRequest(url: url)
        request.setValue("Mozilla/5.0 (iPhone; CPU iPhone OS 17_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.0 Mobile/15E148 Safari/604.1", forHTTPHeaderField: "User-Agent")
        request.timeoutInterval = 20
        return try await URLSession.shared.data(for: request)
    }

    private func mergeSchedule(_ imported: [DaySchedule]) {
        for day in imported {
            if let idx = schedule.firstIndex(where: { normalize($0.name) == normalize(day.name) }) {
                // merge by appending non-duplicate lessons
                for lesson in day.lessons {
                    let exists = schedule[idx].lessons.contains {
                        normalize($0.subject) == normalize(lesson.subject) && $0.time == lesson.time
                    }
                    if !exists { schedule[idx].lessons.append(lesson) }
                }
            } else {
                schedule.append(day)
            }
        }
    }

    private func normalize(_ s: String) -> String {
        s.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
    }

    // MARK: - Parsing helpers

    private func parseScheduleJSON(data: Data) throws -> [DaySchedule]? {
        // Try a few common shapes
        let obj = try JSONSerialization.jsonObject(with: data)
        var result: [DaySchedule] = []
        if let dict = obj as? [String: Any] {
            // shape: { "days": [ { "name": "...", "lessons": [ ... ] } ] }
            if let days = dict["days"] as? [[String: Any]] {
                for d in days {
                    let name = (d["name"] as? String) ?? (d["day"] as? String) ?? "День"
                    let lessons = parseLessonArray(d["lessons"] as? [Any] ?? [])
                    result.append(DaySchedule(name: name, lessons: lessons))
                }
                return result
            }
            // shape: { "schedule": { "monday": [ ... ] } }
            if let sched = dict["schedule"] as? [String: Any] {
                for (k, v) in sched {
                    let name = mapDayName(k)
                    let lessons = parseLessonArray(v as? [Any] ?? [])
                    result.append(DaySchedule(name: name, lessons: lessons))
                }
                return result
            }
        }
        if let arr = obj as? [[String: Any]] {
            // maybe list of lessons with day field
            var grouped: [String: [Lesson]] = [:]
            for item in arr {
                let day = mapDayName((item["day"] as? String) ?? (item["weekday"] as? String) ?? "День")
                let lesson = lessonFromDict(item)
                grouped[day, default: []].append(lesson)
            }
            for k in Weekday.ordered.map({ $0.rawValue }) {
                if let ls = grouped[k] { result.append(DaySchedule(name: k, lessons: ls)) }
            }
            for (k, v) in grouped where !result.contains(where: { $0.name == k }) {
                result.append(DaySchedule(name: k, lessons: v))
            }
            return result.isEmpty ? nil : result
        }
        return nil
    }

    private func parseLessonArray(_ arr: [Any]) -> [Lesson] {
        var lessons: [Lesson] = []
        for item in arr {
            if let d = item as? [String: Any] {
                lessons.append(lessonFromDict(d))
            } else if let s = item as? String {
                lessons.append(Lesson(subject: s))
            }
        }
        return lessons
    }

    private func lessonFromDict(_ d: [String: Any]) -> Lesson {
        let subject = (d["subject"] as? String) ?? (d["name"] as? String) ?? (d["title"] as? String) ?? ""
        let time = (d["time"] as? String) ?? (d["begin_time"] as? String) ?? ""
        let room = (d["room"] as? String) ?? (d["classroom"] as? String) ?? ""
        let teacher = (d["teacher"] as? String) ?? (d["teacher_name"] as? String) ?? ""
        return Lesson(time: time, subject: subject, room: room, teacher: teacher)
    }

    private func parseHomeworkJSON(data: Data) throws -> [HomeworkItem]? {
        let obj = try JSONSerialization.jsonObject(with: data)
        var items: [HomeworkItem] = []
        if let arr = obj as? [[String: Any]] {
            for d in arr { items.append(homeworkFromDict(d)) }
            return items
        }
        if let dict = obj as? [String: Any] {
            if let arr = dict["homeworks"] as? [[String: Any]] {
                for d in arr { items.append(homeworkFromDict(d)) }
                return items
            }
            if let arr = dict["items"] as? [[String: Any]] {
                for d in arr { items.append(homeworkFromDict(d)) }
                return items
            }
        }
        return nil
    }

    private func homeworkFromDict(_ d: [String: Any]) -> HomeworkItem {
        let subject = (d["subject"] as? String) ?? (d["subject_name"] as? String) ?? ""
        let task = (d["task"] as? String) ?? (d["description"] as? String) ?? (d["homework"] as? String) ?? (d["text"] as? String) ?? ""
        return HomeworkItem(subject: subject, task: task, dueDate: nil, done: false, source: "mos.ru")
    }

    private func mapDayName(_ raw: String) -> String {
        let r = raw.lowercased()
        if r.contains("mon") || r.contains("понед") { return "Понедельник" }
        if r.contains("tue") || r.contains("втор") { return "Вторник" }
        if r.contains("wed") || r.contains("сред") { return "Среда" }
        if r.contains("thu") || r.contains("четвер") { return "Четверг" }
        if r.contains("fri") || r.contains("пятниц") { return "Пятница" }
        if r.contains("sat") || r.contains("суббот") { return "Суббота" }
        return raw
    }

    private func parseScheduleFromText(_ text: String) -> [DaySchedule] {
        // Very simple heuristic: look for day names and following lines with times/subjects.
        let clean = stripHTML(text)
        let lines = clean.components(separatedBy: .newlines).map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        var result: [DaySchedule] = Weekday.ordered.map { DaySchedule(name: $0.rawValue, lessons: []) }
        var currentDayIndex: Int? = nil
        let timeRegex = try? NSRegularExpression(pattern: "^\\d{1,2}:\\d{2}")
        for line in lines {
            let lower = line.lowercased()
            if let idx = result.firstIndex(where: { lower.contains($0.name.lowercased()) }) {
                currentDayIndex = idx
                continue
            }
            if let di = currentDayIndex {
                let range = NSRange(location: 0, length: line.utf16.count)
                if timeRegex?.firstMatch(in: line, range: range) != nil {
                    // "08:30 Математика" or "08:30 - 09:15 Математика"
                    let parts = line.split(separator: " ", maxSplits: 1).map(String.init)
                    if parts.count == 2 {
                        result[di].lessons.append(Lesson(time: parts[0], subject: parts[1]))
                    } else {
                        result[di].lessons.append(Lesson(time: line, subject: ""))
                    }
                } else if line.count > 2 && line.count < 60 && !lower.contains("mos.ru") && !lower.contains("cookie") {
                    // Might be a subject name line
                    // Only add if it looks like a subject (starts with capital letter)
                    if let first = line.first, String(first).uppercased() == String(first), line.rangeOfCharacter(from: .decimalDigits) == nil {
                        // avoid duplicates of day names
                        let isDay = Weekday.ordered.contains { $0.rawValue.lowercased() == lower }
                        if !isDay {
                            result[di].lessons.append(Lesson(subject: line))
                        }
                    }
                }
            }
        }
        return result
    }

    private func parseHomeworkFromText(_ text: String) -> [HomeworkItem] {
        let clean = stripHTML(text)
        let lines = clean.components(separatedBy: .newlines).map { $0.trimmingCharacters(in: .whitespaces) }.filter { $0.count > 3 }
        var items: [HomeworkItem] = []
        // heuristic: lines containing "дз" or "домаш" or "задание" or bullet-like
        for line in lines {
            let lower = line.lowercased()
            if lower.contains("домаш") || lower.hasPrefix("дз") || lower.hasPrefix("§") || lower.hasPrefix("- ") || lower.hasPrefix("•") {
                let task = line.replacingOccurrences(of: "Домашнее задание:", with: "", options: .caseInsensitive)
                    .replacingOccurrences(of: "Домашнее задание", with: "", options: .caseInsensitive)
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                if !task.isEmpty {
                    items.append(HomeworkItem(subject: "", task: task, source: "mos.ru"))
                }
            }
        }
        // fallback: if nothing matched, don't guess wildly
        return items
    }

    private func stripHTML(_ html: String) -> String {
        var s = html.replacingOccurrences(of: "<br[^>]*>", with: "\n", options: .regularExpression)
        s = s.replacingOccurrences(of: "</p>", with: "\n", options: .caseInsensitive)
        s = s.replacingOccurrences(of: "</div>", with: "\n", options: .caseInsensitive)
        s = s.replacingOccurrences(of: "</li>", with: "\n", options: .caseInsensitive)
        s = s.replacingOccurrences(of: "<[^>]+>", with: " ", options: .regularExpression)
        s = s.replacingOccurrences(of: "&nbsp;", with: " ")
        s = s.replacingOccurrences(of: "&amp;", with: "&")
        s = s.replacingOccurrences(of: "&quot;", with: "\"")
        s = s.replacingOccurrences(of: "&#39;", with: "'")
        s = s.replacingOccurrences(of: "&lt;", with: "<")
        s = s.replacingOccurrences(of: "&gt;", with: ">")
        // collapse spaces
        s = s.replacingOccurrences(of: "[ \\t]+", with: " ", options: .regularExpression)
        s = s.replacingOccurrences(of: "\\n{3,}", with: "\n\n", options: .regularExpression)
        return s
    }
}
