import AppKit
import Foundation

// All notes live in one JSON file; attachments are copied into a folder per note.
@MainActor
final class MemoStore: ObservableObject {
    static let shared = MemoStore()

    @Published private(set) var memos: [Memo] = []
    let folder: URL
    private(set) var isFirstRun = false
    private var saveWork: DispatchWorkItem?

    var file: URL { folder.appendingPathComponent("memos.json") }
    var attachmentsFolder: URL { folder.appendingPathComponent("attachments", isDirectory: true) }

    init() {
        if let test = ProcessInfo.processInfo.environment["BLT_DATA_DIR"] {
            folder = URL(fileURLWithPath: test, isDirectory: true) // test runs never touch real notes
        } else {
            folder = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
                .appendingPathComponent("Bianlitie", isDirectory: true)
        }
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        if let data = try? Data(contentsOf: file) {
            let dec = JSONDecoder()
            dec.dateDecodingStrategy = .iso8601
            memos = (try? dec.decode([Memo].self, from: data)) ?? []
        } else {
            isFirstRun = true
        }
    }

    func memo(_ id: UUID) -> Memo? { memos.first { $0.id == id } }

    // touch: false for changes that are not edits (window position, open state).
    func update(_ id: UUID, touch: Bool = true, _ change: (inout Memo) -> Void) {
        guard let i = memos.firstIndex(where: { $0.id == id }) else { return }
        var m = memos[i]
        change(&m)
        guard m != memos[i] else { return }
        if touch { m.updated = Date() }
        memos[i] = m
        scheduleSave()
    }

    @discardableResult
    func create() -> Memo {
        var m = Memo()
        DefaultStyle.apply(to: &m)
        memos.append(m)
        scheduleSave()
        return m
    }

    // Notes in 最近删除 for more than 30 days are removed for good at launch.
    func purgeOldDeleted() {
        let cutoff = Date().addingTimeInterval(-30 * 24 * 3600)
        for m in memos where (m.deletedAt ?? .distantFuture) < cutoff { deleteForever(m.id) }
    }

    func deleteForever(_ id: UUID) {
        memos.removeAll { $0.id == id }
        let dir = attachmentsFolder.appendingPathComponent(id.uuidString, isDirectory: true)
        if FileManager.default.fileExists(atPath: dir.path) {
            try? FileManager.default.trashItem(at: dir, resultingItemURL: nil)
        }
        scheduleSave()
    }

    func url(for a: Attachment, of id: UUID) -> URL {
        attachmentsFolder.appendingPathComponent(id.uuidString, isDirectory: true).appendingPathComponent(a.storedName)
    }

    func attach(_ urls: [URL], to id: UUID) {
        let dir = attachmentsFolder.appendingPathComponent(id.uuidString, isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        var added: [Attachment] = []
        for u in urls {
            let a = Attachment(storedName: String(UUID().uuidString.prefix(8)) + "-" + u.lastPathComponent,
                               originalName: u.lastPathComponent)
            do {
                try FileManager.default.copyItem(at: u, to: dir.appendingPathComponent(a.storedName))
                added.append(a)
            } catch {
                NSSound.beep()
            }
        }
        if !added.isEmpty { update(id) { $0.attachments += added } }
    }

    func removeAttachment(_ a: Attachment, from id: UUID) {
        try? FileManager.default.trashItem(at: url(for: a, of: id), resultingItemURL: nil)
        update(id) { $0.attachments.removeAll { $0.id == a.id } }
    }

    func scheduleSave() {
        saveWork?.cancel()
        let w = DispatchWorkItem { [weak self] in
            MainActor.assumeIsolated { self?.saveNow() }
        }
        saveWork = w
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4, execute: w)
    }

    func saveNow() {
        saveWork?.cancel()
        let enc = JSONEncoder()
        enc.dateEncodingStrategy = .iso8601
        enc.outputFormatting = [.prettyPrinted, .sortedKeys]
        if let data = try? enc.encode(memos) {
            try? data.write(to: file, options: .atomic)
        }
    }
}
