param(
    [Parameter(Mandatory)]
    [ValidateSet('check', 'new', 'build', 'run', 'build-all', 'build-tests', 'test', 'verify', 'clean')]
    [string]$Action,
    [string]$Toolchain = 'C:/msys64/ucrt64',
    [string]$Source,
    [ValidateSet('Debug', 'Release')]
    [string]$Mode = 'Debug',
    [string]$Name,
    [switch]$Strict
)

$ErrorActionPreference = 'Stop'
$root = [IO.Path]::GetFullPath([IO.Path]::Combine($PSScriptRoot, '..'))
Set-Location -LiteralPath $root
[Environment]::CurrentDirectory = $root
$env:PATH = "$Toolchain/bin;$env:PATH"
$compiler = "$Toolchain/bin/g++.exe"
$testProgram = 'build/tests/test_cvi.exe'
$sampleImage = 'assets/sample.jpg'

function Stop-WithError([string]$Message) {
    Write-Host "Error: $Message" -ForegroundColor Red
    exit 1
}

function Get-FullPath([string]$Path) {
    [IO.Path]::GetFullPath([IO.Path]::Combine($root, $Path))
}

function Get-RelativePath([string]$Path) {
    $Path.Substring($root.Length).TrimStart('\', '/').Replace('\', '/')
}

function Get-Files([string]$Folder, [string[]]$Extensions, [switch]$Recurse) {
    $path = Get-FullPath $Folder
    if (-not [IO.Directory]::Exists($path)) { return @() }
    $option = if ($Recurse) { 'AllDirectories' } else { 'TopDirectoryOnly' }
    @([IO.Directory]::GetFiles($path, '*', $option) |
            Where-Object { $Extensions -contains [IO.Path]::GetExtension($_) } |
            Sort-Object |
            ForEach-Object { Get-RelativePath $_ })
}

function Get-CompilerFlags([string]$BuildMode) {
    $flags = @('-std=c++17', '-Wall', '-Wextra', '-Iinclude', '-isystem', "$Toolchain/include/opencv5")
    if ($BuildMode -eq 'Release') { $flags += @('-O2', '-DNDEBUG') } else { $flags += @('-g', '-O0') }
    if ($Strict) { $flags += '-Werror' }
    $flags
}

function Get-BuildKey([string[]]$Sources, [string]$BuildMode) {
    @(
        "compiler: $(Get-FullPath $compiler)"
        "version: $(@(& $compiler --version)[0])"
        "flags: $((Get-CompilerFlags $BuildMode) -join ' ')"
        "sources: $($Sources -join ' ')"
        "libraries: $((Get-Content -LiteralPath 'config/opencv-libs.txt') -join ' ')"
    ) -join "`n"
}

function Get-Dependencies([string[]]$Sources, [string]$BuildMode) {
    $flags = Get-CompilerFlags $BuildMode
    $rules = (& $compiler @flags -MM @Sources) -join "`n"
    if ($LASTEXITCODE -ne 0) { return @() }
    $rules = $rules -replace '\\\r?\n', ' '
    @($rules -split '(?<!\\)\s+' |
            Where-Object { $_ -and -not $_.EndsWith(':') } |
            ForEach-Object { $_ -replace '\\ ', ' ' } |
            Sort-Object -Unique)
}

function Test-UpToDate([string]$Output, [string]$Manifest, [string]$Key) {
    $outputPath = Get-FullPath $Output
    $manifestPath = Get-FullPath $Manifest
    if (-not [IO.File]::Exists($outputPath) -or -not [IO.File]::Exists($manifestPath)) { return $false }
    $lines = [IO.File]::ReadAllLines($manifestPath)
    $keyLines = $Key -split "`n"
    if ($lines.Count -lt $keyLines.Count -or (($lines[0..($keyLines.Count - 1)]) -join "`n") -ne $Key) { return $false }
    $built = [IO.File]::GetLastWriteTimeUtc($outputPath)
    foreach ($file in $lines | Select-Object -Skip $keyLines.Count) {
        $path = Get-FullPath $file
        if (-not [IO.File]::Exists($path) -or [IO.File]::GetLastWriteTimeUtc($path) -gt $built) { return $false }
    }
    $true
}

function Build-Program([string[]]$Sources, [string]$Output, [string]$BuildMode) {
    $manifest = "$Output.manifest"
    $key = Get-BuildKey $Sources $BuildMode
    if (Test-UpToDate $Output $manifest $key) {
        Write-Host "Up to date: $Output"
        return
    }
    [void][IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName((Get-FullPath $Output)))
    Write-Host "Building $Output ($BuildMode)"
    $flags = Get-CompilerFlags $BuildMode
    & $compiler @flags @Sources -o $Output '@config/opencv-libs.txt'
    if ($LASTEXITCODE -ne 0) { Stop-WithError "Build failed: $Output" }
    $dependencies = @($Sources) + (Get-Dependencies $Sources $BuildMode) | Sort-Object -Unique
    [IO.File]::WriteAllLines((Get-FullPath $manifest), [string[]](@($key -split "`n") + $dependencies))
}

function Get-OutputPath([string]$SourcePath, [string]$BuildMode) {
    "build/$($BuildMode.ToLower())/$([IO.Path]::GetFileNameWithoutExtension($SourcePath)).exe"
}

function Resolve-ProgramSource {
    if (-not $Source) { Stop-WithError 'Open a .cpp file in src/ first.' }
    $full = Get-FullPath $Source
    $inSrc = [string]::Equals([IO.Path]::GetDirectoryName($full), (Get-FullPath 'src'), 'OrdinalIgnoreCase')
    if (-not $inSrc -or [IO.Path]::GetExtension($full) -ne '.cpp' -or -not [IO.File]::Exists($full)) {
        Stop-WithError "Only .cpp files in src/ can be built. The open file is $Source"
    }
    Get-RelativePath $full
}

function Build-AllPrograms([string]$BuildMode) {
    $sources = Get-Files src '.cpp'
    if (-not $sources) { Stop-WithError 'There are no .cpp files in src/.' }
    foreach ($file in $sources) { Build-Program @($file) (Get-OutputPath $file $BuildMode) $BuildMode }
}

function Build-Tests {
    Build-Program (Get-Files tests '.cpp') $testProgram 'Debug'
}

function Invoke-Tests {
    Build-Tests
    & (Get-FullPath $testProgram)
    if ($LASTEXITCODE -ne 0) { Stop-WithError 'Tests failed.' }
}

function Get-ProgramNameProblem([string]$ProgramName) {
    if ($ProgramName -notmatch '^[A-Za-z][A-Za-z0-9_-]*$') {
        return 'Start with a letter and use only letters, numbers, - and _.'
    }
    if ($ProgramName -match '^(CON|PRN|AUX|NUL|COM[1-9]|LPT[1-9])$') {
        return "$ProgramName is a reserved name on Windows."
    }
    $null
}

function New-Program {
    $problem = Get-ProgramNameProblem $Name
    if ($problem) { Stop-WithError $problem }
    $target = "src/$Name.cpp"
    if (Test-Path -LiteralPath $target) { Stop-WithError "$target already exists." }
    Copy-Item -LiteralPath 'templates/program.cpp' -Destination $target
    Write-Host "Created $target"
    if (Get-Command code -ErrorAction SilentlyContinue) { & code --reuse-window (Get-FullPath $target) }
}

function Remove-Tree([string]$Folder) {
    foreach ($entry in [IO.Directory]::GetFileSystemEntries($Folder)) {
        $attributes = [IO.File]::GetAttributes($entry)
        if ($attributes -band [IO.FileAttributes]::Directory) {
            # A link is removed without entering it, so nothing outside build/ is deleted.
            if (-not ($attributes -band [IO.FileAttributes]::ReparsePoint)) { Remove-Tree $entry }
            [IO.Directory]::Delete($entry, $false)
        } else {
            [IO.File]::SetAttributes($entry, [IO.FileAttributes]::Normal)
            [IO.File]::Delete($entry)
        }
    }
}

function Remove-BuildFolder {
    $build = Get-FullPath 'build'
    if (-not [IO.Directory]::Exists($build)) {
        Write-Host 'Nothing to clean.'
        return
    }
    if ([IO.File]::GetAttributes($build) -band [IO.FileAttributes]::ReparsePoint) {
        Stop-WithError "$build is a link, not a folder. Remove it by hand."
    }
    try {
        Remove-Tree $build
        [IO.Directory]::Delete($build, $false)
    } catch {
        Stop-WithError "Cannot delete build/. Close any running programs and try again. $($_.Exception.Message)"
    }
    Write-Host 'Deleted build/'
}

$probeCode = @'
#include <opencv2/core.hpp>
#include <opencv2/geometry.hpp>
#include <opencv2/highgui.hpp>
#include <opencv2/imgcodecs.hpp>
#include <opencv2/imgproc.hpp>
#include <opencv2/videoio.hpp>

#include <iostream>
#include <vector>

int main() {
    cv::Mat gray;
    cv::cvtColor(cv::Mat(8, 8, CV_8UC3, cv::Scalar::all(128)), gray, cv::COLOR_BGR2GRAY);
    std::vector<uchar> png;
    cv::imencode(".png", gray, png);
    cv::boundingRect(gray);
    cv::VideoCapture capture;
    std::cout << CV_VERSION_MAJOR << ' ' << CV_VERSION << ' ' << cv::getVersionString() << ' '
              << cv::currentUIFramework() << std::endl;
}
'@

function Test-Setup {
    if (-not [IO.Directory]::Exists($Toolchain)) {
        Stop-WithError "Toolchain folder not found: $Toolchain`nInstall MSYS2, or set opencv.toolchain in .vscode/settings.json to its ucrt64 folder."
    }
    $packages = [Collections.Generic.List[string]]::new()

    foreach ($tool in @(@('g++', 'gcc'), @('gdb', 'gdb'))) {
        $exe = "$Toolchain/bin/$($tool[0]).exe"
        if ([IO.File]::Exists($exe)) {
            Write-Host "OK       $(@(& $exe --version)[0])"
        } else {
            Write-Host "MISSING  $($tool[0])"
            $packages.Add($tool[1])
        }
    }

    $headers = "$Toolchain/include/opencv5/opencv2"
    if (-not [IO.Directory]::Exists($headers) -and [IO.Directory]::Exists("$Toolchain/include/opencv4")) {
        Stop-WithError 'Found OpenCV 4, but this project needs OpenCV 5. In MSYS2 UCRT64, run: pacman -Syu'
    }
    foreach ($library in Get-Content -LiteralPath 'config/opencv-libs.txt' | Where-Object { $_.Trim() }) {
        $module = $library.Trim() -replace '^-lopencv_', ''
        $found = [IO.File]::Exists("$headers/$module.hpp") -and
            [IO.File]::Exists("$Toolchain/lib/libopencv_$module.dll.a")
        Write-Host $(if ($found) { "OK       opencv_$module" } else { "MISSING  opencv_$module" })
        if (-not $found) { $packages.Add('opencv') }
    }

    if ([IO.File]::Exists("$Toolchain/bin/Qt6Core5Compat.dll")) {
        Write-Host 'OK       Qt for OpenCV windows'
    } else {
        Write-Host 'MISSING  Qt for OpenCV windows'
        $packages.Add('qt6-5compat')
    }

    if ($packages.Count) {
        $list = ($packages | Select-Object -Unique | ForEach-Object { "mingw-w64-ucrt-x86_64-$_" }) -join ' '
        Stop-WithError "Something is missing. In MSYS2 UCRT64, run:`n  pacman -S --needed $list"
    }

    [void][IO.Directory]::CreateDirectory((Get-FullPath 'build/check'))
    [IO.File]::WriteAllText((Get-FullPath 'build/check/probe.cpp'), $probeCode)
    Build-Program @('build/check/probe.cpp') 'build/check/probe.exe' 'Debug'
    $result = & (Get-FullPath 'build/check/probe.exe')
    if ($LASTEXITCODE -eq -1073741515) {
        Stop-WithError 'A DLL is missing. In MSYS2 UCRT64, run: pacman -S --needed mingw-w64-ucrt-x86_64-opencv mingw-w64-ucrt-x86_64-qt6-5compat'
    }
    if ($LASTEXITCODE -ne 0) { Stop-WithError "The OpenCV test program failed with exit code $LASTEXITCODE." }
    $major, $headerVersion, $libraryVersion, $ui = "$result".Split(' ')
    if ($major -ne '5') { Stop-WithError "This project needs OpenCV 5, but found $headerVersion." }
    if ($headerVersion -ne $libraryVersion) {
        Stop-WithError "OpenCV headers are $headerVersion but the library is $libraryVersion. Reinstall mingw-w64-ucrt-x86_64-opencv."
    }
    Write-Host "OK       OpenCV $libraryVersion builds and runs, windows use $ui"
    Write-Host "`nReady: $Toolchain" -ForegroundColor Green
}

function Get-ImageSize([string]$Path) {
    Add-Type -AssemblyName System.Drawing
    $image = [Drawing.Image]::FromFile((Get-FullPath $Path))
    try { "$($image.Width)x$($image.Height)" } finally { $image.Dispose() }
}

function Test-ImageOutput([string]$Program, [string]$Output) {
    & (Get-FullPath "build/release/$Program.exe") $sampleImage $Output | Out-Null
    if ($LASTEXITCODE -ne 0) { Stop-WithError "$Program.exe failed." }
    $expected = Get-ImageSize $sampleImage
    $size = Get-ImageSize $Output
    if ($size -ne $expected) { Stop-WithError "$Output is $size, expected $expected." }
    Write-Host "OK       $Program.exe wrote $Output"
}

function Invoke-Verify {
    $script:Strict = $true
    Remove-BuildFolder
    Test-Setup

    Write-Host "`nChecking that each header compiles on its own"
    foreach ($header in Get-Files include '.hpp' -Recurse) {
        $flags = Get-CompilerFlags 'Debug'
        & $compiler @flags -fsyntax-only -Wno-pragma-once-outside-header -x c++ $header
        if ($LASTEXITCODE -ne 0) { Stop-WithError "$header does not compile on its own." }
    }

    Build-AllPrograms 'Debug'
    Build-AllPrograms 'Release'
    Build-Program @('templates/program.cpp') 'build/verify/program.exe' 'Debug'
    Invoke-Tests

    Write-Host "`nChecking the programs from the command line"
    Test-ImageOutput 'main' 'build/verify/edges.png'
    Test-ImageOutput 'shapes' 'build/verify/shapes.png'
    $copy = 'build/verify/input.jpg'
    Copy-Item -LiteralPath $sampleImage -Destination $copy
    $before = (Get-FileHash -LiteralPath $copy).Hash
    Write-Host 'Expecting an overwrite error:'
    & (Get-FullPath 'build/release/main.exe') $copy $copy
    $code = $LASTEXITCODE
    if ($code -ne 1 -or (Get-FileHash -LiteralPath $copy).Hash -ne $before) {
        Stop-WithError "main.exe did not refuse to overwrite its input (exit code $code)."
    }
    Write-Host 'OK       main.exe refuses to overwrite its input'

    foreach ($bad in 'CON', 'nul', 'Com1', '1st', 'my program', '../escape', '') {
        if (-not (Get-ProgramNameProblem $bad)) { Stop-WithError "Program name '$bad' was accepted." }
    }
    if (Get-ProgramNameProblem 'my_tool-2') { Stop-WithError "Program name 'my_tool-2' was rejected." }
    Write-Host 'OK       program names are checked'

    Write-Host "`nAll checks passed" -ForegroundColor Green
}

switch ($Action) {
    'check' { Test-Setup }
    'new' { New-Program }
    'build' {
        $file = Resolve-ProgramSource
        Build-Program @($file) (Get-OutputPath $file $Mode) $Mode
    }
    'run' {
        $file = Resolve-ProgramSource
        $output = Get-OutputPath $file 'Debug'
        Build-Program @($file) $output 'Debug'
        & (Get-FullPath $output)
        exit $LASTEXITCODE
    }
    'build-all' { Build-AllPrograms $Mode }
    'build-tests' { Build-Tests }
    'test' { Invoke-Tests }
    'verify' { Invoke-Verify }
    'clean' { Remove-BuildFolder }
}

exit 0
