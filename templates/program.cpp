#include "cv_interface.hpp"

#include <iostream>

int main(int argc, char** argv) {
    try {
        const cv::Mat image = cvi::load(argc > 1 ? argv[1] : "assets/sample.jpg");

        cvi::Window window("My program (press any key to quit)");
        window.show(image);
        window.waitUntilQuit();
    } catch (const std::exception& error) {
        std::cerr << "Error: " << error.what() << std::endl;
        return 1;
    }
}
