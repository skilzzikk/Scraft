import SwiftUI

struct ScheduleImportSheet: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) private var dismiss
    @State private var url: String = ""
    @State private var showWeb = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    ScraftSectionHeader(title: "Импорт расписания", subtitle: "Ссылка на mos.ru или любой JSON/страницу с расписанием.")

                    VStack(alignment: .leading, spacing: 8) {
                        Text("Ссылка")
                            .font(.system(size: 13, weight: .medium))
                            .foregroundColor(.black)
                        TextField("https://mos.ru/...", text: $url)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .keyboardType(.URL)
                            .padding(12)
                            .background(Color.scraftSurface)
                            .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color.scraftLine, lineWidth: 1))
                            .clipShape(RoundedRectangle(cornerRadius: 10))
                    }

                    ScraftPrimaryButton(store.isLoadingSchedule ? "Загрузка..." : "Импортировать", systemImage: "arrow.down.circle") {
                        Task {
                            await store.importSchedule(from: url.isEmpty ? store.mosRuScheduleURL : url)
                        }
                    }
                    .disabled(store.isLoadingSchedule || (url.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && store.mosRuScheduleURL.isEmpty))

                    ScraftGhostButton("Открыть mos.ru в браузере", systemImage: "safari") {
                        if url.isEmpty { url = store.mosRuScheduleURL.isEmpty ? "https://www.mos.ru/" : store.mosRuScheduleURL }
                        showWeb = true
                    }

                    ScraftCard {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("Как это работает")
                                .font(.system(size: 15, weight: .semibold))
                            Text("• Если ссылка отдаёт JSON с расписанием — уроки добавятся автоматически.\n• Если это обычная страница mos.ru, приложение попробует распознать текст.\n• Если mos.ru требует вход, откройте страницу в браузере, авторизуйтесь и скопируйте актуальную ссылку/данные. При необходимости добавьте уроки вручную.")
                                .font(.system(size: 13))
                                .foregroundColor(.scraftMuted)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }

                    if !store.mosRuScheduleURL.isEmpty {
                        Text("Сохранённая ссылка: \(store.mosRuScheduleURL)")
                            .font(.system(size: 12))
                            .foregroundColor(.scraftMuted)
                    }
                }
                .padding(16)
            }
            .background(Color.white)
            .navigationTitle("Импорт")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Закрыть") { dismiss() }.foregroundColor(.black)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Сохранить ссылку") {
                        let v = url.trimmingCharacters(in: .whitespacesAndNewlines)
                        if !v.isEmpty { store.mosRuScheduleURL = v }
                        dismiss()
                    }
                    .foregroundColor(.black)
                }
            }
            .sheet(isPresented: $showWeb) {
                WebImportView(title: "mos.ru", urlString: url.isEmpty ? "https://www.mos.ru/" : url) { selected in
                    url = selected
                    store.mosRuScheduleURL = selected
                }
            }
            .onAppear { url = store.mosRuScheduleURL }
        }
    }
}
