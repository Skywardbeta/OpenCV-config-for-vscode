# OpenCV C++ config for VS Code (Windows)

Open the folder, press **F5**, and your OpenCV program builds and runs in the debugger.

Needs OpenCV 5. Tested with OpenCV 5.1.0, GCC 16.2 and GDB 18.1 from MSYS2.

## Setup

1. Install [VS Code](https://code.visualstudio.com/) and its [C/C++ extension](https://marketplace.visualstudio.com/items?itemName=ms-vscode.cpptools).
2. Install [MSYS2](https://www.msys2.org/) in the default folder, `C:\msys64`.
3. Open **MSYS2 UCRT64** from the Start menu and update it. If the window closes, reopen it and run this again:

   ```bash
   pacman -Syu
   ```

4. Install the compiler, debugger, OpenCV, and the Qt package that OpenCV windows need:

   ```bash
   pacman -S --needed mingw-w64-ucrt-x86_64-{gcc,gdb,opencv,qt6-5compat}
   ```

5. Open this folder in VS Code. If MSYS2 is not in `C:\msys64`, change `opencv.toolchain` in `.vscode/settings.json`. That is the only path to edit.
6. Run the task **1. Check setup**. It builds and runs a small OpenCV program, and if anything is missing, it prints the command to install it.

## Run the demos

Open a file in `src/` and press **F5**. Press any key in the window, or close it, to quit.

| Program | Shows | Input |
| --- | --- | --- |
| `src/main.cpp` | Edges, with a threshold slider | An image |
| `src/shapes.cpp` | Boxes around detected shapes | An image |
| `src/webcam.cpp` | Camera or video, with an FPS counter | A video path, or a camera number (default `0`) |

To pass your own input, choose **Debug open file with an image** or **Debug open file with a video or camera** in the Run and Debug panel.

The image programs can also save the result without opening a window. They refuse to overwrite the input:

```powershell
./build/debug/main.exe assets/sample.jpg build/edges.png
./build/debug/shapes.exe assets/sample.jpg build/shapes.png
./build/debug/webcam.exe path/to/video.mp4
```

Build them first, and run them from a terminal that has `C:\msys64\ucrt64\bin` on `PATH`, such as MSYS2 UCRT64.

## Tasks

Press `Ctrl+Shift+P`, choose **Tasks: Run Task**, and pick one:

| Task | Does |
| --- | --- |
| **1. Check setup** | Checks the tools and OpenCV, then builds and runs a test program |
| **2. New program** | Creates `src/<name>.cpp` from the template and opens it |
| **3. Build open file (debug)** | Builds into `build/debug/`; also `Ctrl+Shift+B` |
| **4. Build open file (release)** | Builds an optimized program into `build/release/` |
| **5. Run open file** | Builds and runs without the debugger |
| **6. Build all programs** | Builds everything in `src/` |
| **7. Run tests** | Builds and runs the tests |
| **8. Verify everything** | Cleans, then runs every check that CI runs |
| **9. Clean** | Deletes `build/` |

Each `.cpp` file in `src/` is its own program. Only files in `src/` can be built with F5. Builds are skipped when nothing has changed.

## Modules

`#include "cv_interface.hpp"` gives you all of these, in the `cvi` namespace:

| Module | Contents |
| --- | --- |
| `cvi/io.hpp` | `load`, `save`, `requireDifferentFiles` |
| `cvi/filters.hpp` | `toGray`, `blur`, `edges`, `EdgeDetector`, `binarize`, `resizeToWidth` |
| `cvi/shapes.hpp` | `findShapes` |
| `cvi/draw.hpp` | `drawLabel`, `drawShapes` |
| `cvi/camera.hpp` | `Camera`, for cameras and video files |
| `cvi/window.hpp` | `Window`, with sliders; closes itself when it goes out of scope |
| `cvi/timer.hpp` | `Timer`, `FpsCounter` |
| `cvi/validate.hpp` | `requireImage`, `require8Bit` |

```cpp
#include "cv_interface.hpp"

int main() {
    cv::Mat image = cvi::load("assets/sample.jpg");
    cvi::drawShapes(image, cvi::findShapes(cvi::binarize(image)));
    cvi::save("build/shapes.png", image);
}
```

Invalid input throws `std::invalid_argument`. A file or camera that fails throws `std::runtime_error`.

To add a module, create `include/cvi/<name>.hpp`, include it in `cv_interface.hpp`, and add `tests/test_<name>.cpp`.

## Project layout

| Path | Purpose |
| --- | --- |
| `.vscode/` | Tasks, debugger, autocomplete and the toolchain path |
| `scripts/dev.ps1` | Every build, test and check; the tasks and CI call it |
| `config/opencv-libs.txt` | OpenCV libraries to link |
| `include/`, `src/`, `tests/` | Modules, programs and tests |
| `templates/` | Starting point for new programs |
| `.github/workflows/ci.yml` | Runs **8. Verify everything** on every push |

## Troubleshooting

| Problem | Fix |
| --- | --- |
| Anything fails to build or start | Run **1. Check setup** first. |
| `undefined reference to cv::...` | Add the module, such as `-lopencv_dnn`, to the top of `config/opencv-libs.txt`. |
| `Cannot read image` | Paths are relative to the project folder, not to `src/`. |
| `Only .cpp files in src/ can be built` | Switch to the program's tab before pressing F5. |
| A "C/C++ Runner" entry appears in `launch.json`, or `.vscode/` files change by themselves | The C/C++ Runner extension rewrites them. Disable it for this workspace, review `git diff .vscode`, and undo only its changes. |
