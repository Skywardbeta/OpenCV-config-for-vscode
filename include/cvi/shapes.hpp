#pragma once

#include "validate.hpp"

#include <opencv2/geometry.hpp>
#include <opencv2/imgproc.hpp>

#include <stdexcept>
#include <utility>
#include <vector>

namespace cvi {

struct Shape {
    std::vector<cv::Point> contour;
    cv::Rect box;
    double area;
};

inline std::vector<Shape> findShapes(const cv::Mat& binary, double minArea = 100) {
    requireImage(binary);
    if (binary.type() != CV_8UC1)
        throw std::invalid_argument("findShapes needs a 1-channel 8-bit image, such as binarize()");
    if (minArea < 0) throw std::invalid_argument("Minimum area cannot be negative");

    std::vector<std::vector<cv::Point>> contours;
    cv::findContours(binary, contours, cv::RETR_EXTERNAL, cv::CHAIN_APPROX_SIMPLE);

    std::vector<Shape> shapes;
    for (auto& contour : contours) {
        const double area = cv::contourArea(contour);
        if (area < minArea) continue;
        const cv::Rect box = cv::boundingRect(contour);
        shapes.push_back({std::move(contour), box, area});
    }
    return shapes;
}

}
