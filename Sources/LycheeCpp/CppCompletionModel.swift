import Foundation

struct CppCompletion {
    let replacementRange: NSRange
    let candidates: [String]
}

/// An on-device token language model. Counts from the C++ examples are backed
/// off from two preceding tokens to one token to the vocabulary frequency.
struct CppCompletionModel {
    static let shared = CppCompletionModel(corpus: examples)

    private static let tokenPattern = try! NSRegularExpression(pattern:
        #"(?m)//[^\r\n]*|/\*[\s\S]*?(?:\*/|\z)|"(?:\\.|[^"\\\r\n])*(?:"|$)|'(?:\\.|[^'\\\r\n])*(?:'|$)|[\p{L}_][\p{L}\p{N}_]*|::|->|[^\s]"#
    )
    private static let wordSuffix = try! NSRegularExpression(pattern: #"^[\p{L}\p{N}_]+"#)

    private let vocabulary: [String: Int]
    private let transitions: [[String]: [String: Int]]

    init(corpus: String) {
        var counts: [String: Int] = [:]
        var contextCounts: [[String]: [String: Int]] = [:]
        for example in corpus.split(omittingEmptySubsequences: true, whereSeparator: \.isNewline) {
            let tokens = Self.tokens(String(example))
            for (index, token) in tokens.enumerated() where Self.isIdentifier(token) {
                counts[token, default: 0] += 1
                for size in 1...2 where index >= size {
                    let context = Array(tokens[(index - size)..<index])
                    contextCounts[context, default: [:]][token, default: 0] += 1
                }
            }
        }
        vocabulary = counts
        transitions = contextCounts
    }

    func suggest(in text: NSString, caret: Int, manually: Bool = false) -> CppCompletion? {
        guard (0...text.length).contains(caret) else { return nil }
        let contextStart = max(0, caret - 4_096)
        let left = text.substring(with: NSRange(location: contextStart, length: caret - contextStart)) as NSString
        let spans = Self.tokenPattern.matches(in: left as String, range: NSRange(location: 0, length: left.length))
        var tokens = spans.map { left.substring(with: $0.range) }
        var prefix = ""
        var start = caret
        if let last = spans.last, NSMaxRange(last.range) == left.length, let token = tokens.last {
            if token.hasPrefix("//") || (token.hasPrefix("/*") && !token.hasSuffix("*/")) { return nil }
            if (token.hasPrefix("\"") || token.hasPrefix("'")) && (token.count == 1 || token.last != token.first) {
                return nil
            }
            if Self.isIdentifier(token) {
                prefix = token
                start = contextStart + last.range.location
                tokens.removeLast()
            }
        }
        let context = Array(tokens.suffix(2))
        let inStandardLibrary = context == ["std", "::"]
        guard prefix.count >= (manually ? 1 : 2) || inStandardLibrary else { return nil }

        let localRangeStart = max(0, start - 16_000)
        let localRangeEnd = min(text.length, caret + 4_000)
        let local = text.substring(with: NSRange(location: localRangeStart, length: localRangeEnd - localRangeStart))
        let previous = Array(context.suffix(1))
        let standardNames = transitions[["std", "::"]] ?? [:]
        var scores = inStandardLibrary ? standardNames.mapValues { $0 * 4 } : vocabulary
        if !inStandardLibrary {
            for word in Self.tokens(local) where Self.isIdentifier(word) && word.hasPrefix(prefix) {
                scores[word, default: 16] += 2
            }
        }
        for (word, count) in transitions[previous] ?? [:] where !inStandardLibrary || standardNames[word] != nil {
            scores[word, default: 0] += count * 3
        }
        for (word, count) in transitions[context] ?? [:] where !inStandardLibrary || standardNames[word] != nil {
            scores[word, default: 0] += count * 12
        }
        // An exact keyword or library member is already complete. Keep Return for the newline.
        if !manually && vocabulary[prefix] != nil { return nil }
        let candidates = scores
            .filter { $0.key.hasPrefix(prefix) && $0.key != prefix }
            .sorted { lhs, rhs in
                lhs.value == rhs.value ? lhs.key < rhs.key : lhs.value > rhs.value
            }
            .prefix(7).map(\.key)
        guard !candidates.isEmpty else { return nil }

        let tail = text.substring(with: NSRange(location: caret, length: min(text.length - caret, 256)))
        let suffixLength = Self.wordSuffix.firstMatch(in: tail, range: NSRange(tail.startIndex..., in: tail))?.range.length ?? 0
        return CppCompletion(replacementRange: NSRange(location: start, length: caret - start + suffixLength),
                             candidates: candidates)
    }

    private static func tokens(_ text: String) -> [String] {
        let source = text as NSString
        return tokenPattern.matches(in: text, range: NSRange(location: 0, length: source.length))
            .map { source.substring(with: $0.range) }
    }

    private static func isIdentifier(_ token: String) -> Bool {
        guard let first = token.unicodeScalars.first else { return false }
        return first == "_" || CharacterSet.letters.contains(first)
    }

    private static let examples = """
        #include <iostream>
        #include <string>
        #include <vector>
        #include <algorithm>
        #include <unordered_map>
        #include <memory>
        int main(int argc, char** argv) {
            std::string name;
            std::getline(std::cin, name);
            std::cout << "Hello " << name << std::endl;
            std::cerr << "Invalid input" << '\\n';
            return 0;
        }
        std::vector<int> values = {1, 2, 3};
        std::vector<std::string> names;
        std::sort(values.begin(), values.end());
        std::ranges::sort(values);
        std::reverse(values.begin(), values.end());
        std::find(values.begin(), values.end(), 3);
        std::lower_bound(values.begin(), values.end(), 2);
        const auto count = std::count(values.begin(), values.end(), 2);
        const auto repeated = std::count_if(values.begin(), values.end(), predicate);
        auto sum = std::accumulate(values.begin(), values.end(), 0);
        auto high = std::max(3, 5);
        auto low = std::min(3, 5);
        auto position = std::distance(values.begin(), cursor);
        std::copy(values.begin(), values.end(), std::back_inserter(result));
        std::transform(values.begin(), values.end(), std::back_inserter(result), convert);
        std::array<int, 3> points{1, 2, 3};
        std::map<std::string, int> counts;
        std::unordered_map<std::string, int> frequencies;
        std::unordered_set<int> seen;
        std::set<std::string> labels;
        std::deque<int> pending;
        std::queue<int> work;
        std::stack<int> frames;
        std::priority_queue<int> ordered;
        std::list<int> history;
        std::pair<int, int> range{0, 5};
        std::tuple<int, double, bool> example{1, 2.5, true};
        std::optional<int> pick(bool available) { return available ? std::optional<int>{4} : std::nullopt; }
        std::variant<int, std::string> result;
        std::string_view key = "once";
        std::size_t size = values.size();
        std::ifstream file(path);
        std::ofstream output(path);
        std::stringstream input(line);
        std::filesystem::path root;
        std::filesystem::exists(root);
        std::unique_ptr<Widget> widget = std::make_unique<Widget>();
        std::shared_ptr<Widget> shared = std::make_shared<Widget>();
        auto moved = std::move(widget);
        std::swap(left, right);
        std::thread worker(run);
        std::mutex lock;
        std::lock_guard guard(lock);
        std::chrono::steady_clock::now();
        auto handler = [](const auto& item) { return item.size(); };
        for (const auto& value : values) { std::cout << value; }
        for (int index = 0; index < size; ++index) { continue; }
        while (condition) { if (finished) { break; } }
        switch (state) { case 0: break; default: return 1; }
        void validate() { if (!valid) throw std::runtime_error("invalid"); }
        try { validate(); } catch (const std::exception& error) { std::cerr << error.what(); }
        template <typename T> T identity(T value) { return value; }
        template <class T> concept Copyable = requires(T value) { T(value); };
        constexpr int limit = 10;
        consteval int compileTime() { return 42; }
        constinit int initial = 0;
        namespace sample { struct Value { int data; }; }
        class Widget { public: virtual ~Widget() = default; private: int count = 0; };
        inline static bool ready = false;
        auto pointer = nullptr;
        using ValueType = unsigned long;
        enum class Mode { read, write };
        alignas(16) double coordinates[2];
        static_assert(sizeof(char) == 1);
        mutable volatile unsigned char state;
        friend void connect();
        explicit Widget(int value) noexcept;
        operator bool() const;
        goto retry;
        """
}
