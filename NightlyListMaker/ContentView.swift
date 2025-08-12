import SwiftUI
internal import Combine

// Shared styling
private struct DarkCard<Content: View>: View {
    let content: () -> Content
    init(@ViewBuilder content: @escaping () -> Content) { self.content = content }
    var body: some View {
        VStack(alignment: .leading, spacing: 8, content: content)
            .padding(12)
            .background(Color.black.opacity(0.6))
            .overlay(
                RoundedRectangle(cornerRadius: 16)
                    .stroke(Color.white.opacity(0.12))
                    .allowsHitTesting(false)
            )
            .cornerRadius(16)
    }
}

struct ContentView: View {
    @EnvironmentObject private var store: ListStore

    @State private var newCategory = ""
    @State private var newItem = ""
    @FocusState private var focusNewCategory: Bool
    @FocusState private var focusNewItem: Bool
    @FocusState private var isSearchFieldFocused: Bool

    @State private var categoryToDelete: Category? = nil

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            VStack(spacing: 0) {
                header

                // Three-column layout
                HStack(alignment: .top, spacing: 16) {
                    categoriesColumn.frame(minWidth: 260)
                    catalogColumn
                    planColumn.frame(minWidth: 320)
                }
                .padding(16)
                .foregroundColor(.white)
            }
        }
        .animation(.spring(response: 0.25, dampingFraction: 0.85), value: store.categories)
        .animation(.spring(response: 0.25, dampingFraction: 0.85), value: store.catalog)
        .animation(.spring(response: 0.25, dampingFraction: 0.85), value: store.plan)
    }

    // MARK: Header
    private var header: some View {
        HStack(spacing: 8) {
            Text("Nightly List Maker")
                .font(.system(size: 32, weight: .bold, design: .rounded))
                .padding(.vertical, 8)

            Spacer()

            Group {
                Button("Copy") { store.copyPlanToClipboard() }
                Button("Print") { store.printPlan() }
                Button("Export") { store.exportJSON() }
                Button("Import") { store.importJSON() }
            }
            .buttonStyle(.bordered)
            .tint(.white)
        }
        .padding(.horizontal, 16)
        .background(
            Color.black.opacity(0.85)
                .overlay(Divider().background(Color.white.opacity(0.1)), alignment: .bottom)
        )
    }

    // MARK: Categories
    private var categoriesColumn: some View {
        DarkCard {
            Label("Categories", systemImage: "folder")
                .font(.headline)

            HStack {
                TextField("Add category", text: $newCategory)
                    .textFieldStyle(.roundedBorder)
                    .focused($focusNewCategory)
                    .onSubmit {
                        let name = newCategory.trimmingCharacters(in: .whitespaces)
                        guard !name.isEmpty else { return }
                        store.addCategory(name)
                        newCategory = ""
                        focusNewCategory = true
                    }
                Button {
                    let name = newCategory.trimmingCharacters(in: .whitespaces)
                    guard !name.isEmpty else { return }
                    store.addCategory(name)
                    newCategory = ""
                    focusNewCategory = true
                } label: {
                    Image(systemName: "plus")
                }
                .buttonStyle(.borderedProminent)
                .tint(.white)
                .foregroundColor(.black)
            }

            ScrollView {
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 8) {
                        Button {
                            store.selectedCategoryId = nil
                            store.objectWillChange.send()
                        } label: {
                            HStack {
                                Image(systemName: store.selectedCategoryId == nil ? "chevron.right.circle.fill" : "chevron.right.circle")
                                Text("All").lineLimit(1)
                                Spacer()
                            }
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(8)
                    .background((store.selectedCategoryId == nil ? Color.white.opacity(0.1) : Color.clear))
                    .cornerRadius(10)

                    ForEach(store.categories) { cat in
                        categoryRow(cat)
                    }
                }
            }
            .frame(maxHeight: 520)

        }
        .alert("Delete Category?", isPresented: Binding(get: { categoryToDelete != nil }, set: { if !$0 { categoryToDelete = nil } })) {
            Button("Delete", role: .destructive) {
                if let cat = categoryToDelete { store.deleteCategory(cat.id) }
                categoryToDelete = nil
            }
            Button("Cancel", role: .cancel) { categoryToDelete = nil }
        } message: {
            Text("Are you sure you want to delete this category? Any items will be moved to Uncategorized.")
        }
    }

    private func categoryRow(_ c: Category) -> some View {
        HStack(spacing: 8) {
            Button {
                store.selectedCategoryId = c.id
                store.objectWillChange.send()
            } label: {
                HStack {
                    Image(systemName: store.selectedCategoryId == c.id ? "chevron.right.circle.fill" : "chevron.right.circle")
                    Text(c.name).lineLimit(1)
                    Spacer()
                }
            }
            .buttonStyle(.plain)

            Button {
                renameCategoryPrompt(c)
            } label: { Image(systemName: "pencil") }
            .buttonStyle(.bordered)
            .tint(.white)

            Button(role: .destructive) {
                categoryToDelete = c
            } label: { Image(systemName: "trash") }
            .buttonStyle(.bordered)
            .tint(.white.opacity(0.8))
            .disabled(c.id == "uncat")
        }
        .padding(8)
        .background((store.selectedCategoryId == c.id ? Color.white.opacity(0.1) : Color.clear))
        .cornerRadius(10)
    }

    private func renameCategoryPrompt(_ c: Category) {
        let alert = NSAlert()
        alert.messageText = "Rename Category"
        alert.informativeText = "Enter a new name:"
        let tf = NSTextField(string: c.name)
        tf.frame = .init(x: 0, y: 0, width: 240, height: 24)
        alert.accessoryView = tf
        alert.addButton(withTitle: "OK"); alert.addButton(withTitle: "Cancel")
        if alert.runModal() == .alertFirstButtonReturn {
            store.renameCategory(c.id, to: tf.stringValue)
        }
    }

    // MARK: Catalog
    private var catalogColumn: some View {
        DarkCard {
            Label("Item Catalog", systemImage: "magnifyingglass")
                .font(.headline)

            HStack {
                TextField("Search items…", text: $store.searchQuery)
                    .textFieldStyle(.roundedBorder)
                    .focused($isSearchFieldFocused)
                    .onSubmit {
                        store.objectWillChange.send()
                        isSearchFieldFocused = false
                    }
                Button {
                    isSearchFieldFocused = false
                } label: {
                    Image(systemName: "magnifyingglass")
                }
                .buttonStyle(.borderedProminent)
                .tint(.white)
                .foregroundColor(.black)
            }

            HStack {
                TextField("Add item \(store.selectedCategoryId.flatMap { "to \(store.categoryName($0))" } ?? "")",
                          text: $newItem)
                    .textFieldStyle(.roundedBorder)
                    .focused($focusNewItem)
                    .onSubmit {
                        let name = newItem.trimmingCharacters(in: .whitespaces)
                        guard !name.isEmpty else { return }
                        store.addItem(name)
                        newItem = ""
                        focusNewItem = true
                    }
                Button {
                    let name = newItem.trimmingCharacters(in: .whitespaces)
                    guard !name.isEmpty else { return }
                    store.addItem(name)
                    newItem = ""
                    focusNewItem = true
                } label: {
                    Image(systemName: "plus")
                }
                .buttonStyle(.borderedProminent)
                .tint(.white)
                .foregroundColor(.black)
            }

            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    ForEach(store.itemsGroupedByCategory(store.filteredCatalog), id: \.0) { group in
                        Text(group.0.uppercased())
                            .font(.caption)
                            .foregroundColor(.white.opacity(0.6))
                        VStack(spacing: 8) {
                            ForEach(group.1) { it in
                                catalogRow(it)
                            }
                        }
                    }
                }
            }
            .frame(maxHeight: 520)
        }
    }

    private func catalogRow(_ it: CatalogItem) -> some View {
        let onPlan = store.plan.contains { $0.id == it.id }
        return HStack(spacing: 10) {
            Button {
                store.toggleOnPlan(it.id)
            } label: {
                Image(systemName: onPlan ? "checkmark.circle.fill" : "plus.circle")
            }
            .buttonStyle(.bordered)
            .tint(onPlan ? .white : .white.opacity(0.8))

            Text(it.name).lineLimit(1)
            Spacer()
            Menu(store.categoryName(it.categoryId)) {
                Button("Uncategorized") { store.moveItem(it.id, toCategory: nil) }
                Divider()
                ForEach(store.categories.filter { $0.id != "uncat" }) { c in
                    Button(c.name) { store.moveItem(it.id, toCategory: c.id) }
                }
            }
            .menuStyle(.borderlessButton)
            .foregroundColor(.white)

            Button { renameItemPrompt(it) } label: { Image(systemName: "pencil") }
                .buttonStyle(.bordered)
                .tint(.white.opacity(0.9))

            Button(role: .destructive) { store.deleteItem(it.id) } label: { Image(systemName: "trash") }
                .buttonStyle(.bordered)
                .tint(.white.opacity(0.8))
        }
        .padding(8)
        .background(Color.black.opacity(0.6))
        .overlay(
            RoundedRectangle(cornerRadius: 12)
                .stroke(Color.white.opacity(0.12))
                .allowsHitTesting(false)
        )
        .cornerRadius(12)
    }

    private func renameItemPrompt(_ it: CatalogItem) {
        let alert = NSAlert()
        alert.messageText = "Rename Item"
        alert.informativeText = "Enter a new name:"
        let tf = NSTextField(string: it.name)
        tf.frame = .init(x: 0, y: 0, width: 240, height: 24)
        alert.accessoryView = tf
        alert.addButton(withTitle: "OK"); alert.addButton(withTitle: "Cancel")
        if alert.runModal() == .alertFirstButtonReturn {
            store.renameItem(it.id, to: tf.stringValue)
        }
    }

    // MARK: Plan
    private var planColumn: some View {
        DarkCard {
            HStack {
                Label("Tonight’s List", systemImage: "checklist")
                    .font(.headline)
                Spacer()
                Button {
                    store.clearPlan()
                } label: {
                    Label("Clear", systemImage: "xmark")
                }
                .buttonStyle(.bordered)
                .tint(.white.opacity(0.9))
            }

            if store.plan.isEmpty {
                Text("Nothing yet. Add items from the catalog.")
                    .foregroundColor(.white.opacity(0.6))
            } else {
                ScrollView {
                    VStack(spacing: 10) {
                        ForEach(store.plan) { p in
                            if let it = store.catalog.first(where: { $0.id == p.id }) {
                                planRow(item: it, plan: p)
                            }
                        }
                    }
                }
                .frame(maxHeight: 560)
            }
        }
    }

    private func planRow(item: CatalogItem, plan p: PlanItem) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(item.name).fontWeight(.semibold).lineLimit(1)
                Spacer()
                HStack(spacing: 8) {
                    Button { store.adjustQty(p.id, delta: -1) } label: { Text("-") }
                    Text("\(p.qty)").frame(minWidth: 28)
                    Button { store.adjustQty(p.id, delta: +1) } label: { Text("+") }
                    Button {
                        store.toggleOnPlan(p.id)
                    } label: {
                        Image(systemName: "trash")
                    }
                }
                .buttonStyle(.bordered)
                .tint(.white.opacity(0.9))
            }
            TextField("Add note (brand, size, etc.)", text: Binding(
                get: { p.note },
                set: { store.setNote(p.id, note: $0) }
            ))
            .textFieldStyle(.roundedBorder)
        }
        .padding(10)
        .background(Color.black.opacity(0.6))
        .overlay(
            RoundedRectangle(cornerRadius: 12)
                .stroke(Color.white.opacity(0.12))
                .allowsHitTesting(false)
        )
        .cornerRadius(12)
    }
}
