import SwiftUI

struct SettingsView: View {
    @EnvironmentObject var store: AppStore
    @State private var showResetSchedule = false
    @State private var showResetHomework = false
    @State private var showResetAll = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    ScraftSectionHeader(title: "Настройки", subtitle: "Внешний вид и данные приложения")

                    ScraftCard {
                        VStack(alignment: .leading, spacing: 12) {
                            Text("Тема")
                                .font(.system(size: 15, weight: .semibold))
                                .foregroundColor(.scraftInk)
                            Text("Выберите оформление Scraft")
                                .font(.system(size: 13))
                                .foregroundColor(.scraftMuted)
                            HStack(spacing: 8) {
                                ForEach(AppAppearance.allCases) { option in
                                    Button {
                                        store.appearance = option
                                    } label: {
                                        VStack(spacing: 6) {
                                            Image(systemName: icon(for: option))
                                                .font(.system(size: 16, weight: .semibold))
                                            Text(option.rawValue)
                                                .font(.system(size: 12, weight: .medium))
                                                .multilineTextAlignment(.center)
                                        }
                                        .foregroundColor(store.appearance == option ? .scraftBackground : .scraftInk)
                                        .frame(maxWidth: .infinity)
                                        .padding(.vertical, 12)
                                        .background(store.appearance == option ? Color.scraftInk : Color.scraftBackground)
                                        .overlay(
                                            RoundedRectangle(cornerRadius: 10)
                                                .stroke(Color.scraftInk, lineWidth: 1)
                                        )
                                        .clipShape(RoundedRectangle(cornerRadius: 10))
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                    }

                    ScraftCard {
                        VStack(alignment: .leading, spacing: 10) {
                            Text("Импорт")
                                .font(.system(size: 15, weight: .semibold))
                                .foregroundColor(.scraftInk)
                            infoRow("Ссылка расписания", value: store.mosRuScheduleURL.isEmpty ? "не задана" : store.mosRuScheduleURL)
                            infoRow("Ссылка ДЗ", value: store.mosRuHomeworkURL.isEmpty ? "не задана" : store.mosRuHomeworkURL)
                            Text("Для school.mos.ru используйте встроенный браузер и кнопку «Взять с этой страницы» после входа.")
                                .font(.system(size: 12))
                                .foregroundColor(.scraftMuted)
                        }
                    }

                    ScraftCard {
                        VStack(alignment: .leading, spacing: 10) {
                            Text("Данные")
                                .font(.system(size: 15, weight: .semibold))
                                .foregroundColor(.scraftInk)
                            ScraftGhostButton("Очистить расписание", systemImage: "trash") { showResetSchedule = true }
                            ScraftGhostButton("Очистить домашние задания", systemImage: "trash") { showResetHomework = true }
                            Button(role: .destructive) {
                                showResetAll = true
                            } label: {
                                HStack(spacing: 8) {
                                    Image(systemName: "exclamationmark.triangle")
                                    Text("Сбросить всё").fontWeight(.medium)
                                }
                                .foregroundColor(.scraftInk)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 12)
                                .background(Color.scraftBackground)
                                .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.scraftInk, lineWidth: 1))
                                .clipShape(RoundedRectangle(cornerRadius: 12))
                            }
                            .buttonStyle(.plain)
                        }
                    }

                    ScraftCard {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("О приложении")
                                .font(.system(size: 15, weight: .semibold))
                                .foregroundColor(.scraftInk)
                            Text("Scraft — школьный дневник: расписание и домашние задания.")
                                .font(.system(size: 13))
                                .foregroundColor(.scraftMuted)
                            Text("Версия 1.0")
                                .font(.system(size: 12))
                                .foregroundColor(.scraftMuted)
                        }
                    }
                }
                .padding(16)
            }
            .background(Color.scraftBackground)
            .navigationBarTitleDisplayMode(.inline)
            .alert("Очистить расписание?", isPresented: $showResetSchedule) {
                Button("Отмена", role: .cancel) {}
                Button("Очистить", role: .destructive) { store.clearSchedule() }
            } message: { Text("Все уроки будут удалены.") }
            .alert("Очистить домашние задания?", isPresented: $showResetHomework) {
                Button("Отмена", role: .cancel) {}
                Button("Очистить", role: .destructive) { store.clearHomework() }
            } message: { Text("Все задания будут удалены.") }
            .alert("Сбросить всё?", isPresented: $showResetAll) {
                Button("Отмена", role: .cancel) {}
                Button("Сбросить", role: .destructive) { store.resetAll() }
            } message: { Text("Будут удалены расписание, ДЗ и сохранённые ссылки.") }
        }
    }

    private func infoRow(_ title: String, value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.system(size: 12, weight: .semibold)).foregroundColor(.scraftMuted)
            Text(value).font(.system(size: 13)).foregroundColor(.scraftInk).lineLimit(2)
        }
    }

    private func icon(for option: AppAppearance) -> String {
        switch option {
        case .system: return "circle.lefthalf.filled"
        case .light: return "sun.max"
        case .dark: return "moon"
        }
    }
}
