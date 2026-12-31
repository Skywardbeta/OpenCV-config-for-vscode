#pragma once

#include <exception>
#include <filesystem>
#include <string>
#include <vector>

namespace check {

struct Test {
    const char* name;
    void (*run)();
};

struct Failure {
    std::string message;
};

inline std::vector<Test>& tests() {
    static std::vector<Test> all;
    return all;
}

struct Register {
    Register(const char* name, void (*run)()) { tests().push_back({name, run}); }
};

inline std::filesystem::path& tempFolder() {
    static std::filesystem::path folder;
    return folder;
}

inline std::string tempFile(const std::string& name) { return (tempFolder() / name).string(); }

inline std::string where(const char* file, int line) {
    return std::filesystem::path(file).filename().string() + ":" + std::to_string(line);
}

}

#define CHECK_JOIN_(a, b) a##b
#define CHECK_JOIN(a, b) CHECK_JOIN_(a, b)

#define TEST_AS_(description, function)                                                    \
    static void function();                                                                \
    static const check::Register CHECK_JOIN(function, _registered){description, function}; \
    static void function()

#define TEST(description) TEST_AS_(description, CHECK_JOIN(test_, __LINE__))

#define CHECK(condition)                                                                        \
    do {                                                                                        \
        if (!(condition))                                                                       \
            throw check::Failure{check::where(__FILE__, __LINE__) + ": CHECK(" #condition ")"}; \
    } while (false)

#define CHECK_THROWS(type, ...)                                                                    \
    do {                                                                                           \
        bool thrown = false;                                                                       \
        try {                                                                                      \
            __VA_ARGS__;                                                                           \
        } catch (const type&) {                                                                    \
            thrown = true;                                                                         \
        } catch (const std::exception& error) {                                                    \
            throw check::Failure{check::where(__FILE__, __LINE__) +                                \
                                 ": expected " #type ", got: " + error.what()};                    \
        }                                                                                          \
        if (!thrown) throw check::Failure{check::where(__FILE__, __LINE__) + ": expected " #type}; \
    } while (false)
