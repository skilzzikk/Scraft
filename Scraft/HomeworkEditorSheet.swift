import SwiftUI

struct HomeworkEditorSheet: View {
    @Environment(\.dismiss) private var dismiss
    let title: String
    @State var item: HomeworkItem
    let onSave: (HomeworkItem) -> Void
    @State private var hasDueDate: Bool = false

    var body: some View {
        NavigationStack {
            Form {
                Section("Предмет") {
                    TextField("Например, Русский язык", text: $item.subject)
                        .textInputAutocapitalization(.sentences)
                }
                Section("Задание") {
                    TextEditor(text: $item.task)
                        .frame(minHeight: 100)
                        .overlay(alignment: .topLeading) {
                            if item.task.isEmpty {
                                Text("Что нужно сделать?")
                                    .foregroundColor(.gray.opacity(0.5))
                                    .padding(.top, 8)
                                    .padding(.leading, 5)
                                    .allowsHitTesting(false)
                            }
                        }
                }
                Section("Срок") {
                    Toggle("Указать дату", isOn: $hasDueDate)
                        .tint(.black)
                    if hasDueDate {
                        DatePicker("Сдать до", selection: Binding(
                            get: { item.dueDate ?? Date() },
                            set: { item.dueDate = $0 }
                        ), displayedComponents: .date)
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(Color.scraftBackground)
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Отмена") { dismiss() }.foregroundColor(.black)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Сохранить") {
                        if !hasDueDate { item.dueDate = nil }
                        onSave(item)
                        dismiss()
                    }
                    .fontWeight(.semibold)
                    .foregroundColor(.black)
                    .disabled(item.task.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && item.subject.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
            .onAppear { hasDueDate = item.dueDate != nil }
        }
        .presentationDetents([.medium, .large])
    }
}
