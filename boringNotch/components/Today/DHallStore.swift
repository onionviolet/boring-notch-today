import Foundation
import Combine

@MainActor
final class DHallStore: ObservableObject {
    static let shared = DHallStore()
    static let horizon = 7
    static let historyDays = 60
    /// Sightings outlive the menu cache so a break doesn't make every wanted dish look new (tiers doc R4).
    static let ledgerDays = 365
    static let todayInterval: TimeInterval = 1800
    static let futureInterval: TimeInterval = 6 * 3600
    static let retryInterval: TimeInterval = 300
    private static let favoritesKey = "dhall.favorites"
    private static let keywordsKey = "dhall.keywords"
    /// Seeded from the Oct 27-Nov 2 menus and the September food log; carne asada and roast beef rarely say "steak".
    static let defaultKeywords = ["steak", "cheesesteak", "carne asada", "barbacoa", "bulgogi", "roast beef", "roasted beef", "beef roast",
                                  "beef tips", "prime rib", "short rib", "brisket", "pork belly", "salmon", "shrimp", "crab", "lobster",
                                  "scallop", "lamb", "wings", "carving"]
    static let source = URL(string: "https://netnutrition.cbord.com/nn-prod/WLU")!
    @Published private(set) var menus: [DHallMenu] = [] {
        didSet {
            // A new checkedAt alone cannot change food ranking.
            if !oldValue.elementsEqual(menus, by: { $0.date == $1.date && $0.meals == $1.meals }) {
                let next = Self.staples(in: menus)
                if staples != next { staples = next; scores = [:] }
                rememberSightings(); familyDays = [:]; rarities = [:]
            }
        }
    }
    /// Lowercased names that show up at most saved meals, e.g. Grilled Chicken Breast.
    private(set) var staples: Set<String> = []
    @Published private(set) var refreshing = false
    @Published private(set) var notice: String?
    /// Lowercased item names the user starred.
    @Published private(set) var favorites: Set<String> = Set(UserDefaults.standard.stringArray(forKey: DHallStore.favoritesKey) ?? []) { didSet { scores = [:]; rarities = [:] } }
    /// Lowercased words that mark an item as key wherever it appears, e.g. "steak" for "Grilled Flank Steak".
    @Published private(set) var keywords: [String] = UserDefaults.standard.stringArray(forKey: DHallStore.keywordsKey) ?? DHallStore.defaultKeywords { didSet { scores = [:]; rarities = [:]; familyDays = [:] } }
    /// Where each dish was seen, for rarity tiers: the saved menus over the sightings ledger.
    private(set) var sightings = DHallSightings()
    /// Days any dish matching a watched word was seen, by word.
    private var familyDays: [String: [Int]] = [:]
    /// Rarity by day, station and name; cleared with `scores`.
    private var rarities: [String: DHallRarity] = [:]
    /// Scores by station and name; the view asks for thousands per redraw, and each one was a regex pass.
    private var scores: [String: Int] = [:]
    private var lastAttempt = Date.distantPast
    private var lastFutureFetch = Date.distantPast
    private let cache: URL
    /// Next to the menu cache, e.g. menu-sightings.json.
    private var ledger: URL {
        cache.deletingLastPathComponent().appendingPathComponent(cache.deletingPathExtension().lastPathComponent + "-sightings.json")
    }

    init(cache: URL = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        .appendingPathComponent("boring.notch/DHall/menu.json")) {
        self.cache = cache
        if let data = try? Data(contentsOf: cache), data.count < 16_777_216 {
            let decoder = JSONDecoder()
            if let saved = try? decoder.decode([DHallMenu].self, from: data) { menus = Self.merged(saved, with: []) }
            else if let single = try? decoder.decode(DHallMenu.self, from: data) { menus = [single] }
        }
        // didSet doesn't run for assignments inside init.
        staples = Self.staples(in: menus)
        if let data = try? Data(contentsOf: ledger), data.count < 4_194_304,
           let saved = try? JSONDecoder().decode(DHallSightings.self, from: data) { sightings = saved }
        rememberSightings()
    }

    /// Lays the saved menus over the ledger, drops sightings older than `ledgerDays` and saves the result.
    private func rememberSightings() {
        let today = DHallSightings.dayNumber(DHallMenu.day()) ?? 0
        let next = sightings.overlaid(with: DHallSightings(menus: menus), from: today - Self.ledgerDays)
        guard next != sightings || !FileManager.default.fileExists(atPath: ledger.path) else { return }
        sightings = next
        try? FileManager.default.createDirectory(at: ledger.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? JSONEncoder().encode(next).write(to: ledger, options: .atomic)
    }

    static func key(_ name: String) -> String { name.lowercased() }
    func isFavorite(_ name: String) -> Bool { favorites.contains(Self.key(name)) }
    func toggleFavorite(_ name: String) {
        let key = Self.key(name)
        if favorites.contains(key) { favorites.remove(key) } else { favorites.insert(key) }
        UserDefaults.standard.set(favorites.sorted(), forKey: Self.favoritesKey)
    }
    func isWatched(_ word: String) -> Bool { keywords.contains(Self.key(word)) }
    func toggleKeyword(_ word: String) {
        let key = Self.key(word.trimmingCharacters(in: .whitespaces))
        guard !key.isEmpty else { return }
        if let index = keywords.firstIndex(of: key) { keywords.remove(at: index) } else { keywords.append(key) }
        UserDefaults.standard.set(keywords, forKey: Self.keywordsKey)
    }

    /// Keywords skip condiment-like stations, topping bars and bare sauces so "steak" doesn't flag A-1 Steak Sauce.
    static func matchesKeyword(_ item: DHallMenu.Item, _ keywords: [String]) -> Bool { !matchedKeywords(item, keywords).isEmpty }

    /// The watched words an item matches, after the condiment and sauce exclusions.
    static func matchedKeywords(_ item: DHallMenu.Item, _ keywords: [String]) -> [String] {
        let station = item.station.lowercased(), name = item.name.lowercased()
        if ["condiment", "topping", "dressing", "spread", "addition"].contains(where: station.contains) { return [] }
        if name.contains("topping bar") { return [] }
        let dish = name.contains(" with ") || name.contains("w/") || name.contains("&")
        if !dish, ["sauce", "seasoning", "dressing", "gravy", "marinade"].contains(where: name.hasSuffix) { return [] }
        return keywords.filter { containsWord(name, $0) }
    }

    /// Same as matching `\bword`, without compiling a regex per call.
    private static func containsWord(_ name: String, _ word: String) -> Bool {
        guard let first = word.first, first.isLetter || first.isNumber else {
            return name.range(of: "\\b" + NSRegularExpression.escapedPattern(for: word), options: .regularExpression) != nil
        }
        var from = name.startIndex
        while let hit = name.range(of: word, range: from..<name.endIndex) {
            if hit.lowerBound == name.startIndex { return true }
            let before = name[name.index(before: hit.lowerBound)]
            if !(before.isLetter || before.isNumber || before == "_") { return true }
            from = name.index(after: hit.lowerBound)
        }
        return false
    }
    func isKey(_ item: DHallMenu.Item) -> Bool { score(item) >= 2 }
    func isStaple(_ item: DHallMenu.Item) -> Bool { staples.contains(Self.key(item.name)) }

    /// Greatness: starred 3, watched word 2, staple -1. Ties keep posted order.
    func score(_ item: DHallMenu.Item) -> Int {
        let name = Self.key(item.name)
        let cacheKey = item.station + "\u{1}" + name
        if let known = scores[cacheKey] { return known }
        let result = favorites.contains(name) ? 3 : Self.matchesKeyword(item, keywords) ? 2 : staples.contains(name) ? -1 : 0
        scores[cacheKey] = result
        return result
    }
    func ranked(_ items: [DHallMenu.Item]) -> [DHallMenu.Item] {
        items.enumerated().sorted { a, b in
            let (sa, sb) = (score(a.element), score(b.element))
            return sa != sb ? sa > sb : a.offset < b.offset
        }.map(\.element)
    }

    /// Needs at least 6 saved meals so a short cache doesn't call everything a staple.
    static func staples(in menus: [DHallMenu]) -> Set<String> {
        let meals = menus.flatMap(\.meals)
        guard meals.count >= 6 else { return [] }
        var seen: [String: Int] = [:]
        for meal in meals { for name in Set(meal.items.map { key($0.name) }) { seen[name, default: 0] += 1 } }
        let threshold = Int((Double(meals.count) * 0.6).rounded(.up))
        return Set(seen.filter { $0.value >= threshold }.keys)
    }

    /// A food emoji for keyword items; nil for plain or starred-only items.
    static func emoji(_ item: DHallMenu.Item) -> String? {
        let name = item.name.lowercased()
        let table: [(String, [String])] = [
            ("🦐", ["shrimp"]), ("🦀", ["crab"]), ("🦞", ["lobster"]), ("🐟", ["salmon", "scallop"]),
            ("🍗", ["wings"]), ("🥓", ["pork belly"]), ("🍖", ["lamb", "short rib", "prime rib", "brisket"]),
            ("🥩", ["steak", "asada", "barbacoa", "bulgogi", "beef", "carving"]),
        ]
        return table.first { $0.1.contains(where: name.contains) }?.0
    }

    /// Self-serve lines (salad bar, drinks, condiments) fold behind one row; the hot line shows first.
    nonisolated static func isSelfServe(_ station: String) -> Bool {
        let name = station.lowercased()
        return ["salad", "fruit", "yogurt", "topping", "cereal", "fountain", "beverage", "condiment", "coffee",
                "milk", "spread", "allergen", "ice cream"].contains(where: name.contains)
    }
    /// Key items for a day, one entry per name, highest tier first, then best score, then meal order.
    func keyItems(_ menu: DHallMenu) -> [(meal: String, item: DHallMenu.Item)] {
        var seen: Set<String> = []
        let found = menu.meals.flatMap { meal in
            meal.items.filter { isKey($0) && seen.insert(Self.key($0.name)).inserted }.map { (meal: meal.name, item: $0) }
        }
        let rank = { (item: DHallMenu.Item) in (self.rarity(item, on: menu.date).tier?.rawValue ?? -1, self.score(item)) }
        return found.enumerated().sorted { a, b in
            let (ra, rb) = (rank(a.element.item), rank(b.element.item))
            return ra != rb ? ra > rb : a.offset < b.offset
        }.map(\.element)
    }

    /// The best tier among a day's key items, for the day picker glyph.
    func bestTier(_ menu: DHallMenu) -> DHallTier? {
        keyItems(menu).compactMap { rarity($0.item, on: menu.date).tier }.max()
    }

    /// The soonest prismatic dish after `day` in the saved lookahead, else the soonest epic one.
    /// Dishes also on `day` itself are skipped: a run already being served isn't news.
    func nextDrop(after day: String) -> (day: String, meal: String, item: DHallMenu.Item, tier: DHallTier)? {
        let today = Set((menu(for: day)?.meals ?? []).flatMap(\.items).map { DHallSightings.normalized($0.name) })
        var best: (day: String, meal: String, item: DHallMenu.Item, tier: DHallTier)?
        for menu in menus where menu.date > day {
            for key in keyItems(menu) where !today.contains(DHallSightings.normalized(key.item.name)) {
                guard let tier = rarity(key.item, on: menu.date).tier, tier >= .epic else { continue }
                if best == nil || tier > best!.tier { best = (menu.date, key.meal, key.item, tier) }
                if tier == .prismatic { return best }
            }
        }
        return best
    }

    /// Wanted hot-line dishes seen on or before `today`, judged at their latest sighting so the Dex matches the key strip.
    func dexFinds(today: String) -> [DHallDexEntry] {
        guard let now = DHallSightings.dayNumber(today) else { return [] }
        var found: [DHallDexEntry] = []
        for (name, sample) in sightings.samples where !Self.isSelfServe(sample.station) && score(sample) >= 2 {
            let seen = (sightings.dishes[name] ?? []).filter { $0 <= now }
            guard let first = seen.first, let last = seen.last,
                  let tier = rarity(sample, on: DHallSightings.date(last)).tier, tier > .key else { continue }
            found.append(DHallDexEntry(item: sample, tier: tier, first: first, last: last, runs: DHallSightings.runStarts(seen).count))
        }
        return found.sorted { ($0.tier, $0.last, $1.item.name) > ($1.tier, $1.last, $0.item.name) }
    }

    /// Watched words and starred dishes with any sighting, most recently served first.
    func trends(today: String) -> [DHallTrend] {
        guard let now = DHallSightings.dayNumber(today) else { return [] }
        let rows = keywords.map { ($0, days(forFamily: $0)) }
            + favorites.sorted().filter { !keywords.contains($0) }.map { ($0, sightings.dishes[DHallSightings.normalized($0)] ?? []) }
        return rows.filter { !$0.1.isEmpty }
            .map { Self.trend($0.0, days: $0.1, known: sightings.days, today: now) }
            .sorted { ($0.last ?? .min, $0.name) > ($1.last ?? .min, $1.name) }
    }

    static let trendWeeks = 8

    /// Days served in each of the last `trendWeeks` 7-day windows ending today, oldest first.
    /// A window with fewer than 3 saved days is nil (no data), so a break never reads as zero.
    static func trend(_ name: String, days: [Int], known: [Int], today: Int) -> DHallTrend {
        let weeks: [Int?] = (0..<trendWeeks).map { index in
            let end = today - 7 * (trendWeeks - 1 - index), window = (end - 6)...end
            guard known.filter(window.contains).count >= 3 else { return nil }
            return days.filter(window.contains).count
        }
        let past = days.filter { $0 <= today }
        return DHallTrend(name: name, weeks: weeks, last: past.last, next: days.first { $0 > today },
                          runs: DHallSightings.runStarts(past).count)
    }

    /// Rarity of an item as judged on `day`, using menus up to that day plus its week of lookahead.
    func rarity(_ item: DHallMenu.Item, on day: String) -> DHallRarity {
        let cacheKey = day + "\u{1}" + item.station + "\u{1}" + Self.key(item.name)
        if let known = rarities[cacheKey] { return known }
        guard let number = DHallSightings.dayNumber(day) else { return DHallRarity() }
        let result = Self.rarity(of: item, on: number, starred: isFavorite(item.name),
                                 words: Self.matchedKeywords(item, keywords), index: sightings) { [self] word in days(forFamily: word) }
        rarities[cacheKey] = result
        return result
    }

    private func days(forFamily word: String) -> [Int] {
        if let known = familyDays[word] { return known }
        var days: Set<Int> = []
        for (name, sample) in sightings.samples where !Self.matchedKeywords(sample, [word]).isEmpty {
            days.formUnion(sightings.dishes[name] ?? [])
        }
        let result = days.sorted()
        familyDays[word] = result
        return result
    }

    static let warmUpDays = 28
    static let regularShare = 0.15

    /// Tier rules (docs/Tiers-and-roadmap-2026-12-09.md §2). Only starred or watched items get a tier.
    /// `family` returns every day a dish matching the watched word was seen.
    static func rarity(of item: DHallMenu.Item, on day: Int, starred: Bool, words: [String],
                       index: DHallSightings, family: (String) -> [Int]) -> DHallRarity {
        let cutoff = day + DHallStore.horizon - 1
        let known = index.days.filter { $0 <= cutoff }.count
        let seen = (index.dishes[DHallSightings.normalized(item.name)] ?? []).filter { $0 <= cutoff }
        let starts = DHallSightings.runStarts(seen)
        let warm = index.days.filter { $0 <= day }.count >= warmUpDays
        let regular = known == 0 || Double(seen.count) >= Double(known) * regularShare
        var tier: DHallTier?
        if starred || !words.isEmpty {
            if !warm || regular { tier = .key }
            else if starts.count == 1 && seen.count <= 4 {
                let rareFamily = words.contains { DHallSightings.runStarts(family($0).filter { $0 <= cutoff }).count <= 2 }
                tier = starred || rareFamily ? .prismatic : .epic
            } else { tier = .rare }
        }
        let days = Set(seen)
        let lastCall = tier != nil && days.contains(day) && days.contains(day - 1)
            && index.days.contains(day + 1) && !days.contains(day + 1)
        var note: String?
        if warm && !regular && days.contains(day) {
            let current = starts.last { $0 <= day } ?? day
            let earlier = starts.filter { $0 < current }
            if starts.count == 1 { note = "First time on record" }
            else {
                let gap = zip(starts, starts.dropFirst()).map { $1 - $0 }.min() ?? 0
                let every = gap >= 10 ? "Every ~\(Int((Double(gap) / 7).rounded())) weeks" : "Every ~\(gap) days"
                note = earlier.last.map { every + " · last " + DHallSightings.label($0) } ?? every
            }
        }
        return DHallRarity(tier: tier, lastCall: lastCall, note: note)
    }

    /// Newer menus replace same-date ones; older days are kept as history and trimmed after `historyDays`.
    static func merged(_ old: [DHallMenu], with new: [DHallMenu]) -> [DHallMenu] {
        var byDay: [String: DHallMenu] = [:]
        for menu in old + new { byDay[menu.date] = menu }
        let cutoff = DHallMenu.shifted(DHallMenu.day(), by: -historyDays) ?? ""
        return byDay.values.filter { $0.date >= cutoff }.sorted { $0.date < $1.date }
    }

    func menu(for day: String) -> DHallMenu? { menus.first { $0.date == day } }

    func refreshIfNeeded() async {
        let now = Date()
        guard now.timeIntervalSince(lastAttempt) > Self.retryInterval else { return }
        let today = menu(for: DHallMenu.day())
        let todayDue = today == nil || now.timeIntervalSince(today?.checkedAt ?? .distantPast) > Self.todayInterval
        let futureDue = now.timeIntervalSince(lastFutureFetch) > Self.futureInterval
        if todayDue || futureDue { await refresh(includeFuture: futureDue) }
    }

    /// `includeFuture` fetches the coming week; routine refreshes only re-read today.
    func refresh(includeFuture: Bool = true) async {
        guard !refreshing else { return }
        refreshing = true
        lastAttempt = Date()
        defer { refreshing = false }
        let day = DHallMenu.day()
        do {
            let days = DHallMenu.upcomingDays(from: day, count: includeFuture ? DHallStore.horizon : 1)
            // Each day is shown as soon as it arrives, so today's menu doesn't wait on the coming week.
            let store = self
            let fetched = try await Task.detached(priority: .utility) {
                try DHallClient.fetch(days: days) { menu in
                    Task { @MainActor in store.show(menu, requestedOn: day) }
                }
            }.value
            // Don't publish a yesterday snapshot as today's menu across midnight.
            guard day == DHallMenu.day() else { throw MenuError.dayChanged }
            if includeFuture { lastFutureFetch = Date() }
            let updated = Self.merged(menus, with: fetched)
            apply(updated)
            notice = nil
            do {
                let destination = cache
                try await Task.detached(priority: .utility) {
                    try FileManager.default.createDirectory(at: destination.deletingLastPathComponent(), withIntermediateDirectories: true)
                    try JSONEncoder().encode(updated).write(to: destination, options: .atomic)
                }.value
            } catch { notice = "Menu loaded; couldn't save an offline copy." }
        } catch {
            notice = (error as? MenuError)?.description ?? "Couldn't refresh: \(error.localizedDescription)"
        }
    }

    private func show(_ menu: DHallMenu, requestedOn day: String) {
        guard day == DHallMenu.day() else { return }
        apply(Self.merged(menus, with: [menu]))
        notice = nil
    }

    func apply(_ updated: [DHallMenu]) {
        if menus != updated { menus = updated }
    }

    fileprivate enum MenuError: Error {
        case notPosted, changed, dayChanged
        var description: String {
            switch self {
            case .notPosted: return "No menu posted for today yet. Try NetNutrition."
            case .changed: return "The menu source couldn't be read. Try NetNutrition."
            case .dayChanged: return "The date changed while loading. Refresh for today's menu."
            }
        }
    }
}

// CFNetwork loses the connection to this source on the development Mac; the
// system curl route matches the working public collector. No shell is involved.
private enum DHallClient {
    /// Today's menu is required; later days are best effort and skipped when unposted or unreadable.
    static func fetch(days: [String], onDay: @escaping @Sendable (DHallMenu) -> Void = { _ in }) throws -> [DHallMenu] {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("boring-dhall-" + UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false,
                                                attributes: [.posixPermissions: 0o700])
        defer { try? FileManager.default.removeItem(at: directory) }
        let cookies = directory.appendingPathComponent("cookies")
        FileManager.default.createFile(atPath: cookies.path, contents: Data(), attributes: [.posixPermissions: 0o600])
        _ = try request(path: "", cookies: cookies)
        let list = try panel(path: "/Unit/SelectUnitFromUnitsList", body: "unitOid=7", id: "menuPanel", cookies: cookies)
        var result: [DHallMenu] = []
        for (index, day) in days.enumerated() {
            do {
                let references = DHallParser.menus(list, day: day)
                guard !references.isEmpty else { throw DHallStore.MenuError.notPosted }
                let meals = try references.map { reference in
                    let html = try panel(path: "/Menu/SelectMenu", body: "menuOid=\(reference.id)", id: "itemPanel", cookies: cookies)
                    let items = DHallParser.items(html)
                    guard !items.isEmpty else { throw DHallStore.MenuError.changed }
                    return DHallMenu.Meal(id: reference.id, name: reference.name, items: items)
                }
                let menu = DHallMenu(date: day, checkedAt: Date(), meals: meals)
                result.append(menu)
                onDay(menu)
            } catch where index > 0 {
                continue
            }
        }
        return result
    }

    static func request(path: String, body: String? = nil, cookies: URL) throws -> Data {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/curl")
        var arguments = ["--silent", "--show-error", "--fail", "--location", "--max-redirs", "5",
                         "--max-time", "20", "--max-filesize", "2097152", "--proto", "=https", "--proto-redir", "=https",
                         "--cookie", cookies.path, "--cookie-jar", cookies.path]
        if let body { arguments += ["--data", body] }
        arguments.append("https://netnutrition.cbord.com/nn-prod/WLU" + path)
        process.arguments = arguments
        let output = Pipe()
        process.standardOutput = output
        process.standardError = FileHandle.nullDevice
        try process.run()
        let data = output.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        guard process.terminationStatus == 0, data.count < 2_097_152 else { throw DHallStore.MenuError.changed }
        return data
    }

    static func panel(path: String, body: String, id: String, cookies: URL) throws -> String {
        let data = try request(path: path, body: body, cookies: cookies)
        guard let object = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let panels = object["panels"] as? [[String: Any]],
              let panel = panels.first(where: { $0["id"] as? String == id }),
              let html = panel["html"] as? String else { throw DHallStore.MenuError.changed }
        return html
    }
}

/// Rarity tiers for starred and watched items, lowest to highest.
enum DHallTier: Int, Comparable, Sendable {
    case key, rare, epic, prismatic
    static func < (a: DHallTier, b: DHallTier) -> Bool { a.rawValue < b.rawValue }
    var label: String {
        switch self {
        case .key: return "Key"
        case .rare: return "Rare: in the two-week rotation"
        case .epic: return "Epic: a new dish of a common kind"
        case .prismatic: return "Prismatic: rare and wanted"
        }
    }
}

struct DHallDexEntry: Equatable, Sendable {
    var item: DHallMenu.Item
    var tier: DHallTier
    var first: Int
    var last: Int
    var runs: Int
}

struct DHallTrend: Equatable, Sendable {
    var name: String
    var weeks: [Int?]
    var last: Int?
    var next: Int?
    var runs: Int
}

/// A meal outside breakfast, brunch, lunch and dinner, e.g. Midnight Breakfast in exam week.
struct DHallEvent: Codable, Equatable, Sendable {
    var day: Int
    var meal: String
    /// Hot-line dish names, in posted order.
    var dishes: [String]

    static func isEvent(_ meal: String) -> Bool { !["breakfast", "brunch", "lunch", "dinner"].contains(meal.lowercased()) }
}

struct DHallRarity: Equatable, Sendable {
    var tier: DHallTier?
    /// On today and yesterday, gone from the saved menu tomorrow.
    var lastCall = false
    /// Cadence or first sighting, for the tooltip.
    var note: String?
}

/// Saved days and the days each normalized dish name appeared, as day numbers.
struct DHallSightings: Codable, Equatable, Sendable {
    var days: [Int] = []
    var dishes: [String: [Int]] = [:]
    /// One item per normalized name, for watched-word matching.
    var samples: [String: DHallMenu.Item] = [:]
    /// Kept in the ledger because meal names leave with the 60-day menu cache.
    var events: [DHallEvent] = []

    private enum CodingKeys: String, CodingKey { case days, dishes, samples, events }
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        days = try container.decode([Int].self, forKey: .days)
        dishes = try container.decode([String: [Int]].self, forKey: .dishes)
        samples = try container.decode([String: DHallMenu.Item].self, forKey: .samples)
        events = try container.decodeIfPresent([DHallEvent].self, forKey: .events) ?? []   // ledgers from before events
    }

    init() {}
    init(menus: [DHallMenu]) {
        var dishes: [String: Set<Int>] = [:]
        for menu in menus {
            guard let day = Self.dayNumber(menu.date) else { continue }
            days.append(day)
            for meal in menu.meals where DHallEvent.isEvent(meal.name) {
                var names: [String] = []
                for item in meal.items where !DHallStore.isSelfServe(item.station) && !names.contains(item.name) { names.append(item.name) }
                events.append(DHallEvent(day: day, meal: meal.name, dishes: names))
            }
            for meal in menu.meals {
                for item in meal.items {
                    let name = Self.normalized(item.name)
                    dishes[name, default: []].insert(day)
                    if samples[name] == nil { samples[name] = item }
                }
            }
        }
        days = Array(Set(days)).sorted()
        self.dishes = dishes.mapValues { $0.sorted() }
    }

    /// `fresh` wins on the days it covers, so a re-fetched day can drop a dish; other days come from `self` if on or after `cutoff`.
    func overlaid(with fresh: DHallSightings, from cutoff: Int) -> DHallSightings {
        let covered = Set(fresh.days)
        var result = DHallSightings()
        result.days = Array(Set(days.filter { $0 >= cutoff && !covered.contains($0) } + fresh.days)).sorted()
        for (name, seen) in dishes {
            let kept = seen.filter { $0 >= cutoff && !covered.contains($0) }
            if !kept.isEmpty { result.dishes[name] = kept; result.samples[name] = samples[name] }
        }
        for (name, seen) in fresh.dishes {
            result.dishes[name] = Array(Set((result.dishes[name] ?? []) + seen)).sorted()
            result.samples[name] = fresh.samples[name] ?? result.samples[name]
        }
        result.events = (events.filter { $0.day >= cutoff && !covered.contains($0.day) } + fresh.events).sorted { ($0.day, $0.meal) < ($1.day, $1.meal) }
        return result
    }

    /// Grouping key: lowercase, "w/" as "with", punctuation dropped. Separate from `DHallStore.key`, which stars use.
    static func normalized(_ name: String) -> String {
        let lowered = name.lowercased().replacingOccurrences(of: "w/", with: "with ")
        let kept = lowered.unicodeScalars.map { CharacterSet.alphanumerics.contains($0) || $0 == "&" ? Character($0) : " " }
        return String(kept).split(separator: " ").joined(separator: " ")
    }

    /// A run is a stretch of appearances with gaps of at most 3 days, e.g. a three-day Global Kitchen theme.
    static func runStarts(_ days: [Int]) -> [Int] {
        var starts: [Int] = [], previous: Int?
        for day in days.sorted() {
            if previous.map({ day - $0 > 3 }) ?? true { starts.append(day) }
            previous = day
        }
        return starts
    }

    private static let utc: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return calendar
    }()
    private static let labeler: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(identifier: "UTC")
        formatter.dateFormat = "MMM d"
        return formatter
    }()

    /// Days since 1970 for a yyyy-MM-dd menu date.
    static func dayNumber(_ day: String) -> Int? {
        let parts = day.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3, let date = utc.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2])) else { return nil }
        return Int((date.timeIntervalSince1970 / 86400).rounded())
    }

    /// yyyy-MM-dd for a day number, the inverse of `dayNumber`.
    static func date(_ day: Int) -> String {
        let parts = utc.dateComponents([.year, .month, .day], from: Date(timeIntervalSince1970: Double(day) * 86400))
        return String(format: "%04d-%02d-%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
    }

    static func label(_ day: Int) -> String { labeler.string(from: Date(timeIntervalSince1970: Double(day) * 86400)) }
}
