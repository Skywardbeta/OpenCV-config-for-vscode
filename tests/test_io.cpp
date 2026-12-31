#include "check.hpp"
#include "cvi/io.hpp"

namespace {

cv::Mat noise() {
    cv::Mat image(40, 60, CV_8UC3);
    cv::RNG(1).fill(image, cv::RNG::UNIFORM, 0, 256);
    return image;
}

}

TEST("save then load keeps every pixel") {
    const cv::Mat image = noise();
    const std::string path = check::tempFile("round_trip.png");
    cvi::save(path, image);
    CHECK(cv::norm(cvi::load(path), image, cv::NORM_INF) == 0);
}

TEST("load rejects a missing file") {
    CHECK_THROWS(std::runtime_error, cvi::load(check::tempFile("missing.png")));
}

TEST("save rejects an empty image") {
    CHECK_THROWS(std::invalid_argument, cvi::save(check::tempFile("empty.png"), cv::Mat()));
}

TEST("save reports a missing folder and an unknown file type") {
    CHECK_THROWS(std::runtime_error, cvi::save(check::tempFile("no_folder/out.png"), noise()));
    CHECK_THROWS(std::runtime_error, cvi::save(check::tempFile("out.unknown"), noise()));
}

TEST("requireDifferentFiles rejects the same file under any spelling") {
    const std::string path = check::tempFile("same.png");
    cvi::save(path, noise());
    CHECK_THROWS(std::invalid_argument, cvi::requireDifferentFiles(path, path));
    const std::string respelled = (check::tempFolder() / "." / "same.png").string();
    CHECK_THROWS(std::invalid_argument, cvi::requireDifferentFiles(path, respelled));
}

TEST("requireDifferentFiles allows a different or new file") {
    const std::string first = check::tempFile("first.png");
    const std::string second = check::tempFile("second.png");
    cvi::save(first, noise());
    cvi::save(second, noise());
    cvi::requireDifferentFiles(first, second);
    cvi::requireDifferentFiles(first, check::tempFile("new.png"));
    cvi::requireDifferentFiles(check::tempFile("missing.png"), first);
}
