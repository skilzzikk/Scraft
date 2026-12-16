import SwiftUI

struct HomeworkImportSheet: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) private var dismiss
    @State private var url: String = ""
    @State private var showWeb = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    ScraftSectionHeader(title: "ДЗ из school.mos.ru", subtitle: "Войдите в school.mos.ru и загрузите домашнее задание.")

                    VStack(alignment: .leading, spacing: 8) {
                        Text("Ссылка")
                            .font(.system(size: 13, weight: .medium))
                            .foregroundColor(.black)
                        TextField("https://school.mos.ru/...", text: $url)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .keyboardType(.URL)
                            .padding(12)
                            .background(Color.scraftSurface)
                            .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color.scraftLine, lineWidth: 1))
                            .clipShape(RoundedRectangle(cornerRadius: 10))
                    }

                    ScraftPrimaryButton(store.isLoadingHomework ? "Загрузка..." : "Загрузить ДЗ", systemImage: "arrow.down.circle") {
                        Task {
                            await store.importHomework(from: url.isEmpty ? store.mosRuHomeworkURL : url)
                        }
                    }
                    .disabled(store.isLoadingHomework || (url.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && store.mosRuHomeworkURL.isEmpty))

                    ScraftGhostButton("Открыть school.mos.ru в браузере", systemImage: "safari") {
                        if url.isEmpty { url = store.mosRuHomeworkURL.isEmpty ? "https://school.mos.ru/" : store.mosRuHomeworkURL }
                        showWeb = true
                    }

                    ScraftCard {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("Примечание")
                                .font(.system(size: 15, weight: .semibold))
                            Text("school.mos.ru требует авторизацию. Откройте встроенный браузер, войдите, перейдите к нужному разделу (домашние задания/расписание) и нажмите \"Использовать ссылку\", затем загрузите. Если автоматически не распознаётся — можно добавить вручную.")
                                .font(.system(size: 13))
                                .foregroundColor(.scraftMuted)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }

                    if !store.mosRuHomeworkURL.isEmpty {
                        Text("Сохранённая ссылка: \(store.mosRuHomeworkURL)")
                            .font(.system(size: 12))
                            .foregroundColor(.scraftMuted)
                    }
                }
                .padding(16)
            }
            .background(Color.white)
            .navigationTitle("Импорт ДЗ")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Закрыть") { dismiss() }.foregroundColor(.black)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Сохранить ссылку") {
                        let v = url.trimmingCharacters(in: .whitespacesAndNewlines)
                        if !v.isEmpty { store.mosRuHomeworkURL = v }
                        dismiss()
                    }
                    .foregroundColor(.black)
                }
            }
            .sheet(isPresented: $showWeb) {
                WebImportView(title: "school.mos.ru", urlString: url.isEmpty ? "https://school.mos.ru/" : url, onUseURL: { selected in
                    url = selected
                    store.mosRuHomeworkURL = selected
                }, onImportPage: { selected, payload in
                    url = selected
                    store.mosRuHomeworkURL = selected
                    Task { await store.importHomework(fromPagePayload: payload, sourceURL: selected) }
                })
            }
            .onAppear { url = store.mosRuHomeworkURL }
        }
    }
}
