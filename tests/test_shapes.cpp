#include "check.hpp"
#include "cvi/draw.hpp"
#include "cvi/shapes.hpp"

#include <algorithm>
#include <cmath>
#include <vector>

namespace {

cv::Mat twoRectangles() {
    cv::Mat binary = cv::Mat::zeros(100, 200, CV_8UC1);
    cv::rectangle(binary, cv::Rect(10, 10, 30, 20), cv::Scalar(255), cv::FILLED);
    cv::rectangle(binary, cv::Rect(100, 40, 50, 50), cv::Scalar(255), cv::FILLED);
    return binary;
}

}

TEST("findShapes finds every shape with its exact box") {
    auto shapes = cvi::findShapes(twoRectangles());
    CHECK(shapes.size() == 2);
    std::sort(shapes.begin(), shapes.end(),
              [](const cvi::Shape& a, const cvi::Shape& b) { return a.area < b.area; });
    CHECK(shapes[0].box == cv::Rect(10, 10, 30, 20));
    CHECK(shapes[1].box == cv::Rect(100, 40, 50, 50));
}

TEST("findShapes keeps shapes exactly at the minimum area") {
    const cv::Mat binary = twoRectangles();
    const auto all = cvi::findShapes(binary, 0);
    CHECK(all.size() == 2);
    const double smallest = std::min(all[0].area, all[1].area);
    CHECK(cvi::findShapes(binary, smallest).size() == 2);
    CHECK(cvi::findShapes(binary, std::nextafter(smallest, smallest + 1)).size() == 1);
}

TEST("findShapes rejects color, empty images and negative areas") {
    CHECK_THROWS(std::invalid_argument, cvi::findShapes(cv::Mat::zeros(10, 10, CV_8UC3)));
    CHECK_THROWS(std::invalid_argument, cvi::findShapes(cv::Mat()));
    CHECK_THROWS(std::invalid_argument, cvi::findShapes(twoRectangles(), -1));
}

TEST("drawShapes draws each box on its border only") {
    cv::Mat canvas = cv::Mat::zeros(100, 100, CV_8UC3);
    cvi::drawShapes(canvas, {cvi::Shape{{}, cv::Rect(20, 30, 40, 20), 800}});
    CHECK(canvas.at<cv::Vec3b>(30, 40) == cv::Vec3b(0, 255, 0));
    CHECK(canvas.at<cv::Vec3b>(40, 40) == cv::Vec3b(0, 0, 0));
    CHECK(canvas.at<cv::Vec3b>(5, 5) == cv::Vec3b(0, 0, 0));
}

TEST("drawLabel writes above and to the right of its position") {
    cv::Mat canvas = cv::Mat::zeros(60, 200, CV_8UC3);
    cvi::drawLabel(canvas, "Hi", {20, 40});
    cv::Mat gray;
    cv::cvtColor(canvas, gray, cv::COLOR_BGR2GRAY);
    std::vector<cv::Point> points;
    cv::findNonZero(gray, points);
    CHECK(!points.empty());
    const cv::Rect area = cv::boundingRect(points);
    CHECK(area.x >= 18 && area.y < 40 && area.br().y <= 43);
}

TEST("drawing rejects empty images") {
    cv::Mat empty;
    CHECK_THROWS(std::invalid_argument, cvi::drawLabel(empty, "Hi", {0, 0}));
    CHECK_THROWS(std::invalid_argument, cvi::drawShapes(empty, {}));
}
