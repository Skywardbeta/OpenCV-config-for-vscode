# OpenCV C++ config for VS Code (Windows)

Open the folder, press **F5**, and your OpenCV program builds and runs in the debugger.

Needs OpenCV 5. Tested with OpenCV 5.1.0, GCC 16.2 and GDB 18.1 from MSYS2.

## Setup

1. Install [VS Code](https://code.visualstudio.com/) and its [C/C++ extension](https://marketplace.visualstudio.com/items?itemName=ms-vscode.cpptools).
2. Open this folder in VS Code. Press `Ctrl+Shift+P`, choose **Tasks: Run Task**, and run **0. Install toolchain**. It asks before each step, installs [MSYS2](https://www.msys2.org/) in `C:\msys64` from the official installer, checked against a pinned SHA-256 and signer, with GCC, GDB, OpenCV and Qt (about 1.6 GB), then runs **1. Check setup**.
3. Run **Developer: Reload Window**, then open a file in `src/` and press **F5**.

<details>
<summary>Install by hand instead</summary>

1. Install MSYS2 in `C:\msys64`.
2. Open **MSYS2 UCRT64** from the Start menu and run `pacman -Syu`. If the window closes, reopen it and run it again.
3. Run:

   ```bash
   pacman -S --needed mingw-w64-ucrt-x86_64-{gcc,gdb,opencv,qt6-5compat}
   ```

4. If MSYS2 is not in `C:\msys64`, set `opencv.toolchain` in `.vscode/settings.json` to its `ucrt64` folder.
5. Run the task **1. Check setup**.

</details>

### When something is wrong

**1. Check setup** lists each part as `[OK]`, `[FOUND]`, `[WARN]` or `[FAIL]`, explains the cause, and says what to run. It also saves `build/diagnostics.txt` to attach to a GitHub issue. Your user name, computer name and folder names are removed, but read it before posting. Never attach your own photos or webcam recordings; keep them in `captures/` or `recordings/`, which git ignores.

The scripts find the toolchain by themselves. They try `opencv.toolchain`, the `OPENCV_TOOLCHAIN` variable, `C:\msys64`, the MSYS2 installer's record, Scoop, Chocolatey and `PATH`, and use the first complete one: g++, gdb, and the headers, libraries and DLLs for every module in `config/opencv-libs.txt` and Qt. Another compiler, such as a separate MinGW, can stay installed. The debugger reads only `opencv.toolchain`, so Check setup tells you if that setting needs changing.

Autocomplete and red underlines come from `build/compile_commands.json`. Check setup and every build write it with the compiler and debug flags the build uses, leaving out `-Werror`.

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
| **0. Install toolchain** | Installs or updates MSYS2 and the packages, asking first |
| **1. Check setup** | Finds the toolchain, checks each part, and says what to fix |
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
| `scripts/setup.ps1` | Installs the toolchain; run only by **0. Install toolchain** |
| `assets/sample.jpg` | Sample image for the demos |
| `config/opencv-libs.txt` | OpenCV libraries to link |
| `include/`, `src/`, `tests/` | Modules, programs and tests |
| `templates/` | Starting point for new programs |
| `.github/workflows/ci.yml` | Runs **8. Verify everything** on every push |

## Troubleshooting

| Problem | Fix |
| --- | --- |
| Anything fails to build or start | Run **1. Check setup** first. |
| Red underlines under `#include <opencv2/...>` | Run **1. Check setup**, then **C/C++: Reset IntelliSense Database**. |
| `undefined reference to cv::...` | Add the module, such as `-lopencv_dnn`, to the top of `config/opencv-libs.txt`. |
| `Cannot read image` | Paths are relative to the project folder, not to `src/`. |
| `Only .cpp files in src/ can be built` | Switch to the program's tab before pressing F5. |
| A "C/C++ Runner" entry appears in `launch.json`, or `.vscode/` files change by themselves | The C/C++ Runner extension rewrites them. Disable it for this workspace, review `git diff .vscode`, and undo only its changes. |

## License

MIT. `assets/sample.jpg` was drawn with OpenCV for this project and uses the same license.
