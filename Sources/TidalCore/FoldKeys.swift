import Foundation

/// Names for the groups that can be closed with their arrow, as remembered between launches.
public enum FoldKeys {
    /// A day's group on a page, e.g. "upcoming.2027-01-05".
    public static func day(_ page: String, _ date: Date, calendar: Calendar = .current) -> String {
        "\(page).\(stamp(date, calendar))"
    }

    /// Drops the upcoming days that have passed; everything else is kept.
    public static func pruned(_ keys: Set<String>, today: Date, calendar: Calendar = .current) -> Set<String> {
        let prefix = "upcoming.", now = stamp(today, calendar)
        return keys.filter { key in
            guard key.hasPrefix(prefix) else { return true }
            let rest = key.dropFirst(prefix.count)
            guard rest.first?.isNumber == true else { return true }
            return String(rest) >= now
        }
    }

    private static func stamp(_ date: Date, _ calendar: Calendar) -> String {
        let c = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }
}
