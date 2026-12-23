import Foundation
import SwiftUI
import UIKit
import Vision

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
    @Published var appearance: AppAppearance = .system {
        didSet { UserDefaults.standard.set(appearance.rawValue, forKey: "scraft.appearance") }
    }

    func setStatus(_ msg: String?) { statusMessage = msg }

    private let scheduleKey = "scraft.schedule.v1"
    private let homeworkKey = "scraft.homework.v1"

    init() {
        load()
        if schedule.isEmpty {
            schedule = Weekday.ordered.map { DaySchedule(name: $0.rawValue, lessons: []) }
        }
        mosRuScheduleURL = UserDefaults.standard.string(forKey: "mosRuScheduleURL") ?? ""
        mosRuHomeworkURL = UserDefaults.standard.string(forKey: "mosRuHomeworkURL") ?? ""
        let a = UserDefaults.standard.string(forKey: "scraft.appearance") ?? ""
        appearance = AppAppearance(rawValue: a) ?? .system
    }

    func clearSchedule() {
        schedule = Weekday.ordered.map { DaySchedule(name: $0.rawValue, lessons: []) }
        statusMessage = "Расписание очищено."
    }

    func clearHomework() {
        homework = []
        statusMessage = "Домашние задания очищены."
    }

    func resetAll() {
        schedule = Weekday.ordered.map { DaySchedule(name: $0.rawValue, lessons: []) }
        homework = []
        mosRuScheduleURL = ""
        mosRuHomeworkURL = ""
        statusMessage = "Данные приложения сброшены."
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
                if let parsed = try? parseScheduleJSON(data: data), !parsed.isEmpty {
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
                if trimmed.contains("school.mos.ru") {
                    statusMessage = "school.mos.ru требует вход. Откройте ссылку во встроенном браузере, войдите, откройте раздел \"Расписание\" и нажмите \"Взять с этой страницы\"."
                } else {
                    statusMessage = "Не удалось распознать расписание автоматически. Откройте ссылку в окне импорта или используйте фото/текст."
                }
            }
        } catch {
            if trimmed.contains("school.mos.ru") {
                statusMessage = "Не удалось загрузить по ссылке (нужен вход). Откройте school.mos.ru во встроенном браузере, войдите и нажмите \"Взять с этой страницы\"."
            } else {
                statusMessage = "Ошибка загрузки: \(error.localizedDescription)"
            }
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
                if trimmed.contains("school.mos.ru") {
                    statusMessage = "school.mos.ru требует вход. Откройте ссылку во встроенном браузере, войдите, откройте раздел \"Домашние задания\" и нажмите \"Взять с этой страницы\"."
                } else {
                    statusMessage = "Не удалось распознать ДЗ автоматически. Используйте встроенный браузер, фото или текст."
                }
            }
        } catch {
            if trimmed.contains("school.mos.ru") {
                statusMessage = "Не удалось загрузить по ссылке (нужен вход). Откройте school.mos.ru во встроенном браузере, войдите и нажмите \"Взять с этой страницы\"."
            } else {
                statusMessage = "Ошибка загрузки: \(error.localizedDescription)"
            }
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
        let result = parseScheduleFromPagePayload(payload)
        if !result.isEmpty && result.contains(where: { !$0.lessons.isEmpty }) {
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

    private func parseScheduleFromPagePayload(_ payload: String) -> [DaySchedule] {
        // payload may be JSON from WebView or plain text
        if let data = payload.data(using: .utf8),
           let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
            // 1) JSON candidates embedded in page
            if let jsons = obj["json"] as? [String] {
                for js in jsons {
                    if let jd = js.data(using: .utf8) {
                        if let parsed = try? parseScheduleJSON(data: jd), !parsed.isEmpty { return parsed }
                        if let any = try? JSONSerialization.jsonObject(with: jd) {
                            let parsed = parseScheduleFromAny(any)
                            if !parsed.isEmpty { return parsed }
                        }
                    }
                }
            }
            // 2) html/text
            let text = (obj["text"] as? String) ?? ""
            let html = (obj["html"] as? String) ?? ""
            let combined = text + "\n" + stripHTML(html)
            let parsed = parseScheduleFromText(combined)
            if !parsed.contains(where: { !$0.lessons.isEmpty }) {
                // try structured DOM extraction hints from text
                return parseScheduleFromLooseText(text)
            }
            return parsed
        }
        // plain text fallback
        return parseScheduleFromText(payload)
    }

    private func parseHomeworkFromPagePayload(_ payload: String) -> [HomeworkItem] {
        if let data = payload.data(using: .utf8),
           let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
            if let jsons = obj["json"] as? [String] {
                for js in jsons {
                    if let jd = js.data(using: .utf8) {
                        if let items = try? parseHomeworkJSON(data: jd), !items.isEmpty { return items }
                        if let any = try? JSONSerialization.jsonObject(with: jd) {
                            let items = parseHomeworkFromAny(any)
                            if !items.isEmpty { return items }
                        }
                    }
                }
            }
            let text = (obj["text"] as? String) ?? ""
            let html = (obj["html"] as? String) ?? ""
            let combined = text + "\n" + stripHTML(html)
            let items = parseHomeworkFromText(combined)
            if !items.isEmpty { return items }
            return parseHomeworkFromLooseText(text)
        }
        return parseHomeworkFromText(payload)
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
                        byDay[mapDayName(day), default: []].append(Lesson(time: time, subject: name, room: room, teacher: teacher))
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

    private func parseScheduleJSON(data: Data) throws -> [DaySchedule] {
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
            return result
        }
        return []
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

    private func parseHomeworkJSON(data: Data) throws -> [HomeworkItem] {
        let obj = try JSONSerialization.jsonObject(with: data)
        var items: [HomeworkItem] = []
        if let arr = obj as? [[String: Any]] {
            for d in arr { if let item = homeworkFromDict(d) { items.append(item) } }
            return items
        }
        if let dict = obj as? [String: Any] {
            if let arr = dict["homeworks"] as? [[String: Any]] {
                for d in arr { if let item = homeworkFromDict(d) { items.append(item) } }
                return items
            }
            if let arr = dict["items"] as? [[String: Any]] {
                for d in arr { if let item = homeworkFromDict(d) { items.append(item) } }
                return items
            }
        }
        return []
    }

    private func parseScheduleFromText(_ text: String) -> [DaySchedule] {
        let clean = stripHTML(text)
        let rawLines = clean.components(separatedBy: .newlines).map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
        // expand lines like "08:30 Математика 09:20 Русский" a bit by splitting on time patterns
        var lines: [String] = []
        for l in rawLines {
            // split "1. 08:30-09:15 Математика" style
            lines.append(l)
        }
        var result: [DaySchedule] = Weekday.ordered.map { DaySchedule(name: $0.rawValue, lessons: []) }
        var currentDayIndex: Int? = defaultDayIndexOptional()
        let timeRegex = try? NSRegularExpression(pattern: "(\\d{1,2}[:.]\\d{2})(?:\\s*[-–—]\\s*(\\d{1,2}[:.]\\d{2}))?")
        let dayAliases: [(String, Int)] = [
            ("понедель",0),("monday",0),("пн",0),
            ("втор",1),("tuesday",1),("вт",1),
            ("сред",2),("wednesday",2),("ср",2),
            ("четвер",3),("thursday",3),("чт",3),
            ("пятниц",4),("friday",4),("пт",4),
            ("суббот",5),("saturday",5),("сб",5),
            ("воскрес",6),("sunday",6),("вс",6)
        ]
        func detectDay(_ lower: String) -> Int? {
            for (a, i) in dayAliases { if lower == a || lower.hasPrefix(a) || lower.contains(a) { return i } }
            return nil
        }
        for line in lines {
            let lower = line.lowercased()
            if let idx = detectDay(lower), line.count < 40 {
                currentDayIndex = idx
                continue
            }
            let range = NSRange(location: 0, length: line.utf16.count)
            if let m = timeRegex?.firstMatch(in: line, range: range) {
                let t1 = (line as NSString).substring(with: m.range(at: 1)).replacingOccurrences(of: ".", with: ":")
                var time = t1
                if m.range(at: 2).location != NSNotFound {
                    let t2 = (line as NSString).substring(with: m.range(at: 2)).replacingOccurrences(of: ".", with: ":")
                    time = "\(t1)-\(t2)"
                }
                // subject is rest of line minus time and leading numbers/punctuation
                var rest = line
                if let r = Range(m.range, in: line) { rest = String(line[r.upperBound...]) }
                rest = rest.trimmingCharacters(in: CharacterSet(charactersIn: " -–—.)("))
                // remove leading room/number tokens like "101 каб"
                let parts = rest.split(separator: " ").map(String.init)
                var subject = rest
                var room = ""
                var teacher = ""
                if parts.count >= 2 {
                    // common pattern: "Математика 204 Иванова И.И." or "Математика каб.204"
                    if let roomIdx = parts.firstIndex(where: { $0.lowercased().contains("каб") || $0.range(of: "^\\d{2,4}$", options: .regularExpression) != nil }) {
                        subject = parts[..<roomIdx].joined(separator: " ")
                        let tail = Array(parts[roomIdx...])
                        if let firstTail = tail.first, firstTail.range(of: "^\\d{2,4}$", options: .regularExpression) != nil {
                            room = firstTail
                            teacher = tail.dropFirst().joined(separator: " ")
                        } else {
                            room = tail.first ?? ""
                            teacher = tail.dropFirst().joined(separator: " ")
                        }
                    } else {
                        subject = rest
                    }
                }
                subject = subject.trimmingCharacters(in: .whitespacesAndNewlines)
                if subject.isEmpty { subject = "Урок" }
                let di = currentDayIndex ?? 0
                if !isNoiseLine(subject) {
                    let lesson = Lesson(time: time, subject: subject, room: room, teacher: teacher)
                    if !result[di].lessons.contains(where: { normalize($0.subject)==normalize(lesson.subject) && $0.time==lesson.time }) {
                        result[di].lessons.append(lesson)
                    }
                }
                continue
            }
            // line without time but maybe "Математика - кабинет 201" or numbered
            let cleaned = line.replacingOccurrences(of: "^\\d+[.)]\\s*", with: "", options: .regularExpression)
            let lowerClean = cleaned.lowercased()
            if let di = currentDayIndex, cleaned.count > 2, cleaned.count < 80, !isNoiseLine(cleaned) {
                let isDay = detectDay(lowerClean) != nil && cleaned.count < 20
                if !isDay {
                    // likely subject name
                    let subjHints = ["матем","рус","литер","англ","физ","хим","биол","истор","геог","общ","информ","техн","муз","изо","физра","окр","алгеб","геометр","обж","труд","разговор","проект","естеств"]
                    let looksLikeSubject = subjHints.contains(where: { lowerClean.contains($0) }) || (cleaned.first.map { String($0).uppercased() == String($0) } ?? false)
                    if looksLikeSubject && cleaned.rangeOfCharacter(from: .letters) != nil {
                        if !result[di].lessons.contains(where: { normalize($0.subject) == normalize(cleaned) && $0.time.isEmpty }) {
                            result[di].lessons.append(Lesson(subject: cleaned))
                        }
                    }
                }
            }
        }
        return result
    }

    private func defaultDayIndexOptional() -> Int? {
        let wd = Calendar.current.component(.weekday, from: Date()) // 1 sun
        let map = [2:0,3:1,4:2,5:3,6:4,7:5,1:6]
        return map[wd]
    }

    private func parseHomeworkFromText(_ text: String) -> [HomeworkItem] {
        let clean = stripHTML(text)
        let lines = clean.components(separatedBy: .newlines).map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
        var items: [HomeworkItem] = []
        let subjectHints = ["матем", "русск", "литер", "англ", "физик", "хими", "биолог", "истор", "географ", "обществ", "информ", "технолог", "музык", "изо", "физра", "окр", "алгеб", "геометр", "вероят", "проект"]
        var currentSubject = ""
        for raw in lines {
            let line = raw.trimmingCharacters(in: CharacterSet(charactersIn: "•-*—0123456789. )("))
            let lower = line.lowercased()
            if line.count < 2 { continue }
            // detect subject header
            let isSubject = subjectHints.contains(where: { lower.contains($0) }) && line.count < 50
            let looksLikeHomework = lower.contains("домаш") || lower.hasPrefix("дз") || lower.contains("§") || lower.contains("упр") || lower.contains("номер") || lower.contains("стр") || lower.contains("параграф") || lower.contains("прочитать") || lower.contains("выуч") || lower.contains("повтор") || lower.contains("напис") || lower.contains("реш")
            if isSubject && !looksLikeHomework {
                currentSubject = line
                continue
            }
            if looksLikeHomework || (currentSubject != "" && line.count > 3 && line.count < 200 && !isNoiseLine(line)) {
                let task = line.replacingOccurrences(of: "Домашнее задание:", with: "", options: .caseInsensitive)
                    .replacingOccurrences(of: "Домашнее задание", with: "", options: .caseInsensitive)
                    .replacingOccurrences(of: "ДЗ:", with: "", options: .caseInsensitive)
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                if task.count > 2 {
                    items.append(HomeworkItem(subject: currentSubject, task: task, source: "school.mos.ru"))
                }
            }
        }
        // fallback: try to pick meaningful lines if nothing detected
        if items.isEmpty {
            for raw in lines {
                let line = raw.trimmingCharacters(in: .whitespacesAndNewlines)
                let lower = line.lowercased()
                if line.count < 4 || line.count > 220 { continue }
                if isNoiseLine(line) { continue }
                if lower.contains("school.mos") || lower.contains("распис") || lower.contains("дневник") { continue }
                // lines that look like tasks
                if line.rangeOfCharacter(from: .letters) != nil {
                    items.append(HomeworkItem(subject: "", task: line, source: "school.mos.ru"))
                }
            }
        }
        // dedupe
        var uniq: [HomeworkItem] = []
        for it in items {
            let t = normalize(it.task)
            if t.isEmpty { continue }
            if !uniq.contains(where: { normalize($0.task) == t && normalize($0.subject) == normalize(it.subject) }) {
                uniq.append(it)
            }
        }
        return uniq
    }

    private func isNoiseLine(_ line: String) -> Bool {
        let lower = line.lowercased()
        let noise = ["cookie", "войти", "логин", "пароль", "главная", "настройк", "профил", "выход", "все права", "поддержк", "контакт", "copyright", "school.mos.ru", "mos.ru", "меню", "поиск", "уведомлен", "©"]
        if noise.contains(where: { lower.contains($0) }) { return true }
        if line.trimmingCharacters(in: .decimalDigits).isEmpty { return true }
        return false
    }


    private func parseScheduleFromLooseText(_ text: String) -> [DaySchedule] {
        // Fallback: look for lines with time ranges and a subject name nearby
        let lines = text.components(separatedBy: .newlines).map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
        var result: [DaySchedule] = Weekday.ordered.map { DaySchedule(name: $0.rawValue, lessons: []) }
        var currentDay = defaultDayIndexOptional() ?? 0
        let timeRegex = try? NSRegularExpression(pattern: "(\\d{1,2}[:.]\\d{2})")
        let subjHints = ["матем","рус","литер","англ","физ","хим","биол","истор","геог","общ","информ","техн","муз","изо","физра","окр","алгеб","геометр","обж","труд","разговор","проект","естеств","литерат"]
        var pendingTime: String? = nil
        for line in lines {
            let lower = line.lowercased()
            if let d = detectDayIndex(lower), line.count < 40 { currentDay = d; continue }
            let range = NSRange(location: 0, length: line.utf16.count)
            if let m = timeRegex?.firstMatch(in: line, range: range) {
                let t = (line as NSString).substring(with: m.range(at: 1)).replacingOccurrences(of: ".", with: ":")
                let rest = line.replacingOccurrences(of: t, with: "").trimmingCharacters(in: CharacterSet(charactersIn: " -–—.()0123456789:"))
                if rest.count > 2, !isNoiseLine(rest) {
                    result[currentDay].lessons.append(Lesson(time: t, subject: rest))
                    pendingTime = nil
                } else {
                    pendingTime = t
                }
                continue
            }
            if let pt = pendingTime, line.count > 2, line.count < 80, !isNoiseLine(line) {
                result[currentDay].lessons.append(Lesson(time: pt, subject: line))
                pendingTime = nil
                continue
            }
            if subjHints.contains(where: { lower.contains($0) }) && line.count < 60 && !isNoiseLine(line) {
                if !result[currentDay].lessons.contains(where: { normalize($0.subject) == normalize(line) }) {
                    result[currentDay].lessons.append(Lesson(subject: line))
                }
            }
        }
        return result
    }


    // MARK: - Import from photo / pasted text
    func importSchedule(fromPastedText text: String) async {
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty else { statusMessage = "Буфер обмена пуст."; return }
        isLoadingSchedule = true
        defer { isLoadingSchedule = false }
        let parsed = parseScheduleFromText(t)
        let result = parsed.contains(where: { !$0.lessons.isEmpty }) ? parsed : parseScheduleFromLooseText(t)
        if result.contains(where: { !$0.lessons.isEmpty }) {
            mergeSchedule(result)
            statusMessage = "Расписание импортировано из текста."
        } else {
            statusMessage = "Не удалось распознать расписание в тексте. Попробуйте фото или ручной ввод."
        }
    }

    func importHomework(fromPastedText text: String) async {
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty else { statusMessage = "Буфер обмена пуст."; return }
        isLoadingHomework = true
        defer { isLoadingHomework = false }
        var items = parseHomeworkFromText(t)
        if items.isEmpty { items = parseHomeworkFromLooseText(t) }
        if !items.isEmpty {
            homework.insert(contentsOf: items, at: 0)
            statusMessage = "Домашнее задание импортировано из текста (\(items.count))."
        } else {
            statusMessage = "Не удалось распознать ДЗ в тексте. Попробуйте фото или ручной ввод."
        }
    }


    private func recognizeText(from image: UIImage) async throws -> String {
        guard let cgImage = image.cgImage else { return "" }
        return try await withCheckedThrowingContinuation { cont in
            let request = VNRecognizeTextRequest { request, error in
                if let error = error {
                    cont.resume(throwing: error)
                    return
                }
                let observations = (request.results as? [VNRecognizedTextObservation]) ?? []
                let lines = observations.compactMap { $0.topCandidates(1).first?.string }
                cont.resume(returning: lines.joined(separator: "\n"))
            }
            request.recognitionLanguages = ["ru-RU", "en-US"]
            request.recognitionLevel = .accurate
            request.usesLanguageCorrection = true
            let handler = VNImageRequestHandler(cgImage: cgImage, options: [:])
            do {
                try handler.perform([request])
            } catch {
                cont.resume(throwing: error)
            }
        }
    }
    func importSchedule(fromImage image: UIImage) async {
        isLoadingSchedule = true
        defer { isLoadingSchedule = false }
        do {
            let text = try await recognizeText(from: image)
            let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !t.isEmpty else { statusMessage = "На фото не найден текст."; return }
            let parsed = parseScheduleFromText(t)
            let result = parsed.contains(where: { !$0.lessons.isEmpty }) ? parsed : parseScheduleFromLooseText(t)
            if result.contains(where: { !$0.lessons.isEmpty }) {
                mergeSchedule(result)
                statusMessage = "Расписание распознано с фото."
            } else {
                statusMessage = "Текст найден, но расписание не распознано. Можно вставить текст вручную."
            }
        } catch {
            statusMessage = "Ошибка распознавания: \(error.localizedDescription)"
        }
    }

    func importHomework(fromImage image: UIImage) async {
        isLoadingHomework = true
        defer { isLoadingHomework = false }
        do {
            let text = try await recognizeText(from: image)
            let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !t.isEmpty else { statusMessage = "На фото не найден текст."; return }
            var items = parseHomeworkFromText(t)
            if items.isEmpty { items = parseHomeworkFromLooseText(t) }
            // If still empty, split lines into tasks
            if items.isEmpty {
                let lines = t.components(separatedBy: .newlines).map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { $0.count > 3 && !self.isNoiseLine($0) }
                for line in lines { items.append(HomeworkItem(subject: "", task: line, source: "photo")) }
            }
            if !items.isEmpty {
                homework.insert(contentsOf: items, at: 0)
                statusMessage = "ДЗ распознано с фото (\(items.count))."
            } else {
                statusMessage = "Не удалось распознать ДЗ на фото."
            }
        } catch {
            statusMessage = "Ошибка распознавания: \(error.localizedDescription)"
        }
    }
    private func parseHomeworkFromLooseText(_ text: String) -> [HomeworkItem] {
        let lines = text.components(separatedBy: .newlines).map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
        var items: [HomeworkItem] = []
        var currentSubject = ""
        let subjHints = ["матем","рус","литер","англ","физ","хим","биол","истор","геог","общ","информ","техн","муз","изо","физра","окр","алгеб","геометр","обж","труд","разговор","проект","естеств","литерат"]
        for raw in lines {
            let line = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            let lower = line.lowercased()
            if line.count < 3 || line.count > 260 { continue }
            if isNoiseLine(line) { continue }
            let isSubject = subjHints.contains(where: { lower.contains($0) }) && line.count < 45 && !lower.contains("задан")
            if isSubject { currentSubject = line; continue }
            let hasTaskMarker = lower.contains("§") || lower.contains("упр") || lower.contains("стр") || lower.contains("номер") || lower.contains("прочит") || lower.contains("выуч") || lower.contains("повтор") || lower.contains("реш") || lower.contains("напис") || lower.contains("подготов")
            if hasTaskMarker || (currentSubject != "" && line.count > 8) {
                items.append(HomeworkItem(subject: currentSubject, task: line, source: "school.mos.ru"))
            }
        }
        var uniq: [HomeworkItem] = []
        for it in items {
            let t = normalize(it.task)
            if t.isEmpty || t.count < 3 { continue }
            if !uniq.contains(where: { normalize($0.task)==t && normalize($0.subject)==normalize(it.subject) }) { uniq.append(it) }
        }
        return uniq
    }

    private func detectDayIndex(_ lower: String) -> Int? {
        let dayAliases: [(String, Int)] = [("понедель",0),("monday",0),("втор",1),("tuesday",1),("сред",2),("wednesday",2),("четвер",3),("thursday",3),("пятниц",4),("friday",4),("суббот",5),("saturday",5),("воскрес",6),("sunday",6)]
        for (a,i) in dayAliases { if lower.contains(a) { return i } }
        return nil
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
