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
        homework.removeAll { $0.source == "school.mos.ru" }
    }

    // MARK: - Import from school.mos.ru link
    // The app accepts a school.mos.ru link or a JSON/ICS/text payload.
    // For school.mos.ru pages that require auth, the user can sign in in the built-in browser or
    // use the built-in web import screen; this function also tries to parse
    // structured JSON if the URL returns it.
    func importSchedule(from urlString: String) async {
        let trimmed = urlString.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, let url = URL(string: trimmed) else {
            statusMessage = "Некорректная ссылка."
            return
        }
        mosRuScheduleURL = trimmed
        isLoadingSchedule = true
        defer { isLoadingSchedule = false }
        do {
            let (data, response) = try await fetch(url: url)
            let contentType = (response as? HTTPURLResponse)?.value(forHTTPHeaderField: "Content-Type") ?? ""
            let text = String(data: data, encoding: .utf8) ?? ""

            if contentType.contains("application/json") || trimmed.hasSuffix(".json") {
                if let parsed = try? parseScheduleJSON(data: data) {
                    mergeSchedule(parsed)
                    statusMessage = "Расписание импортировано из school.mos.ru."
                    return
                }
            }

            // Try to extract lessons from HTML/text heuristically.
            let parsed = parseScheduleFromText(text)
            if parsed.contains(where: { !$0.lessons.isEmpty }) {
                mergeSchedule(parsed)
                statusMessage = "Расписание импортировано из school.mos.ru."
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
        mosRuHomeworkURL = trimmed
        isLoadingHomework = true
        defer { isLoadingHomework = false }
        do {
            let (data, response) = try await fetch(url: url)
            let contentType = (response as? HTTPURLResponse)?.value(forHTTPHeaderField: "Content-Type") ?? ""
            let text = String(data: data, encoding: .utf8) ?? ""

            if contentType.contains("application/json") || trimmed.hasSuffix(".json") {
                if let items = try? parseHomeworkJSON(data: data), !items.isEmpty {
                    // replace mos.ru homework
                    homework.removeAll { $0.source == "school.mos.ru" }
                    homework.insert(contentsOf: items, at: 0)
                    statusMessage = "Домашнее задание загружено с school.mos.ru."
                    return
                }
            }

            let items = parseHomeworkFromText(text)
            if !items.isEmpty {
                homework.removeAll { $0.source == "school.mos.ru" }
                homework.insert(contentsOf: items, at: 0)
                statusMessage = "Домашнее задание импортировано из school.mos.ru."
            } else {
                statusMessage = "Не удалось распознать ДЗ автоматически. Проверьте ссылку или добавьте вручную."
            }
        } catch {
            statusMessage = "Ошибка загрузки: \(error.localizedDescription)"
        }
    }

    // MARK: - Import from signed-in browser page (school.mos.ru)
    func importSchedule(fromPagePayload payload: String, sourceURL: String) async {
        let trimmedURL = sourceURL.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !payload.isEmpty else {
            statusMessage = "Не удалось прочитать страницу."
            return
        }
        isLoadingSchedule = true
        defer { isLoadingSchedule = false }
        mosRuScheduleURL = trimmedURL
        if let result = parseScheduleFromPagePayload(payload) , result.contains(where: { !$0.lessons.isEmpty }) {
            mergeSchedule(result)
            statusMessage = "Расписание загружено из school.mos.ru."
        } else {
            // fallback: try fetch by URL
            if !trimmedURL.isEmpty {
                await importSchedule(from: trimmedURL)
            } else {
                statusMessage = "Не удалось распознать расписание на странице. Откройте раздел с расписанием и попробуйте снова."
            }
        }
    }

    func importHomework(fromPagePayload payload: String, sourceURL: String) async {
        let trimmedURL = sourceURL.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !payload.isEmpty else {
            statusMessage = "Не удалось прочитать страницу."
            return
        }
        isLoadingHomework = true
        defer { isLoadingHomework = false }
        mosRuHomeworkURL = trimmedURL
        let items = parseHomeworkFromPagePayload(payload)
        if !items.isEmpty {
            homework.removeAll { $0.source == "school.mos.ru" }
            homework.insert(contentsOf: items, at: 0)
            statusMessage = "Домашнее задание загружено из school.mos.ru."
        } else {
            if !trimmedURL.isEmpty {
                await importHomework(from: trimmedURL)
            } else {
                statusMessage = "Не удалось распознать ДЗ на странице. Откройте раздел с домашними заданиями и попробуйте снова."
            }
        }
    }

    private func parseScheduleFromPagePayload(_ payload: String) -> [DaySchedule]? {
        guard let data = payload.data(using: .utf8),
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }
        // 1) JSON candidates embedded in page
        if let jsons = obj["json"] as? [String] {
            for js in jsons {
                if let jd = js.data(using: .utf8), let parsed = try? parseScheduleJSON(data: jd), !parsed.isEmpty {
                    return parsed
                }
                // sometimes nested as object
                if let jd = js.data(using: .utf8), let any = try? JSONSerialization.jsonObject(with: jd) {
                    if let parsed = parseScheduleFromAny(any), !parsed.isEmpty { return parsed }
                }
            }
        }
        // 2) parse visible text
        let text = (obj["text"] as? String) ?? ""
        let parsed = parseScheduleFromText(text)
        return parsed
    }

    private func parseHomeworkFromPagePayload(_ payload: String) -> [HomeworkItem] {
        guard let data = payload.data(using: .utf8),
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return [] }
        if let jsons = obj["json"] as? [String] {
            for js in jsons {
                if let jd = js.data(using: .utf8), let items = try? parseHomeworkJSON(data: jd), !items.isEmpty {
                    return items
                }
                if let jd = js.data(using: .utf8), let any = try? JSONSerialization.jsonObject(with: jd) {
                    let items = parseHomeworkFromAny(any)
                    if !items.isEmpty { return items }
                }
            }
        }
        let text = (obj["text"] as? String) ?? ""
        return parseHomeworkFromText(text)
    }

    private func parseScheduleFromAny(_ any: Any) -> [DaySchedule] {
        var result: [DaySchedule] = []
        func walk(_ node: Any) {
            if let dict = node as? [String: Any] {
                // common school.mos patterns
                if let days = dict["days"] as? [[String: Any]] {
                    for d in days {
                        let name = (d["name"] as? String) ?? (d["day_name"] as? String) ?? (d["weekday"] as? String) ?? "День"
                        let lessonsRaw = (d["lessons"] as? [Any]) ?? (d["activities"] as? [Any]) ?? (d["lesson_activities"] as? [Any]) ?? []
                        let lessons = parseLessonArray(lessonsRaw)
                        if !lessons.isEmpty { result.append(DaySchedule(name: name, lessons: lessons)) }
                    }
                }
                if let schedule = dict["schedule"] as? [String: Any] {
                    for (k,v) in schedule {
                        let lessons = parseLessonArray((v as? [Any]) ?? [])
                        if !lessons.isEmpty { result.append(DaySchedule(name: mapDayName(k), lessons: lessons)) }
                    }
                }
                // diary payloads
                if let activities = dict["activities"] as? [[String: Any]], !activities.isEmpty {
                    var byDay: [String: [Lesson]] = [:]
                    for a in activities {
                        let name = (a["subject_name"] as? String) ?? (a["lesson"] as? [String: Any])?["subject_name"] as? String ?? (a["subject"] as? String) ?? ""
                        let time = (a["begin_utc"] as? String) ?? (a["begin_time"] as? String) ?? (a["time"] as? String) ?? ""
                        let room = (a["room_name"] as? String) ?? (a["room_number"] as? String) ?? (a["room"] as? String) ?? ""
                        let teacher = (a["teacher_name"] as? String) ?? ((a["teachers"] as? [[String: Any]])?.first?["name"] as? String) ?? ""
                        let day = (a["weekday"] as? String) ?? (a["day_name"] as? String) ?? (a["date"] as? String) ?? "День"
                        guard !name.isEmpty else { continue }
                        byDay[mapDayName(day), default: []].append(Lesson(subject: name, time: time, room: room, teacher: teacher))
                    }
                    for (d,ls) in byDay { result.append(DaySchedule(name: d, lessons: ls)) }
                }
                for (_,v) in dict { walk(v) }
            } else if let arr = node as? [Any] {
                for v in arr { walk(v) }
            }
        }
        walk(any)
        // dedupe by day name
        var merged: [DaySchedule] = []
        for day in result {
            if let idx = merged.firstIndex(where: { normalize($0.name) == normalize(day.name) }) {
                for l in day.lessons {
                    if !merged[idx].lessons.contains(where: { normalize($0.subject)==normalize(l.subject) && $0.time==l.time }) {
                        merged[idx].lessons.append(l)
                    }
                }
            } else { merged.append(day) }
        }
        return merged
    }

    private func parseHomeworkFromAny(_ any: Any) -> [HomeworkItem] {
        var items: [HomeworkItem] = []
        func walk(_ node: Any) {
            if let dict = node as? [String: Any] {
                // common shapes
                if let arr = dict["homeworks"] as? [[String: Any]] {
                    for h in arr { if let item = homeworkFromDict(h) { items.append(item) } }
                }
                if let arr = dict["homework_entries"] as? [[String: Any]] {
                    for h in arr { if let item = homeworkFromDict(h) { items.append(item) } }
                }
                if let arr = dict["items"] as? [[String: Any]] {
                    for h in arr { if let item = homeworkFromDict(h) { items.append(item) } }
                }
                for (_,v) in dict { walk(v) }
            } else if let arr = node as? [Any] { for v in arr { walk(v) } }
        }
        walk(any)
        // dedupe
        var uniq: [HomeworkItem] = []
        for it in items {
            if !uniq.contains(where: { normalize($0.task)==normalize(it.task) && normalize($0.subject)==normalize(it.subject) }) {
                uniq.append(it)
            }
        }
        return uniq
    }

    private func homeworkFromDict(_ h: [String: Any]) -> HomeworkItem? {
        let subject = (h["subject_name"] as? String) ?? (h["subject"] as? String) ?? ((h["subject"] as? [String: Any])?["name"] as? String) ?? ""
        let task = (h["description"] as? String) ?? (h["text"] as? String) ?? (h["homework"] as? String) ?? (h["homework_entry"] as? String) ?? ""
        guard !task.isEmpty || !subject.isEmpty else { return nil }
        let done = (h["is_done"] as? Bool) ?? (h["done"] as? Bool) ?? false
        var due: Date? = nil
        if let ds = (h["date"] as? String) ?? (h["due_date"] as? String) ?? (h["deadline"] as? String) {
            let f = ISO8601DateFormatter()
            due = f.date(from: ds)
            if due == nil {
                let df = DateFormatter(); df.locale = Locale(identifier: "ru_RU"); df.dateFormat = "yyyy-MM-dd"
                due = df.date(from: String(ds.prefix(10)))
            }
        }
        return HomeworkItem(subject: subject, task: task, dueDate: due, done: done, source: "school.mos.ru")
    }

    private func mapDayName(_ s: String) -> String {
        let n = normalize(s)
        let map: [String:String] = [
            "monday":"Понедельник","mon":"Понедельник","пн":"Понедельник","понедельник":"Понедельник",
            "tuesday":"Вторник","tue":"Вторник","вт":"Вторник","вторник":"Вторник",
            "wednesday":"Среда","wed":"Среда","ср":"Среда","среда":"Среда",
            "thursday":"Четверг","thu":"Четверг","чт":"Четверг","четверг":"Четверг",
            "friday":"Пятница","fri":"Пятница","пт":"Пятница","пятница":"Пятница",
            "saturday":"Суббота","sat":"Суббота","сб":"Суббота","суббота":"Суббота",
            "sunday":"Воскресенье","sun":"Воскресенье","вс":"Воскресенье","воскресенье":"Воскресенье"
        ]
        return map[n] ?? s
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
        return HomeworkItem(subject: subject, task: task, dueDate: nil, done: false, source: "school.mos.ru")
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
                } else if line.count > 2 && line.count < 60 && !lower.contains("school.mos.ru") && !lower.contains("mos.ru") && !lower.contains("cookie") {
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
                    items.append(HomeworkItem(subject: "", task: task, source: "school.mos.ru"))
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
