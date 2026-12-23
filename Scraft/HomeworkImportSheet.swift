import SwiftUI
import UIKit
import PhotosUI

struct HomeworkImportSheet: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) private var dismiss
    @State private var url: String = ""
    @State private var showWeb = false
    @State private var pickedPhoto: PhotosPickerItem? = nil
    @State private var photoBusy = false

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
                            Text("Как это работает")
                                .font(.system(size: 15, weight: .semibold))
                            Text("• Откройте school.mos.ru во встроенном браузере, войдите и откройте раздел \"Домашние задания\".\n• Нажмите \"Взять с этой страницы\" — приложение попробует считать ДЗ.\n• Если сайт не отдаёт данные, используйте фото/текст ниже.")
                                .font(.system(size: 13))
                                .foregroundColor(.scraftMuted)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }

                    ScraftCard {
                        VStack(alignment: .leading, spacing: 10) {
                            Text("Авто-импорт по фото")
                                .font(.system(size: 15, weight: .semibold))
                            Text("Сфотографируйте ДЗ (или выберите скриншот) — текст распознается автоматически.")
                                .font(.system(size: 13))
                                .foregroundColor(.scraftMuted)
                            PhotosPicker(selection: $pickedPhoto, matching: .images) {
                                Label(photoBusy ? "Распознаю..." : "Выбрать фото ДЗ", systemImage: "photo")
                                    .font(.system(size: 14, weight: .medium))
                                    .foregroundColor(.black)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 10)
                                    .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color.scraftInk, lineWidth: 1))
                            }
                            .disabled(photoBusy)
                        }
                    }

                    ScraftCard {
                        VStack(alignment: .leading, spacing: 10) {
                            Text("Вставить текст")
                                .font(.system(size: 15, weight: .semibold))
                            Text("Скопируйте ДЗ и нажмите кнопку — Scraft разберёт его по предметам.")
                                .font(.system(size: 13))
                                .foregroundColor(.scraftMuted)
                            ScraftGhostButton("Импортировать из буфера обмена", systemImage: "doc.on.clipboard") {
                                let t = UIPasteboard.general.string ?? ""
                                Task { await store.importHomework(fromPastedText: t) }
                            }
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
            .background(Color.scraftBackground)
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
            .onChange(of: pickedPhoto) { newItem in
                guard let newItem else { return }
                Task {
                    photoBusy = true
                    defer { photoBusy = false; pickedPhoto = nil }
                    if let data = try? await newItem.loadTransferable(type: Data.self), let image = UIImage(data: data) {
                        await store.importHomework(fromImage: image)
                    } else {
                        store.setStatus("Не удалось прочитать фото.")
                    }
                }
            }
        }
    }
}
