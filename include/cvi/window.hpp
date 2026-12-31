#pragma once

#include <opencv2/highgui.hpp>

#include <chrono>
#include <set>
#include <stdexcept>
#include <string>

namespace cvi {

class Window {
public:
    explicit Window(const std::string& title) : title_(title) {
        if (!openTitles().insert(title_).second)
            throw std::invalid_argument("A window with this title is already open: " + title_);
        try {
            cv::namedWindow(title_);
        } catch (...) {
            openTitles().erase(title_);
            throw;
        }
    }

    ~Window() {
        openTitles().erase(title_);
        try {
            cv::destroyWindow(title_);
            cv::waitKey(1);
        } catch (...) {
        }
    }

    Window(const Window&) = delete;
    Window& operator=(const Window&) = delete;

    void addSlider(const std::string& label, int initial, int maximum) {
        cv::createTrackbar(label, title_, nullptr, maximum);
        cv::setTrackbarPos(label, title_, initial);
    }

    int slider(const std::string& label) const { return cv::getTrackbarPos(label, title_); }

    void show(const cv::Mat& image) { cv::imshow(title_, image); }

    bool isOpen() {
        bool visible = false;
        try {
            visible = cv::getWindowProperty(title_, cv::WND_PROP_VISIBLE) >= 1;
        } catch (const cv::Exception& error) {
            // Qt reports a null pointer both before the window first appears and after it closes.
            if (error.code != cv::Error::StsNullPtr) throw;
        }
        if (visible) hasAppeared_ = true;
        if (!hasAppeared_ && Clock::now() - created_ > std::chrono::seconds(10))
            throw std::runtime_error("Window did not appear: " + title_);
        return visible || !hasAppeared_;
    }

    bool shouldQuit(int milliseconds) { return cv::waitKey(milliseconds) >= 0 || !isOpen(); }

    void waitUntilQuit() {
        while (!shouldQuit(50)) {
        }
    }

private:
    using Clock = std::chrono::steady_clock;

    static std::set<std::string>& openTitles() {
        static std::set<std::string> titles;
        return titles;
    }

    std::string title_;
    bool hasAppeared_ = false;
    Clock::time_point created_ = Clock::now();
};

}
