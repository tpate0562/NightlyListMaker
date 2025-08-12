import SwiftUI
import UniformTypeIdentifiers
internal import Combine

// MARK: - Models

struct Category: Identifiable, Codable, Hashable {
    var id: String = UUID().uuidString
    var name: String
}

struct CatalogItem: Identifiable, Codable, Hashable {
    var id: String = UUID().uuidString
    var name: String
    var categoryId: String? // nil = Uncategorized
}

struct PlanItem: Identifiable, Codable, Hashable {
    var id: String // CatalogItem.id
    var qty: Int = 1
    var note: String = ""
}

struct PersistedData: Codable {
    var categories: [Category]
    var catalog: [CatalogItem]
    var plan: [PlanItem]
}

// MARK: - Store

@MainActor
final class ListStore: ObservableObject {
    let objectWillChange = ObservableObjectPublisher()

    @Published var categories: [Category] = [Category(id: "uncat", name: "Uncategorized")]
    @Published var catalog: [CatalogItem] = []
    @Published var plan: [PlanItem] = []
    @Published var selectedCategoryId: String? = nil // nil = show all
    @Published var searchQuery: String = ""

    var filteredCatalog: [CatalogItem] {
        let q = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return catalog.filter { item in
            let catOK  = (selectedCategoryId == nil) || (item.categoryId == selectedCategoryId)
            let textOK = q.isEmpty || item.name.lowercased().contains(q)
            return catOK && textOK
        }
    }

    // MARK: init / persistence
    private let fileURL: URL

    init() {
        fileURL = Self.defaultDataURL()
        load()
    }

    static func defaultDataURL() -> URL {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
            .appendingPathComponent("NightlyListMaker", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("data.json")
    }

    func load() {
        guard let data = try? Data(contentsOf: fileURL) else { return }
        if let decoded = try? JSONDecoder().decode(PersistedData.self, from: data) {
            self.categories = decoded.categories
            self.catalog = decoded.catalog
            self.plan = decoded.plan
            if !categories.contains(where: {$0.id=="uncat"}) {
                categories.insert(Category(id: "uncat", name: "Uncategorized"), at: 0)
            }
        }
    }

    func save() {
        let payload = PersistedData(categories: categories, catalog: catalog, plan: plan)
        do {
            let data = try JSONEncoder().encode(payload)
            try data.write(to: fileURL, options: .atomic)
        } catch {
            print("Save failed:", error)
        }
    }

    // MARK: Category ops
    func addCategory(_ name: String) {
        let trimmed = name.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else { return }
        categories = categories + [Category(name: trimmed)]   // <- reassign
        save()
    }

    func renameCategory(_ id: String, to name: String) {
        categories = categories.map { c in
            var c2 = c
            if c.id == id { c2.name = name }
            return c2
        }
        save()
    }

    func deleteCategory(_ id: String) {
        guard id != "uncat" else { return }
        catalog = catalog.map { item in
            var m = item
            if m.categoryId == id { m.categoryId = nil }
            return m
        }
        categories = categories.filter { $0.id != id }
        if selectedCategoryId == id { selectedCategoryId = nil }
        save()
    }

    // Item ops
    func addItem(_ name: String) {
        objectWillChange.send()
        let trimmed = name.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else { return }
        catalog = catalog + [CatalogItem(name: trimmed, categoryId: selectedCategoryId)]
        save()
    }

    func renameItem(_ id: String, to name: String) {
        catalog = catalog.map { i in
            var j = i
            if j.id == id { j.name = name }
            return j
        }
        save()
    }

    func moveItem(_ id: String, toCategory catId: String?) {
        objectWillChange.send()
        catalog = catalog.map { i in
            var j = i
            if j.id == id { j.categoryId = catId }
            return j
        }
        save()
    }

    func deleteItem(_ id: String) {
        catalog = catalog.filter { $0.id != id }
        plan = plan.filter { $0.id != id }
        save()
    }

    // Plan ops
    func toggleOnPlan(_ id: String) {
        objectWillChange.send()
        if plan.contains(where: { $0.id == id }) {
            plan = plan.filter { $0.id != id }
        } else {
            plan = plan + [PlanItem(id: id, qty: 1)]
        }
        save()
    }

    func adjustQty(_ id: String, delta: Int) {
        plan = plan.map { p in
            var q = p
            if q.id == id { q.qty = max(0, q.qty + delta) }
            return q
        }.filter { $0.qty > 0 }
        save()
    }

    func setNote(_ id: String, note: String) {
        plan = plan.map { p in
            var q = p
            if q.id == id { q.note = note }
            return q
        }
        save()
    }

    func clearPlan() {
        plan.removeAll()
        save()
    }

    // MARK: Derived

    func categoryName(_ id: String?) -> String {
        if let id = id, let cat = categories.first(where: {$0.id == id}) { return cat.name }
        return "Uncategorized"
    }
    func itemsGroupedByCategory(_ items: [CatalogItem]) -> [(String, [CatalogItem])] {
        let names = Dictionary(uniqueKeysWithValues: categories.map { ($0.id, $0.name) })
        let grouped = Dictionary(grouping: items) { (item: CatalogItem) in
            names[item.categoryId ?? "uncat"] ?? "Uncategorized"
        }
        return grouped.keys.sorted().map { ($0, grouped[$0] ?? []) }
    }

    // MARK: Clipboard/Export/Import/Print
    func planAsText() -> String {
        var byCat: [String: [(CatalogItem, PlanItem)]] = [:]
        for p in plan {
            if let it = catalog.first(where: {$0.id == p.id}) {
                let cat = categoryName(it.categoryId)
                byCat[cat, default: []].append((it, p))
            }
        }
        var lines: [String] = []
        for key in byCat.keys.sorted() {
            lines.append("• \(key)")
            for (it, p) in byCat[key] ?? [] {
                let note = p.note.isEmpty ? "" : " — \(p.note)"
                lines.append("  - \(it.name) x\(p.qty)\(note)")
            }
            lines.append("")
        }
        return lines.joined(separator: "\n")
    }

    func copyPlanToClipboard() {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(planAsText(), forType: .string)
    }

    func exportJSON() {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.json]
        panel.nameFieldStringValue = "nightly-list.json"
        panel.begin { [weak self] res in
            guard res == .OK, let url = panel.url, let self else { return }
            let payload = PersistedData(categories: self.categories, catalog: self.catalog, plan: self.plan)
            do {
                let data = try JSONEncoder().encode(payload)
                try data.write(to: url)
            } catch { NSAlert(error: error).runModal() }
        }
    }

    func importJSON() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.json]
        panel.allowsMultipleSelection = false
        panel.begin { [weak self] res in
            guard res == .OK, let url = panel.url, let self else { return }
            do {
                let data = try Data(contentsOf: url)
                let decoded = try JSONDecoder().decode(PersistedData.self, from: data)
                self.categories = decoded.categories
                self.catalog = decoded.catalog
                self.plan = decoded.plan
                if !self.categories.contains(where: {$0.id=="uncat"}) {
                    self.categories.insert(Category(id: "uncat", name: "Uncategorized"), at: 0)
                }
                self.save()
            } catch { NSAlert(error: error).runModal() }
        }
    }

    func printPlan() {
        let text = planAsText()
        let view = NSTextView(frame: .init(x: 0, y: 0, width: 600, height: 800))
        view.string = text
        view.isEditable = false
        let printInfo = NSPrintInfo.shared
        let op = NSPrintOperation(view: view, printInfo: printInfo)
        op.run()
    }
}
