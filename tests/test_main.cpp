#include "check.hpp"

#include <opencv2/core/utils/logger.hpp>

#include <iostream>
#include <random>
#include <system_error>

int main() {
    namespace fs = std::filesystem;
    cv::utils::logging::setLogLevel(cv::utils::logging::LOG_LEVEL_ERROR);
    check::tempFolder() =
        fs::temp_directory_path() / ("cvi-tests-" + std::to_string(std::random_device{}()));
    fs::create_directories(check::tempFolder());

    int failed = 0;
    for (const check::Test& test : check::tests()) {
        std::string problem;
        try {
            test.run();
        } catch (const check::Failure& failure) {
            problem = failure.message;
        } catch (const std::exception& error) {
            problem = std::string("unexpected exception: ") + error.what();
        }
        std::cout << (problem.empty() ? "PASS  " : "FAIL  ") << test.name << '\n';
        if (!problem.empty()) {
            std::cout << "      " << problem << '\n';
            ++failed;
        }
    }

    std::error_code ignored;
    fs::remove_all(check::tempFolder(), ignored);
    std::cout << '\n'
              << check::tests().size() - failed << " passed, " << failed << " failed" << std::endl;
    return failed == 0 ? 0 : 1;
}
