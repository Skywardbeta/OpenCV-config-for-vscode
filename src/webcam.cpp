#include "cv_interface.hpp"

#include <algorithm>
#include <cctype>
#include <iostream>
#include <memory>

namespace {

std::unique_ptr<cvi::Camera> openSource(const std::string& source) {
    const bool number = !source.empty() && source.size() <= 3 &&
                        std::all_of(source.begin(), source.end(),
                                    [](unsigned char c) { return std::isdigit(c) != 0; });
    if (number) return std::make_unique<cvi::Camera>(std::stoi(source));
    return std::make_unique<cvi::Camera>(source);
}

}

int main(int argc, char** argv) {
    try {
        const auto camera = openSource(argc > 1 ? argv[1] : "0");
        const auto interval = std::chrono::duration_cast<cvi::Clock::duration>(
            std::chrono::duration<double, std::milli>(camera->frameInterval()));
        cvi::Window window("Camera (press any key to quit)");
        cvi::FpsCounter counter;
        cv::Mat frame;
        auto next = cvi::Clock::now();

        while (camera->read(frame)) {
            counter.tick();
            if (counter.fps() > 0) {
                cvi::drawLabel(frame, cv::format("%.0f FPS", counter.fps()), {10, 25});
            }
            window.show(frame);

            const auto now = cvi::Clock::now();
            next = std::max(next + interval, now);
            const auto wait = std::chrono::duration_cast<std::chrono::milliseconds>(next - now);
            if (window.shouldQuit(std::max(1, static_cast<int>(wait.count())))) break;
        }
    } catch (const std::exception& error) {
        std::cerr << "Error: " << error.what() << std::endl;
        return 1;
    }
}
