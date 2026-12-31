#pragma once

#include <chrono>

namespace cvi {

using Clock = std::chrono::steady_clock;

class Timer {
public:
    double milliseconds(Clock::time_point now = Clock::now()) const {
        return std::chrono::duration<double, std::milli>(now - start_).count();
    }

    double restart(Clock::time_point now = Clock::now()) {
        const double elapsed = milliseconds(now);
        start_ = now;
        return elapsed;
    }

private:
    Clock::time_point start_ = Clock::now();
};

class FpsCounter {
public:
    void tick(Clock::time_point now = Clock::now()) {
        if (!started_) {
            timer_.restart(now);
            started_ = true;
            return;
        }
        ++frames_;
        if (timer_.milliseconds(now) < 500) return;
        fps_ = frames_ * 1000 / timer_.restart(now);
        frames_ = 0;
    }

    double fps() const { return fps_; }

private:
    Timer timer_;
    bool started_ = false;
    int frames_ = 0;
    double fps_ = 0;
};

}
