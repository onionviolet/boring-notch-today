import Foundation
import Combine

@main
struct DHallMenuTests {
    @MainActor static func main() async throws {
        let list = """
        <header class='card-title'>Thursday, October 8, 2026</header>
        <a onclick='NetNutrition.UI.menuListSelectMenu(42);'>Lunch</a>
        <header class='card-title'>Friday, October 9, 2026</header>
        <a onclick='NetNutrition.UI.menuListSelectMenu(43);'>Dinner</a>
        """
        let refs = DHallParser.menus(list, day: "2026-10-08")
        precondition(refs.count == 1 && refs[0].id == 42 && refs[0].name == "Lunch")
        precondition(DHallParser.menus(list, day: "2026-10-10").isEmpty)
        precondition(DHallParser.menus("Login required", day: "2026-10-08").isEmpty)
        let html = """
        <tr class='cbo_nn_itemGroupRow'><td>Pizza &amp; Pasta</td></tr>
        <tr class='cbo_nn_itemPrimaryRow'><td>Checkbox text</td><td><a onclick='NetNutrition.UI.getItemNutritionLabelOnClick(event,-322);'>Chef&#39;s Pasta</a></td><td>1 cup</td></tr>
        <tr class='cbo_nn_itemAlternateRow'><td></td><td>Unrecognized item</td><td></td></tr>
        """
        let items = DHallParser.items(html)
        precondition(items.count == 1 && items[0].id == -322)
        precondition(items[0].station == "Pizza & Pasta" && items[0].name == "Chef's Pasta" && items[0].serving == "1 cup")
        precondition(DHallParser.text("Cr&#xE8;me &amp; <b>rice</b>") == "Crème & rice")
        let midnight = ISO8601DateFormatter().date(from: "2026-10-09T03:59:00Z")!
        precondition(DHallMenu.day(midnight) == "2026-10-08")
        precondition(DHallMenu.day(midnight.addingTimeInterval(60)) == "2026-10-09")
        let snapshot = DHallMenu(date: "2026-10-08", checkedAt: midnight, meals: [.init(id: 42, name: "Lunch", items: items)])
        let decoded = try JSONDecoder().decode(DHallMenu.self, from: JSONEncoder().encode(snapshot))
        precondition(decoded.meals[0].items[0].name == "Chef's Pasta")
        func item(_ name: String, _ station: String = "Lex Grill") -> DHallMenu.Item { .init(id: 1, station: station, name: name, serving: "") }
        let words = ["steak", "short rib"]
        precondition(DHallStore.matchesKeyword(item("Grilled Flank Steak"), words))
        precondition(DHallStore.matchesKeyword(item("Braised Short Ribs"), words))
        precondition(DHallStore.matchesKeyword(item("Steak Fajitas with Chimichurri Sauce"), words))
        precondition(DHallStore.matchesKeyword(item("Philly Steak & Cheese"), words))
        precondition(!DHallStore.matchesKeyword(item("A-1 Steak Sauce", "Condiments"), words))
        precondition(!DHallStore.matchesKeyword(item("A-1 Steak Sauce"), words))
        precondition(!DHallStore.matchesKeyword(item("Steak Strips", "Daily Dish Toppings"), words))
        precondition(!DHallStore.matchesKeyword(item("Caribbean Rice"), ["rib"]))
        // Real Oct 27-Nov 2 Marketplace names against the shipped defaults.
        let defaults = DHallStore.defaultKeywords
        for hit in ["Santa Maria Steak", "Philly Cheesesteak", "Carne Asada", "Roasted Beef", "Tuscan Beef Roast",
                    "Beef Barbacoa", "Popcorn Shrimp", "Shrimp & Andouille Sausage Gravy", "Citrus Marinated Flank Steak"] {
            precondition(DHallStore.matchesKeyword(item(hit), defaults), hit)
        }
        for miss in ["Burger & Steak Sandwich Topping Bar", "Beef Gravy", "Taco-Seasoned Ground Beef", "Grilled Chicken Breast"] {
            precondition(!DHallStore.matchesKeyword(item(miss), defaults), miss)
        }
        precondition(!DHallStore.matchesKeyword(item("A-1 Steak Sauce", "Condiments"), defaults))
        let chicken = item("Grilled Chicken Breast"), special = item("Santa Maria Steak")
        let week = (0..<3).map { day in
            DHallMenu(date: DHallMenu.shifted("2026-10-27", by: day)!, checkedAt: midnight, meals: [
                .init(id: 1, name: "Lunch", items: [chicken]), .init(id: 2, name: "Dinner", items: day == 2 ? [chicken, special] : [chicken])])
        }
        precondition(DHallStore.staples(in: week) == ["grilled chicken breast"])
        precondition(DHallStore.staples(in: Array(week.prefix(2))).isEmpty)
        precondition(DHallStore.isSelfServe("Salad Bar - Dressings") && !DHallStore.isSelfServe("Lex Grill") && !DHallStore.isSelfServe("Deli - Cheese & Proteins"))
        precondition(DHallStore.emoji(special) == "🥩" && DHallStore.emoji(item("Popcorn Shrimp")) == "🦐")
        let today = DHallMenu.day()
        let old = DHallMenu(date: DHallMenu.shifted(today, by: -61)!, checkedAt: midnight, meals: [])
        let kept = DHallMenu(date: DHallMenu.shifted(today, by: -3)!, checkedAt: midnight, meals: [])
        let fresh = DHallMenu(date: kept.date, checkedAt: midnight.addingTimeInterval(1), meals: [])
        let merged = DHallStore.merged([old, kept], with: [fresh])
        precondition(merged.count == 1 && merged[0].checkedAt == fresh.checkedAt)
        let fixture = FileManager.default.temporaryDirectory.appendingPathComponent("dhall-" + UUID().uuidString)
        let store = DHallStore(cache: fixture)
        let staple = item("Fixture food " + UUID().uuidString)
        let history = (0..<3).map { day in
            DHallMenu(date: DHallMenu.shifted(today, by: -day)!, checkedAt: midnight,
                      meals: [.init(id: 1, name: "Lunch", items: [staple]), .init(id: 2, name: "Dinner", items: [staple])])
        }
        store.apply(history)
        precondition(store.score(staple) == -1)
        var publications = 0
        let subscription = store.objectWillChange.sink { publications += 1 }
        store.apply(history)
        precondition(publications == 0)
        var rechecked = history
        rechecked[0].checkedAt += 60
        store.apply(rechecked)
        precondition(publications == 1 && store.score(staple) == -1)
        store.apply(Array(history.prefix(2))) // below six meals: invalidate the cached staple score
        precondition(store.staples.isEmpty && store.score(staple) == 0)
        withExtendedLifetime(subscription) {}
        // Rarity tiers (docs/Tiers-and-roadmap-2026-12-09.md), shaped like the Oct 27-Dec 11 history.
        precondition(DHallSightings.normalized("Baked Salmon w/Tomatoes & Olives") == "baked salmon with tomatoes & olives")
        precondition(DHallSightings.runStarts([1, 2, 3, 10, 13, 17, 30]) == [1, 10, 17, 30])
        precondition(DHallSightings.dayNumber("2026-12-03").map(DHallSightings.label) == "Dec 3")
        func tierHistory(days: Int) -> [DHallMenu] {
            (1...days).map { day in
                var dishes = ["Hamburger"]
                if [2, 16, 30].contains(day) { dishes.append("Popcorn Shrimp") }   // two-week rotation (F8)
                if [5, 12, 19].contains(day) { dishes.append("Baked Salmon") }      // salmon is common here (F11)
                if (28...30).contains(day) { dishes.append("Beef Bulgogi") }        // a three-day Global Kitchen run (F10)
                if day == 30 { dishes += ["Prime Rib", "Grilled Salmon", "Chicken Katsu"] }
                return DHallMenu(date: DHallMenu.shifted("2026-10-01", by: day - 1)!, checkedAt: midnight, meals: [
                    .init(id: day, name: "Dinner", items: dishes.map { item($0) })])
            }
        }
        func rarity(_ name: String, day: Int = 30, history: [DHallMenu], starred: Bool = false) -> DHallRarity {
            let index = DHallSightings(menus: history)
            let judged = DHallSightings.dayNumber(DHallMenu.shifted("2026-10-01", by: day - 1)!)!
            let family = { (word: String) in
                index.samples.filter { DHallStore.matchesKeyword($0.value, [word]) }.flatMap { index.dishes[$0.key] ?? [] }.sorted()
            }
            return DHallStore.rarity(of: item(name), on: judged, starred: starred,
                                     words: DHallStore.matchedKeywords(item(name), defaults), index: index, family: family)
        }
        let warm = tierHistory(days: 31)
        precondition(rarity("Prime Rib", history: warm).tier == .prismatic)
        precondition(rarity("Prime Rib", history: warm).note == "First time on record")
        precondition(rarity("Grilled Salmon", history: warm).tier == .epic)
        precondition(rarity("Popcorn Shrimp", history: warm).tier == .rare)
        precondition(rarity("Popcorn Shrimp", history: warm).note == "Every ~2 weeks · last Oct 16")
        precondition(rarity("Chicken Katsu", history: warm, starred: true).tier == .prismatic)
        precondition(rarity("Chicken Katsu", history: warm).tier == nil)                          // not wanted: no tier
        precondition(rarity("Hamburger", history: warm, starred: true).tier == .key)              // daily dish (F12)
        precondition(rarity("Beef Bulgogi", history: warm).lastCall)
        precondition(!rarity("Beef Bulgogi", day: 29, history: warm).lastCall)
        precondition(rarity("Prime Rib", history: tierHistory(days: 30)).tier == .prismatic)   // day 30 is the 30th saved day
        let dropStore = DHallStore(cache: FileManager.default.temporaryDirectory.appendingPathComponent("dhall-" + UUID().uuidString))
        dropStore.apply(warm)
        let drop = dropStore.nextDrop(after: "2026-10-29")
        precondition(drop?.day == "2026-10-30" && drop?.item.name == "Prime Rib" && drop?.tier == .prismatic)  // beats the epic salmon; Bulgogi is already on
        precondition(dropStore.nextDrop(after: "2026-10-30") == nil)
        // Sightings ledger (R4): a day the menu cache trimmed stays known; a re-fetched day can drop a dish.
        let ledgerCache = FileManager.default.temporaryDirectory.appendingPathComponent("dhall-" + UUID().uuidString + "/menu.json")
        let ledgerStore = DHallStore(cache: ledgerCache)
        ledgerStore.apply(warm)
        var refetched = Array(warm.suffix(5))
        refetched[3].meals[0].items.removeAll { $0.name == "Chicken Katsu" }
        ledgerStore.apply(refetched)
        precondition(ledgerStore.sightings.days.count == 31)
        precondition(ledgerStore.rarity(item("Prime Rib"), on: refetched[3].date).tier == .prismatic)    // still warm from the ledger
        precondition(ledgerStore.sightings.dishes["chicken katsu"] == nil)
        let reopened = DHallStore(cache: ledgerCache)                                                     // no menu cache written
        precondition(reopened.menus.isEmpty && reopened.sightings == ledgerStore.sightings)
        let saved = DHallSightings(menus: warm), cutoff = DHallSightings.dayNumber("2026-10-11")!
        precondition(saved.overlaid(with: DHallSightings(), from: cutoff).days.first == cutoff)
        // Food Dex: events live in the ledger, old ledgers still decode, gaps and the future aren't counted as seen.
        let oldShape = #"{"days":[1],"dishes":{"hamburger":[1]},"samples":{}}"#
        precondition((try? JSONDecoder().decode(DHallSightings.self, from: Data(oldShape.utf8)))?.events == [])
        var withEvent = warm
        withEvent[28].meals.append(.init(id: 99, name: "Midnight Breakfast", items: [item("French Toast Sticks", "Global Kitchen"), item("Ketchup", "Condiments")]))
        let dexStore = DHallStore(cache: FileManager.default.temporaryDirectory.appendingPathComponent("dhall-" + UUID().uuidString + "/menu.json"))
        dexStore.apply(withEvent)
        precondition(dexStore.sightings.events.map(\.meal) == ["Midnight Breakfast"] && dexStore.sightings.events[0].dishes == ["French Toast Sticks"])
        dexStore.apply(Array(withEvent.suffix(2)))                                            // day 29 left the menu cache
        precondition(dexStore.sightings.events.count == 1)
        dexStore.apply(Array(warm.suffix(3)))                                                 // day 29 re-fetched without the event
        precondition(dexStore.sightings.events.isEmpty)
        let day30 = DHallSightings.dayNumber(warm[29].date)!
        precondition(DHallSightings.date(day30) == warm[29].date)
        let finds = dexStore.dexFinds(today: warm[28].date)                                   // Prime Rib first shows on day 30
        precondition(!finds.contains { $0.item.name == "Prime Rib" } && finds.contains { $0.item.name == "Beef Bulgogi" })
        precondition(dexStore.dexFinds(today: warm[29].date).map(\.item.name) == ["Beef Bulgogi", "Prime Rib", "Grilled Salmon", "Popcorn Shrimp"])
        let gappy = DHallStore.trend("shrimp", days: [day30 - 20, day30 + 2], known: [day30 - 20] + Array(day30 - 6...day30), today: day30)
        precondition(gappy.weeks.suffix(3) == [nil, nil, 0] && gappy.last == day30 - 20 && gappy.next == day30 + 2 && gappy.runs == 1)
        let cold = Array(warm.suffix(20))                                                          // under 28 saved days
        precondition(rarity("Prime Rib", history: cold).tier == .key)
        print("D-hall parser, missing-date, entity, Eastern midnight, cache roundtrip, keyword, history merge, rarity tier, sightings ledger and Food Dex checks passed")
        if CommandLine.arguments.contains("--live") {
            let store = DHallStore()
            await store.refresh()
            precondition(store.notice == nil, store.notice ?? "")
            guard let menu = store.menu(for: DHallMenu.day()) else { fatalError("No menu fetched") }
            precondition(menu.date == DHallMenu.day() && !menu.meals.isEmpty)
            print("Live menu fetch: \(menu.date), \(menu.meals.count) meals, \(menu.meals.reduce(0) { $0 + $1.items.count }) items")
        }
    }
}
