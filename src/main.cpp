#include "cv_interface.hpp"

#include <iostream>

int main(int argc, char** argv) {
    try {
        const std::string input = argc > 1 ? argv[1] : "assets/sample.jpg";
        if (argc > 2) cvi::requireDifferentFiles(input, argv[2]);
        const cvi::EdgeDetector detector(cvi::load(input));

        if (argc > 2) {
            cvi::save(argv[2], detector.detect(50));
            return 0;
        }

        cvi::Window window("Edges (press any key to quit)");
        window.addSlider("Threshold", 50, 200);
        int shown = -1;
        do {
            const int threshold = window.slider("Threshold");
            if (threshold != shown) {
                window.show(detector.detect(threshold));
                shown = threshold;
            }
        } while (!window.shouldQuit(30));
    } catch (const std::exception& error) {
        std::cerr << "Error: " << error.what() << std::endl;
        return 1;
    }
}
