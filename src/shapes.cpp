#include "cv_interface.hpp"

#include <iostream>

int main(int argc, char** argv) {
    try {
        const std::string input = argc > 1 ? argv[1] : "assets/sample.jpg";
        if (argc > 2) cvi::requireDifferentFiles(input, argv[2]);
        cv::Mat image = cvi::load(input);

        cvi::Timer timer;
        const auto shapes = cvi::findShapes(cvi::binarize(image));
        std::cout << shapes.size() << " shapes in " << timer.milliseconds() << " ms" << std::endl;
        cvi::drawShapes(image, shapes);

        if (argc > 2) {
            cvi::save(argv[2], image);
            return 0;
        }

        cvi::Window window("Shapes (press any key to quit)");
        window.show(image);
        window.waitUntilQuit();
    } catch (const std::exception& error) {
        std::cerr << "Error: " << error.what() << std::endl;
        return 1;
    }
}
