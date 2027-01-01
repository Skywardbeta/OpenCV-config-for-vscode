#include "check.hpp"
#include "cvi/camera.hpp"

#include <cmath>
#include <vector>

namespace {

std::string writeVideo(const std::string& name, int frames) {
    const std::string path = check::tempFile(name);
    cv::VideoWriter writer(path, cv::VideoWriter::fourcc('M', 'J', 'P', 'G'), 10, cv::Size(64, 48));
    CHECK(writer.isOpened());
    for (int i = 0; i < frames; ++i)
        writer.write(cv::Mat(48, 64, CV_8UC3, cv::Scalar::all(i * 50)));
    return path;
}

}

TEST("Camera reads every video frame in order at the recorded rate") {
    cvi::Camera camera(writeVideo("five.avi", 5));
    std::vector<double> brightness;
    cv::Mat frame;
    while (camera.read(frame)) brightness.push_back(cv::mean(frame)[0]);
    CHECK(brightness.size() == 5);
    for (size_t i = 0; i < brightness.size(); ++i) CHECK(std::abs(brightness[i] - i * 50.0) < 8);
    CHECK(!camera.isLive());
    CHECK(std::abs(camera.frameInterval() - 100) < 0.01);
}

TEST("Camera rejects a negative camera number") {
    CHECK_THROWS(std::invalid_argument, cvi::Camera camera(-1));
}

TEST("Camera rejects a missing video") {
    CHECK_THROWS(std::runtime_error, cvi::Camera camera(check::tempFile("missing.avi")));
}

TEST("Camera reports a video without frames") {
    const std::string path = writeVideo("empty.avi", 0);
    CHECK_THROWS(std::runtime_error, cvi::Camera camera(path); cv::Mat frame; camera.read(frame));
}

TEST("Camera hides the user name and password of a stream address") {
    CHECK(cvi::detail::hideCredentials("rtsp://user:secret@192.168.1.5/live") ==
          "rtsp://***@192.168.1.5/live");
    CHECK(cvi::detail::hideCredentials("rtsp://192.168.1.5/live@2") == "rtsp://192.168.1.5/live@2");
    CHECK(cvi::detail::hideCredentials("videos/me@home.mp4") == "videos/me@home.mp4");
}
