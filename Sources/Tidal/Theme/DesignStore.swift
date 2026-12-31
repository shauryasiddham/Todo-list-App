import Foundation
import Observation
import SwiftUI
import TidalCore

/// A setup saved under a name.
struct SavedStyle: Codable, Identifiable, Equatable {
    var id = UUID()
    var name: String
    var prefs: DesignPrefs
}

/// The three complete starting points.
enum DesignStart: String, CaseIterable, Identifiable {
    case open, panels, bold

    var id: String { rawValue }
    var title: String { rawValue.capitalized }
    var summary: String {
        switch self {
        case .open: "Just cards on a page."
        case .panels: "Clear, divided sections."
        case .bold: "Stronger colour and edges."
        }
    }
    var prefs: DesignPrefs {
        switch self {
        case .open: .open
        case .panels: .panels
        case .bold: .bold
        }
    }
}

/// Holds the current design and the ones you've saved.
@MainActor
@Observable
final class DesignStore {
    var prefs: DesignPrefs { didSet { save() } }
    private(set) var styles: [SavedStyle] { didSet { save() } }
    /// What was on screen before a whole setup was swapped in.
    private(set) var previous: DesignPrefs?

    private static let prefsKey = "designPrefs", stylesKey = "designStyles"

    init() {
        func load<T: Decodable>(_ key: String) -> T? {
            UserDefaults.standard.data(forKey: key).flatMap { try? JSONDecoder().decode(T.self, from: $0) }
        }
        prefs = Snapshot.isRequested ? .standard : (load(Self.prefsKey) ?? .standard)
        styles = Snapshot.isRequested ? [] : (load(Self.stylesKey) ?? [])
    }

    var start: DesignStart? { DesignStart.allCases.first { $0.prefs == prefs } }

    func apply(_ new: DesignPrefs) {
        guard new != prefs else { return }
        previous = prefs
        withAnimation(.easeInOut(duration: 0.3)) { prefs = new }
    }

    func undo() {
        guard let old = previous else { return }
        previous = nil
        withAnimation(.easeInOut(duration: 0.3)) { prefs = old }
    }

    /// Saving under an existing name replaces that style.
    func saveStyle(named name: String) {
        if let i = styles.firstIndex(where: { $0.name.caseInsensitiveCompare(name) == .orderedSame }) {
            styles[i].prefs = prefs
        } else {
            styles.append(SavedStyle(name: name, prefs: prefs))
        }
    }

    func deleteStyle(_ style: SavedStyle) { styles.removeAll { $0.id == style.id } }

    private func save() {
        guard !Snapshot.isRequested else { return }
        if let data = try? JSONEncoder().encode(prefs) { UserDefaults.standard.set(data, forKey: Self.prefsKey) }
        if let data = try? JSONEncoder().encode(styles) { UserDefaults.standard.set(data, forKey: Self.stylesKey) }
    }
}
