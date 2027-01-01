#pragma once

#include <opencv2/videoio.hpp>

#include <stdexcept>
#include <string>

namespace cvi {

namespace detail {

inline std::string hideCredentials(const std::string& source) {
    const auto scheme = source.find("://");
    if (scheme == std::string::npos) return source;
    const auto start = scheme + 3;
    const auto at = source.find('@', start);
    if (at == std::string::npos || source.find('/', start) < at) return source;
    return source.substr(0, start) + "***" + source.substr(at);
}

}

class Camera {
public:
    explicit Camera(int index = 0) : live_(true), name_("camera " + std::to_string(index)) {
        if (index < 0) throw std::invalid_argument("Camera number cannot be negative");
        if (!capture_.open(index)) throw std::runtime_error("Cannot open " + name_);
    }

    explicit Camera(const std::string& videoPath)
        : live_(false), name_("video " + detail::hideCredentials(videoPath)) {
        if (!capture_.open(videoPath)) throw std::runtime_error("Cannot open " + name_);
        const double fps = capture_.get(cv::CAP_PROP_FPS);
        frameInterval_ = fps > 0 ? 1000 / fps : 0;
    }

    Camera(const Camera&) = delete;
    Camera& operator=(const Camera&) = delete;

    bool read(cv::Mat& frame) {
        if (capture_.read(frame) && !frame.empty()) {
            ++frames_;
            return true;
        }
        if (frames_ == 0) throw std::runtime_error("No frames received from " + name_);
        if (live_) throw std::runtime_error(name_ + " stopped sending frames");
        return false;
    }

    bool isLive() const { return live_; }

    double frameInterval() const { return frameInterval_; }

private:
    bool live_;
    std::string name_;
    cv::VideoCapture capture_;
    double frameInterval_ = 0;
    long long frames_ = 0;
};

}
