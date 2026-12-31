#pragma once

#include "validate.hpp"

#include <opencv2/imgproc.hpp>

#include <algorithm>
#include <cmath>
#include <stdexcept>

namespace cvi {

namespace detail {

inline cv::Mat grayView(const cv::Mat& image) {
    requireImage(image);
    cv::Mat gray;
    switch (image.channels()) {
        case 1:
            return image;
        case 3:
            cv::cvtColor(image, gray, cv::COLOR_BGR2GRAY);
            return gray;
        case 4:
            cv::cvtColor(image, gray, cv::COLOR_BGRA2GRAY);
            return gray;
        default:
            throw std::invalid_argument("Image must have 1, 3 or 4 channels");
    }
}

}

inline constexpr int maxBlurRadius = 100;

inline cv::Mat toGray(const cv::Mat& image) {
    const cv::Mat gray = detail::grayView(image);
    return image.channels() == 1 ? gray.clone() : gray;
}

inline cv::Mat blur(const cv::Mat& image, int radius) {
    requireImage(image);
    if (radius < 0 || radius > maxBlurRadius)
        throw std::invalid_argument("Blur radius must be between 0 and 100");
    const int size = 2 * radius + 1;
    cv::Mat result;
    cv::GaussianBlur(image, result, cv::Size(size, size), 0, 0,
                     cv::BORDER_DEFAULT | cv::BORDER_ISOLATED);
    return result;
}

class EdgeDetector {
public:
    explicit EdgeDetector(const cv::Mat& image) {
        require8Bit(image);
        prepared_ = blur(detail::grayView(image), 2);
    }

    cv::Mat detect(double threshold) const {
        if (!std::isfinite(threshold) || threshold < 0)
            throw std::invalid_argument("Edge threshold cannot be negative");
        cv::Mat result;
        cv::Canny(prepared_, result, threshold, threshold * 2);
        return result;
    }

private:
    cv::Mat prepared_;
};

inline cv::Mat edges(const cv::Mat& image, double threshold) {
    return EdgeDetector(image).detect(threshold);
}

inline cv::Mat binarize(const cv::Mat& image) {
    require8Bit(image);
    cv::Mat result;
    cv::threshold(detail::grayView(image), result, 0, 255, cv::THRESH_BINARY | cv::THRESH_OTSU);
    return result;
}

inline cv::Mat resizeToWidth(const cv::Mat& image, int width) {
    requireImage(image);
    const double scale = static_cast<double>(width) / image.cols;
    const double height = std::round(image.rows * scale);
    if (width <= 0 || width > maxImageSide || height > maxImageSide)
        throw std::invalid_argument("Resized image must be between 1 and 32768 pixels per side");
    cv::Mat result;
    cv::resize(image, result, cv::Size(width, std::max(1, static_cast<int>(height))), 0, 0,
               scale < 1 ? cv::INTER_AREA : cv::INTER_LINEAR);
    return result;
}

}
