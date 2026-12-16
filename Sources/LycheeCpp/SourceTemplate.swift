enum SourceTemplate: String, CaseIterable {
    case basic = "基础程序"
    case contest = "竞赛多组输入"
    case sort = "读入并排序"

    var code: String {
        switch self {
        case .basic:
            """
            #include <iostream>

            int main() {
                std::cout << "Hello, world!" << '\\n';
                return 0;
            }

            """
        case .contest:
            """
            #include <iostream>

            void solve() {
                // 每组输入两个整数，输出它们的和
                long long a, b;
                if (std::cin >> a >> b) {
                    std::cout << a + b << '\\n';
                }
            }

            int main() {
                std::ios::sync_with_stdio(false);
                std::cin.tie(nullptr);

                int cases;
                if (!(std::cin >> cases)) return 0;
                for (int i = 0; i < cases; ++i) solve();
                return 0;
            }

            """
        case .sort:
            """
            #include <algorithm>
            #include <iostream>
            #include <sstream>
            #include <string>
            #include <vector>

            int main() {
                // 输入一行用空格分隔的整数
                std::string line;
                std::getline(std::cin, line);
                std::istringstream input(line);
                std::vector<int> values;
                for (int x; input >> x; ) values.push_back(x);

                std::sort(values.begin(), values.end());
                for (std::size_t i = 0; i < values.size(); ++i) {
                    if (i > 0) std::cout << ' ';
                    std::cout << values[i];
                }
                std::cout << '\\n';
                return 0;
            }

            """
        }
    }
}
