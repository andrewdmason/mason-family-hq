import XCTest

@MainActor
final class SectionFoldTests: XCTestCase {
    private func todo(_ id: String, section: String?, order: Double) -> Todo {
        Todo(
            id: id, title: id, notes: nil, bucket: .anytime, assigneeEmail: "me", creatorEmail: "me", projectId: "p",
            sectionId: section, snoozedUntil: nil, completedAt: nil, sortOrder: order, createdAt: "2026-01-01T00:00:00Z")
    }

    private func library() -> TodoLibrary {
        TodoLibrary(
            tasks: [
                todo("loose", section: nil, order: 1), todo("a1", section: "a", order: 1), todo("a2", section: "a", order: 2),
                todo("b1", section: "b", order: 1),
            ],
            projects: [TodoProject(id: "p", name: "P", sortOrder: 1, areaId: "x")],
            sections: [
                TodoSection(id: "a", projectId: "p", name: "A", sortOrder: 1),
                TodoSection(id: "b", projectId: "p", name: "B", sortOrder: 2),
            ],
            areas: [TodoArea(id: "x", name: "X", sortOrder: 1)])
    }

    private func store(saveFile: URL? = nil) -> TodoStore {
        let store = TodoStore(library: library(), saveFile: saveFile)
        store.go(.project("p"))
        return store
    }

    func testFoldingHidesTheToDosButKeepsTheHeadingAndCount() {
        let store = store()
        store.toggleSection("a")
        XCTAssertEqual(store.listRows.map(\.id), ["heading", "loose", "group-a", "group-b", "b1"])
        XCTAssertEqual(store.listRows[0], .heading(title: "P", count: 4))
        XCTAssertEqual(store.listRows[2], .group(id: "a", name: "A", fold: .closed(count: 2)))
        store.toggleSection("a")
        XCTAssertEqual(store.visible.map(\.id), ["loose", "a1", "a2", "b1"])
    }

    func testFoldedSectionsAreRememberedAndNeverSynced() throws {
        let file = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString + ".json")
        defer { try? FileManager.default.removeItem(at: file) }
        let first = store(saveFile: file)
        let base = library()
        first.toggleSection("a")
        XCTAssertTrue(first.pendingChanges(against: base).sections.isEmpty)
        first.saveToDiskNow()
        let reopened = TodoStore(library: try TodoStore.decode(Data(contentsOf: file)), saveFile: nil)
        XCTAssertEqual(reopened.collapsedSectionIDs, ["a"])
    }

    func testTheSelectionNeverStaysOnAHiddenToDo() {
        let store = store()
        store.selectedID = "a2"
        store.toggleSection("a")
        XCTAssertEqual(store.selectedID, "b1")
        store.moveSelection(by: -1)
        XCTAssertEqual(store.selectedID, "loose", "the keys step over a folded section")
        store.selectAll()
        XCTAssertEqual(store.selectedIDs, ["loose", "b1"])
        store.move(["b1"], toGroup: "a", before: nil)
        XCTAssertEqual(store.todos.first { $0.id == "b1" }?.sectionId, "a")
        XCTAssertEqual(store.selectedIDs, ["loose"])
    }

    func testDeletingASectionOpensTheOneItsToDosJoin() {
        let store = store()
        store.toggleSection("a")
        store.deleteSection("b")
        XCTAssertEqual(store.visible.map(\.id), ["loose", "a1", "a2", "b1"])
    }

    func testProjectHeadingsInAnytimeDontFold() {
        let store = store()
        store.me = "me"
        store.go(.view(.anytime))
        XCTAssertEqual(store.listRows[1], .group(id: "p", name: "P", fold: nil))
    }
}
