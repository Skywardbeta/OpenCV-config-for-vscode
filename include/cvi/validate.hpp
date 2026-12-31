#pragma once

#include <opencv2/core.hpp>

#include <stdexcept>

namespace cvi {

inline constexpr int maxImageSide = 32768;

inline void requireImage(const cv::Mat& image) {
    if (image.empty()) throw std::invalid_argument("Image is empty");
}

inline void require8Bit(const cv::Mat& image) {
    requireImage(image);
    if (image.depth() != CV_8U) throw std::invalid_argument("Image must be 8-bit");
}

}
