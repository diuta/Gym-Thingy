import Foundation

struct WikipediaArticle {
    let title: String
    let text: String
}

struct WikipediaLookup {
    // Returns nil when no article matches the problem. Throws when the network fails.
    func article(for problem: String) async throws -> WikipediaArticle? {
        let search = try await getJSON(["action": "query", "list": "search", "srsearch": problem, "srlimit": "3", "format": "json"])
        let results = ((search["query"] as? [String: Any])?["search"] as? [[String: Any]]) ?? []
        let problemWords = Set(Self.words(problem))
        // The article title must share a word with the problem, so unrelated pages are rejected.
        let title = results.compactMap { $0["title"] as? String }
            .first { !Set(Self.words($0)).isDisjoint(with: problemWords) }
        guard let title else { return nil }

        let page = try await getJSON(["action": "query", "prop": "extracts", "explaintext": "1", "exchars": "3500", "titles": title, "format": "json"])
        let pages = (page["query"] as? [String: Any])?["pages"] as? [String: Any]
        let text = (pages?.values.first as? [String: Any])?["extract"] as? String ?? ""
        return text.isEmpty ? nil : WikipediaArticle(title: title, text: text)
    }

    static func words(_ text: String) -> [String] {
        text.lowercased().split { !$0.isLetter }.map(String.init).filter { $0.count > 2 && $0 != "the" && $0 != "and" }
    }

    private func getJSON(_ query: [String: String]) async throws -> [String: Any] {
        var components = URLComponents(string: "https://en.wikipedia.org/w/api.php")!
        components.queryItems = query.map { URLQueryItem(name: $0.key, value: $0.value) }
        var request = URLRequest(url: components.url!, timeoutInterval: 8)
        request.setValue("gymthingy", forHTTPHeaderField: "User-Agent")
        let (data, _) = try await URLSession.shared.data(for: request)
        return (try JSONSerialization.jsonObject(with: data) as? [String: Any]) ?? [:]
    }
}
