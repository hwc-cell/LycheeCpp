import Foundation
import Testing
@testable import LycheeCpp

@MainActor
struct CppCompletionTests {
    @Test func ranksStandardLibraryMembersAndReplacesTheWholeWord() throws {
        let source = "std::vecTRO" as NSString
        let suggestions = try #require(CppCompletionModel.shared.suggest(in: source, caret: 8))
        #expect(suggestions.candidates.first == "vector")
        #expect(suggestions.replacementRange == NSRange(location: 5, length: 6))
        #expect(!suggestions.candidates.contains("void"))
    }

    @Test func reusesNamesFromTheOpenFile() throws {
        let source = "int lycheeCount = 0;\nlych" as NSString
        let suggestions = try #require(CppCompletionModel.shared.suggest(in: source, caret: source.length))
        #expect(suggestions.candidates.first == "lycheeCount")
    }

    @Test func backsOffToPreviousTokensAndSkipsCommentsAndStrings() throws {
        let model = CppCompletionModel(corpus: """
            using namespace apple;
            using namespace apple;
            auto banana = apple;
            """)
        let source = "using namespace a" as NSString
        let suggestions = try #require(model.suggest(in: source, caret: source.length, manually: true))
        #expect(suggestions.candidates.first == "apple")
        for snippet in ["// std::vec", "/* std::vec", "auto name = \"std::vec"] {
            #expect(CppCompletionModel.shared.suggest(in: snippet as NSString, caret: snippet.utf16.count) == nil)
        }
    }
}
