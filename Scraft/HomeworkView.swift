import SwiftUI

struct HomeworkView: View {
    @EnvironmentObject var store: AppStore
    @State private var showAdd = false
    @State private var editingItem: HomeworkItem? = nil
    @State private var showImport = false
    @State private var filter: Filter = .all

    enum Filter: String, CaseIterable {
        case all = "Все"
        case active = "Активные"
        case done = "Готово"
    }

    var filtered: [HomeworkItem] {
        switch filter {
        case .all: return store.homework
        case .active: return store.homework.filter { !$0.done }
        case .done: return store.homework.filter { $0.done }
        }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    header
                    filterPicker
                    listBlock
                    importBlock
                }
                .padding(16)
                .padding(.bottom, 24)
            }
            .background(Color.scraftBackground)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .principal) {
                    Text("Scraft")
                        .font(.system(size: 20, weight: .bold, design: .serif))
                        .foregroundColor(.scraftInk)
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button {
                        editingItem = nil
                        showAdd = true
                    } label: {
                        Image(systemName: "plus")
                            .foregroundColor(.scraftInk)
                    }
                }
            }
            .sheet(isPresented: $showAdd) {
                HomeworkEditorSheet(
                    title: editingItem == nil ? "Новое задание" : "Редактировать задание",
                    item: editingItem ?? HomeworkItem()
                ) { result in
                    if let editingItem {
                        var updated = result
                        updated.id = editingItem.id
                        updated.source = editingItem.source
                        store.updateHomework(updated)
                    } else {
                        store.addHomework(result)
                    }
                }
            }
            .sheet(isPresented: $showImport) {
                HomeworkImportSheet().environmentObject(store)
            }
            .overlay(alignment: .top) {
                if let msg = store.statusMessage {
                    StatusBanner(message: msg) {
                        store.statusMessage = nil
                    }
                    .padding(.top, 8)
                    .padding(.horizontal, 16)
                }
            }
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Домашнее задание")
                .font(.system(size: 32, weight: .bold, design: .serif))
                .foregroundColor(.scraftInk)
            Text("Ничего не теряется. Всё под контролем.")
                .font(.system(size: 14))
                .foregroundColor(.scraftMuted)
        }
        .padding(.top, 4)
    }

    private var filterPicker: some View {
        HStack(spacing: 8) {
            ForEach(Filter.allCases, id: \.self) { f in
                let selected = f == filter
                Button {
                    filter = f
                } label: {
                    Text(f.rawValue)
                        .font(.system(size: 13, weight: .semibold))
                        .padding(.horizontal, 14)
                        .padding(.vertical, 10)
                        .background(selected ? Color.scraftInk : Color.scraftBackground)
                        .foregroundColor(selected ? Color.scraftBackground : Color.scraftInk)
                        .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color.scraftInk, lineWidth: 1))
                        .clipShape(RoundedRectangle(cornerRadius: 10))
                }
                .buttonStyle(.plain)
            }
            Spacer()
        }
    }

    private var listBlock: some View {
        VStack(alignment: .leading, spacing: 12) {
            ScraftSectionHeader(title: "Задания", subtitle: "\(store.homework.filter{!$0.done}.count) активных")

            if filtered.isEmpty {
                ScraftCard {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("Список пуст")
                            .font(.system(size: 17, weight: .semibold))
                        Text("Добавьте домашнее задание вручную или загрузите его с school.mos.ru по ссылке.")
                            .font(.system(size: 14))
                            .foregroundColor(.scraftMuted)
                        HStack(spacing: 10) {
                            ScraftPrimaryButton("Добавить", systemImage: "plus") {
                                editingItem = nil
                                showAdd = true
                            }
                            ScraftGhostButton("Из school.mos.ru", systemImage: "link") {
                                showImport = true
                            }
                        }
                    }
                }
            } else {
                VStack(spacing: 10) {
                    ForEach(filtered) { item in
                        homeworkCard(item)
                    }
                }
            }
        }
    }

    private func homeworkCard(_ item: HomeworkItem) -> some View {
        ScraftCard {
            HStack(alignment: .top, spacing: 12) {
                Button {
                    store.toggleHomework(item)
                } label: {
                    Image(systemName: item.done ? "checkmark.square.fill" : "square")
                        .font(.system(size: 22))
                        .foregroundColor(.scraftInk)
                }
                .buttonStyle(.plain)
                .padding(.top, 2)

                VStack(alignment: .leading, spacing: 4) {
                    if !item.subject.isEmpty {
                        Text(item.subject)
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundColor(.scraftMuted)
                            .textCase(.uppercase)
                    }
                    Text(item.task.isEmpty ? "Без описания" : item.task)
                        .font(.system(size: 16, weight: .medium))
                        .foregroundColor(item.done ? .scraftMuted : .scraftInk)
                        .strikethrough(item.done, color: .scraftMuted)
                        .fixedSize(horizontal: false, vertical: true)
                    HStack(spacing: 8) {
                        if let due = item.dueDate {
                            Label(due.formatted(date: .abbreviated, time: .omitted), systemImage: "calendar")
                                .font(.system(size: 12))
                                .foregroundColor(.scraftMuted)
                        }
                        if item.source == "school.mos.ru" {
                            Text("school.mos.ru")
                                .font(.system(size: 10, weight: .semibold))
                                .padding(.horizontal, 6)
                                .padding(.vertical, 3)
                                .background(Color.scraftBackground)
                                .overlay(RoundedRectangle(cornerRadius: 5).stroke(Color.scraftInk, lineWidth: 1))
                                .clipShape(RoundedRectangle(cornerRadius: 5))
                        }
                    }
                }
                Spacer()
                Menu {
                    Button { editingItem = item; showAdd = true } label: {
                        Label("Изменить", systemImage: "pencil")
                    }
                    Button(role: .destructive) {
                        store.deleteHomework(item.id)
                    } label: {
                        Label("Удалить", systemImage: "trash")
                    }
                } label: {
                    Image(systemName: "ellipsis")
                        .foregroundColor(.scraftInk)
                        .frame(width: 28, height: 28)
                }
            }
        }
    }

    private var importBlock: some View {
        ScraftCard {
            VStack(alignment: .leading, spacing: 10) {
                Text("ДЗ из school.mos.ru")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundColor(.black)
                Text("Войдите в school.mos.ru во встроенном браузере и загрузите ДЗ. Загруженные задания помечаются меткой school.mos.ru.")
                    .font(.system(size: 13))
                    .foregroundColor(.scraftMuted)
                    .fixedSize(horizontal: false, vertical: true)
                ScraftGhostButton("Открыть импорт", systemImage: "link.badge.plus") {
                    showImport = true
                }
                if store.homework.contains(where: { $0.source == "mos.ru" }) {
                    Button(role: .destructive) {
                        store.clearMosHomework()
                    } label: {
                        Text("Удалить задания из school.mos.ru")
                            .font(.system(size: 13))
                    }
                    .padding(.top, 4)
                }
            }
        }
    }
}
