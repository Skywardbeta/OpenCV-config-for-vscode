# OpenCV C++ config for VS Code (Windows)

A VS Code workspace for building, debugging and testing OpenCV 5 C++ programs on Windows with MSYS2 (tested with OpenCV 5.1.0, GCC 16.2, GDB 18.1).

## Setup

1. Install [VS Code](https://code.visualstudio.com/) and the [C/C++ extension](https://marketplace.visualstudio.com/items?itemName=ms-vscode.cpptools).
2. Open this folder, press `Ctrl+Shift+P`, choose **Tasks: Run Task**, and run **0. Install toolchain**. It installs [MSYS2](https://www.msys2.org/) in `C:\msys64` with GCC, GDB, OpenCV and Qt (about 1.6 GB), asking before each step. The installer is checked against a pinned SHA-256 and signer.
3. Run **Developer: Reload Window**, open a file in `src/` and press **F5**.

<details>
<summary>Manual install</summary>

1. Install MSYS2 in `C:\msys64`.
2. In **MSYS2 UCRT64**, run `pacman -Syu` (twice if the window closes), then:

   ```bash
   pacman -S --needed mingw-w64-ucrt-x86_64-{gcc,gdb,opencv,qt6-5compat}
   ```

3. If MSYS2 is elsewhere, set `opencv.toolchain` in `.vscode/settings.json` to its `ucrt64` folder.
4. Run **1. Check setup**.

</details>

### Diagnostics

**1. Check setup** marks each part `[OK]`, `[FOUND]`, `[WARN]` or `[FAIL]` and says what to fix. It saves `build/diagnostics.txt` for GitHub issues with your user name, computer name and folder names removed; read it before posting. Don't attach personal photos or recordings; keep them in `captures/` or `recordings/`, which git ignores.

The toolchain is found automatically. The first complete one wins, searched in this order: `opencv.toolchain`, `OPENCV_TOOLCHAIN`, `C:\msys64`, the MSYS2 installer record, Scoop, Chocolatey, `PATH`. Complete means g++, gdb, and the headers, libraries and DLLs for Qt and every module in `config/opencv-libs.txt`. The debugger reads only `opencv.toolchain`; Check setup tells you if it needs changing.

IntelliSense uses `build/compile_commands.json`, written by every build with the debug flags minus `-Werror`.

## Demos

Open a file in `src/` and press **F5**. Press any key or close the window to quit.

| Program | Shows | Input |
| --- | --- | --- |
| `src/main.cpp` | Edges with a threshold slider | Image |
| `src/shapes.cpp` | Boxes around detected shapes | Image |
| `src/webcam.cpp` | Camera or video with FPS | Video path or camera number (default `0`) |

For other input, use **Debug open file with an image** or **Debug open file with a video or camera** in Run and Debug. The image programs can also save to a file instead of showing a window (they won't overwrite the input):

```powershell
./build/debug/main.exe assets/sample.jpg build/edges.png
./build/debug/shapes.exe assets/sample.jpg build/shapes.png
./build/debug/webcam.exe path/to/video.mp4
```

Run these from a terminal with `C:\msys64\ucrt64\bin` on `PATH`, such as MSYS2 UCRT64.

## Tasks

| Task | Does |
| --- | --- |
| **0. Install toolchain** | Installs or updates MSYS2 and the packages |
| **1. Check setup** | Checks the toolchain and says what to fix |
| **2. New program** | Creates `src/<name>.cpp` from the template |
| **3. Build open file (debug)** | Builds into `build/debug/` (`Ctrl+Shift+B`) |
| **4. Build open file (release)** | Builds into `build/release/` |
| **5. Run open file** | Builds and runs without the debugger |
| **6. Build all programs** | Builds everything in `src/` |
| **7. Run tests** | Builds and runs the tests |
| **8. Verify everything** | Cleans and runs every CI check |
| **9. Clean** | Deletes `build/` |

Each `.cpp` in `src/` is a separate program. Unchanged programs are not rebuilt.

## Modules

`#include "cv_interface.hpp"` provides, in namespace `cvi`:

| Module | Contents |
| --- | --- |
| `cvi/io.hpp` | `load`, `save`, `requireDifferentFiles` |
| `cvi/filters.hpp` | `toGray`, `blur`, `edges`, `EdgeDetector`, `binarize`, `resizeToWidth` |
| `cvi/shapes.hpp` | `findShapes` |
| `cvi/draw.hpp` | `drawLabel`, `drawShapes` |
| `cvi/camera.hpp` | `Camera` for cameras and video files |
| `cvi/window.hpp` | `Window` with sliders, closed on scope exit |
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

Invalid input throws `std::invalid_argument`; file or camera failures throw `std::runtime_error`.

To add a module, create `include/cvi/<name>.hpp`, include it in `cv_interface.hpp`, and add `tests/test_<name>.cpp`.

## Layout

| Path | Purpose |
| --- | --- |
| `.vscode/` | Tasks, debugger, IntelliSense, toolchain path |
| `scripts/dev.ps1` | Builds, tests and checks, used by tasks and CI |
| `scripts/setup.ps1` | Toolchain installer |
| `assets/sample.jpg` | Sample image |
| `config/opencv-libs.txt` | OpenCV libraries to link |
| `include/`, `src/`, `tests/` | Modules, programs, tests |
| `templates/` | New program template |
| `.github/workflows/ci.yml` | Runs **8. Verify everything** on push |

## Troubleshooting

| Problem | Fix |
| --- | --- |
| Build or launch fails | Run **1. Check setup**. |
| Red underlines on `#include <opencv2/...>` | Run **1. Check setup**, then **C/C++: Reset IntelliSense Database**. |
| `undefined reference to cv::...` | Add the module (e.g. `-lopencv_dnn`) to the top of `config/opencv-libs.txt`. |
| `Cannot read image` | Paths are relative to the project folder, not `src/`. |
| `Only .cpp files in src/ can be built` | Switch to the program's tab before F5. |
| `.vscode/` files change by themselves | The C/C++ Runner extension rewrites them. Disable it for this workspace and undo its changes. |

## License

MIT, including `assets/sample.jpg`, which was made for this project.
