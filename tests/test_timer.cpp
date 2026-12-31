#include "check.hpp"
#include "cvi/timer.hpp"

using namespace std::chrono_literals;

TEST("Timer measures time and restarts from zero") {
    cvi::Timer timer;
    const auto start = cvi::Clock::now();
    timer.restart(start);
    CHECK(timer.milliseconds(start + 20ms) == 20);
    CHECK(timer.restart(start + 50ms) == 50);
    CHECK(timer.milliseconds(start + 60ms) == 10);
}

TEST("FpsCounter reports the average rate every half second") {
    cvi::FpsCounter counter;
    const auto start = cvi::Clock::now();
    counter.tick(start);
    for (int frame = 1; frame <= 9; ++frame) counter.tick(start + frame * 50ms);
    CHECK(counter.fps() == 0);
    counter.tick(start + 500ms);
    CHECK(counter.fps() == 20);
    for (int frame = 1; frame <= 5; ++frame) counter.tick(start + 500ms + frame * 100ms);
    CHECK(counter.fps() == 10);
}
