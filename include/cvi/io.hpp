#pragma once

#include "validate.hpp"

#include <opencv2/imgcodecs.hpp>

#include <filesystem>
#include <stdexcept>
#include <string>
#include <system_error>

namespace cvi {

inline cv::Mat load(const std::string& path) {
    cv::Mat image = cv::imread(path, cv::IMREAD_COLOR);
    if (image.empty()) throw std::runtime_error("Cannot read image: " + path);
    return image;
}

inline void save(const std::string& path, const cv::Mat& image) {
    requireImage(image);
    bool written = false;
    try {
        written = cv::imwrite(path, image);
    } catch (const cv::Exception&) {
    }
    if (!written) throw std::runtime_error("Cannot write image: " + path);
}

inline void requireDifferentFiles(const std::string& input, const std::string& output) {
    namespace fs = std::filesystem;
    std::error_code error;
    for (const std::string& path : {output, input}) {
        if (fs::exists(path, error)) continue;
        if (error) throw std::runtime_error("Cannot check file: " + path);
        return;
    }
    const bool same = fs::equivalent(input, output, error);
    if (error) throw std::runtime_error("Cannot compare " + input + " and " + output);
    if (same) throw std::invalid_argument("Output would overwrite the input: " + output);
}

}
