import SwiftUI

struct LessonEditorSheet: View {
    @Environment(\.dismiss) private var dismiss
    let title: String
    @State var lesson: Lesson
    let onSave: (Lesson) -> Void

    var body: some View {
        NavigationStack {
            Form {
                Section("Предмет") {
                    TextField("Например, Математика", text: $lesson.subject)
                        .textInputAutocapitalization(.sentences)
                }
                Section("Время") {
                    TextField("Например, 08:30 - 09:15", text: $lesson.time)
                        .keyboardType(.numbersAndPunctuation)
                }
                Section("Кабинет") {
                    TextField("Например, 204", text: $lesson.room)
                        .textInputAutocapitalization(.sentences)
                }
                Section("Учитель") {
                    TextField("Имя учителя (необязательно)", text: $lesson.teacher)
                        .textInputAutocapitalization(.words)
                }
            }
            .scrollContentBackground(.hidden)
            .background(Color.scraftBackground)
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Отмена") { dismiss() }
                        .foregroundColor(.black)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Сохранить") {
                        onSave(lesson)
                        dismiss()
                    }
                    .fontWeight(.semibold)
                    .foregroundColor(.black)
                    .disabled(lesson.subject.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
        .presentationDetents([.medium, .large])
    }
}
