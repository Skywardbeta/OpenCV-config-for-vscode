#pragma once

#include "shapes.hpp"
#include "validate.hpp"

#include <opencv2/imgproc.hpp>

#include <string>
#include <vector>

namespace cvi {

inline const cv::Scalar green{0, 255, 0};

inline void drawLabel(cv::Mat& image, const std::string& text, cv::Point position,
                      const cv::Scalar& color = green) {
    requireImage(image);
    cv::putText(image, text, position, cv::FONT_HERSHEY_SIMPLEX, 0.6, color, 2, cv::LINE_AA);
}

inline void drawShapes(cv::Mat& image, const std::vector<Shape>& shapes,
                       const cv::Scalar& color = green) {
    requireImage(image);
    for (const Shape& shape : shapes) cv::rectangle(image, shape.box, color, 2);
}

}
