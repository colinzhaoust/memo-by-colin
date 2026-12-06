import SwiftUI

enum ListTab: Hashable { case active, archived, trash }

// The "所有便利贴" window: every note, the archive, and recently deleted notes.
struct MemoListView: View {
    @EnvironmentObject var store: MemoStore
    @StateObject private var tab = Box(ListTab.active)
    @StateObject private var query = Box("")

    private func inTab(_ m: Memo, _ t: ListTab) -> Bool {
        switch t {
        case .active: !m.isDeleted && !m.archived
        case .archived: !m.isDeleted && m.archived
        case .trash: m.isDeleted
        }
    }

    private var filtered: [Memo] {
        store.memos
            .filter { inTab($0, tab.value) }
            .filter { query.value.isEmpty || $0.text.localizedCaseInsensitiveContains(query.value) }
            .sorted { a, b in
                if tab.value == .trash { return (a.deletedAt ?? .distantPast) > (b.deletedAt ?? .distantPast) }
                if a.pinned != b.pinned { return a.pinned }
                return a.updated > b.updated
            }
    }

    private func count(_ t: ListTab) -> Int { store.memos.filter { inTab($0, t) }.count }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                Picker("", selection: $tab.value) {
                    Text(T("便利贴", "Notes") + " \(count(.active))").tag(ListTab.active)
                    Text(T("已归档", "Archived") + " \(count(.archived))").tag(ListTab.archived)
                    Text(T("最近删除", "Recently Deleted") + " \(count(.trash))").tag(ListTab.trash)
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .fixedSize()
                Spacer()
                TextField(T("搜索", "Search"), text: $query.value)
                    .textFieldStyle(.roundedBorder)
                    .frame(maxWidth: 170)
                Button {
                    WindowManager.shared.newMemo()
                } label: {
                    Image(systemName: "plus")
                }
                .help(T("新便利贴（⌘N）", "New note (⌘N)"))
            }
            .padding(12)
            Divider()
            if filtered.isEmpty {
                Text(emptyText)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                List {
                    ForEach(filtered) { m in
                        MemoRow(memo: m)
                            .contentShape(Rectangle())
                            .onTapGesture(count: 2) { if !m.isDeleted { WindowManager.shared.open(m.id) } }
                            .contextMenu { rowMenu(m) }
                    }
                }
                .listStyle(.inset)
            }
            if tab.value == .trash {
                Divider()
                HStack {
                    Text(T("删除的便利贴会保留 30 天，之后自动永久删除。", "Deleted notes are kept for 30 days, then removed for good."))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Spacer()
                    Button(T("清空", "Empty")) {
                        WindowManager.shared.confirmDeleteForever(store.memos.filter(\.isDeleted).map(\.id))
                    }
                    .disabled(count(.trash) == 0)
                }
                .padding(10)
            }
        }
    }

    private var emptyText: String {
        if !query.value.isEmpty { return T("没有找到", "Nothing found") }
        switch tab.value {
        case .active: return T("还没有便利贴", "No notes yet")
        case .archived: return T("没有归档的便利贴", "No archived notes")
        case .trash: return T("最近没有删除的便利贴", "Nothing deleted recently")
        }
    }

    @ViewBuilder
    private func rowMenu(_ m: Memo) -> some View {
        if m.isDeleted {
            Button(T("恢复", "Restore")) { WindowManager.shared.restoreFromTrash(m.id) }
            Button(T("永久删除…", "Delete Forever…"), role: .destructive) { WindowManager.shared.confirmDeleteForever([m.id]) }
        } else {
            if m.archived {
                Button(T("恢复并打开", "Restore and Open")) { WindowManager.shared.unarchive(m.id) }
            } else {
                Button(T("打开", "Open")) { WindowManager.shared.open(m.id) }
                Button(T("归档", "Archive")) { WindowManager.shared.archive(m.id) }
            }
            Divider()
            Button(T("删除", "Delete"), role: .destructive) { WindowManager.shared.moveToTrash(m.id) }
        }
    }
}

struct MemoRow: View {
    let memo: Memo

    var body: some View {
        HStack(spacing: 10) {
            RoundedRectangle(cornerRadius: 5, style: .continuous)
                .fill(memo.color.paper)
                .overlay(RoundedRectangle(cornerRadius: 5, style: .continuous).stroke(.black.opacity(0.12)))
                .frame(width: 26, height: 26)
            VStack(alignment: .leading, spacing: 2) {
                Text(memo.title).lineLimit(1)
                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            Spacer()
            HStack(spacing: 6) {
                if memo.pinned { Image(systemName: "pin.fill") }
                if memo.locked { Image(systemName: "lock.fill") }
                if !memo.attachments.isEmpty {
                    Label("\(memo.attachments.count)", systemImage: "paperclip").labelStyle(.titleAndIcon)
                }
                if memo.isOpen && !memo.archived && !memo.isDeleted {
                    Text(T("桌面上", "On desktop")).font(.caption2).padding(.horizontal, 5).padding(.vertical, 1)
                        .background(.quaternary, in: Capsule())
                }
            }
            .font(.caption)
            .foregroundStyle(.secondary)
            Group {
                if memo.isDeleted {
                    Button(T("恢复", "Restore")) { WindowManager.shared.restoreFromTrash(memo.id) }
                } else if memo.archived {
                    Button(T("恢复", "Restore")) { WindowManager.shared.unarchive(memo.id) }
                } else {
                    Button(T("打开", "Open")) { WindowManager.shared.open(memo.id) }
                }
            }
            .buttonStyle(.borderless)
            .font(.system(size: 12, weight: .medium))
        }
        .padding(.vertical, 3)
    }

    private var subtitle: String {
        if let d = memo.deletedAt {
            let left = max(0, 30 - Int(Date().timeIntervalSince(d) / 86400))
            let when = d.formatted(date: .abbreviated, time: .shortened)
            return T("删除于 \(when) · 还剩 \(left) 天", "Deleted \(when) · \(left) days left")
        }
        return memo.snippet.isEmpty ? memo.updated.formatted(date: .abbreviated, time: .shortened) : memo.snippet
    }
}
