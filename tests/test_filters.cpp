#include "check.hpp"
#include "cvi/filters.hpp"

#include <vector>

namespace {

cv::Mat squareImage() {
    cv::Mat image = cv::Mat::zeros(100, 200, CV_8UC3);
    cv::rectangle(image, cv::Rect(50, 20, 40, 40), cv::Scalar::all(255), cv::FILLED);
    return image;
}

cv::Mat noise() {
    cv::Mat image(120, 160, CV_8UC3);
    cv::RNG(7).fill(image, cv::RNG::UNIFORM, 0, 256);
    return image;
}

bool same(const cv::Mat& a, const cv::Mat& b) {
    return a.size() == b.size() && a.type() == b.type() && cv::norm(a, b, cv::NORM_INF) == 0;
}

}

TEST("toGray uses standard luminance weights for BGR and BGRA") {
    CHECK(cvi::toGray(cv::Mat(1, 1, CV_8UC3, cv::Scalar(10, 20, 30))).at<uchar>(0, 0) == 22);
    CHECK(cvi::toGray(cv::Mat(1, 1, CV_8UC4, cv::Scalar(10, 20, 30, 255))).at<uchar>(0, 0) == 22);
}

TEST("toGray returns an independent copy of a gray image") {
    const cv::Mat gray(2, 2, CV_8UC1, cv::Scalar(5));
    cv::Mat result = cvi::toGray(gray);
    result.setTo(9);
    CHECK(gray.at<uchar>(0, 0) == 5);
}

TEST("toGray rejects empty and 2-channel images") {
    CHECK_THROWS(std::invalid_argument, cvi::toGray(cv::Mat()));
    CHECK_THROWS(std::invalid_argument, cvi::toGray(cv::Mat(2, 2, CV_8UC2)));
}

TEST("blur softens edges without changing its input") {
    const cv::Mat image = cvi::toGray(squareImage());
    const cv::Mat before = image.clone();
    const int value = cvi::blur(image, 3).at<uchar>(20, 70);
    CHECK(value > 0 && value < 255);
    CHECK(same(image, before));
}

TEST("blur with radius 0 changes nothing") {
    const cv::Mat image = noise();
    CHECK(same(cvi::blur(image, 0), image));
}

TEST("blur rejects radii outside 0 to 100 and empty images") {
    CHECK_THROWS(std::invalid_argument, cvi::blur(noise(), -1));
    CHECK_THROWS(std::invalid_argument, cvi::blur(noise(), 101));
    CHECK_THROWS(std::invalid_argument, cvi::blur(cv::Mat(), 1));
}

TEST("edges trace the square border and nothing else") {
    const cv::Mat result = cvi::edges(squareImage(), 50);
    const cv::Rect outer(48, 18, 44, 44);
    const cv::Rect inner(52, 22, 36, 36);
    std::vector<cv::Point> points;
    cv::findNonZero(result, points);
    CHECK(points.size() > 100);
    for (const cv::Point& point : points) CHECK(outer.contains(point) && !inner.contains(point));
}

TEST("edges and blur treat a crop as its own image") {
    const cv::Mat gray = cvi::toGray(noise());
    const cv::Mat crop = gray(cv::Rect(30, 20, 60, 50));
    CHECK(same(cvi::edges(crop, 50), cvi::edges(crop.clone(), 50)));
    CHECK(same(cvi::blur(crop, 3), cvi::blur(crop.clone(), 3)));
}

TEST("edges reject negative thresholds, empty and 16-bit images") {
    CHECK_THROWS(std::invalid_argument, cvi::edges(squareImage(), -1));
    CHECK_THROWS(std::invalid_argument, cvi::edges(cv::Mat(), 50));
    CHECK_THROWS(std::invalid_argument, cvi::edges(cv::Mat(10, 10, CV_16UC3), 50));
}

TEST("EdgeDetector matches edges and keeps fewer edges at higher thresholds") {
    const cv::Mat image = noise();
    const cvi::EdgeDetector detector(image);
    CHECK(same(detector.detect(60), cvi::edges(image, 60)));
    CHECK(cv::countNonZero(detector.detect(200)) < cv::countNonZero(detector.detect(20)));
}

TEST("binarize marks exactly the square") {
    const cv::Mat result = cvi::binarize(squareImage());
    CHECK(result.type() == CV_8UC1);
    CHECK(cv::countNonZero(result) == 40 * 40);
    CHECK(result.at<uchar>(40, 70) == 255);
}

TEST("resizeToWidth keeps proportions and rounds heights") {
    const cv::Mat image(100, 200, CV_8UC3, cv::Scalar::all(0));
    CHECK(cvi::resizeToWidth(image, 100).size() == cv::Size(100, 50));
    CHECK(cvi::resizeToWidth(cv::Mat(2, 3, CV_8UC1, cv::Scalar(0)), 2).size() == cv::Size(2, 1));
    CHECK(cvi::resizeToWidth(image, 1).size() == cv::Size(1, 1));
}

TEST("resizeToWidth rejects zero, oversized results and empty images") {
    const cv::Mat image(100, 200, CV_8UC3, cv::Scalar::all(0));
    CHECK_THROWS(std::invalid_argument, cvi::resizeToWidth(image, 0));
    CHECK_THROWS(std::invalid_argument, cvi::resizeToWidth(image, 40000));
    CHECK_THROWS(std::invalid_argument,
                 cvi::resizeToWidth(cv::Mat(10000, 1, CV_8UC1, cv::Scalar(0)), 100));
    CHECK_THROWS(std::invalid_argument, cvi::resizeToWidth(cv::Mat(), 10));
}
