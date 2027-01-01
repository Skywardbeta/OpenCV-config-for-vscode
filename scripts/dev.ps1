param(
    [Parameter(Mandatory)]
    [ValidateSet('check', 'new', 'build', 'run', 'build-all', 'build-tests', 'test', 'verify', 'clean')]
    [string]$Action,
    [string]$Toolchain,
    [string]$Source,
    [ValidateSet('Debug', 'Release')]
    [string]$Mode = 'Debug',
    [string]$Name,
    [switch]$Strict
)

$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'vscode-settings.ps1')
$root = [IO.Path]::GetFullPath([IO.Path]::Combine($PSScriptRoot, '..'))
Set-Location -LiteralPath $root
[Environment]::CurrentDirectory = $root
$defaultToolchain = 'C:/msys64/ucrt64'
$modules = @(Get-Content -LiteralPath 'config/opencv-libs.txt' | Where-Object { $_.Trim() } |
        ForEach-Object { $_.Trim() -replace '^-lopencv_', '' })
$testProgram = 'build/tests/test_cvi.exe'
$sampleImage = 'assets/sample.jpg'
$packageList = 'mingw-w64-ucrt-x86_64-{gcc,gdb,opencv,qt6-5compat}'
$installHint = "Run the task '0. Install toolchain', or follow the manual steps in README.md."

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

function ConvertTo-ToolchainPath([string]$Path) {
    if (-not $Path) { return $null }
    try { [IO.Path]::GetFullPath($Path.Trim('"')).TrimEnd('\', '/').Replace('\', '/') } catch { $null }
}

function Test-ToolchainParts([string]$Path) {
    if (-not [IO.Directory]::Exists($Path)) { return [pscustomobject]@{ Problem = 'does not exist'; Packages = @() } }
    $hasCompiler = [IO.File]::Exists("$Path/bin/g++.exe")
    $hasOpenCV = [IO.Directory]::Exists("$Path/include/opencv5/opencv2")
    $missing = [Collections.Generic.List[string]]::new()
    $packages = [Collections.Generic.List[string]]::new()
    if (-not $hasCompiler) { $missing.Add('g++'); $packages.Add('gcc') }
    if (-not [IO.File]::Exists("$Path/bin/gdb.exe")) { $missing.Add('gdb'); $packages.Add('gdb') }
    $dlls = if ([IO.Directory]::Exists("$Path/bin")) { [IO.Directory]::GetFiles("$Path/bin", 'libopencv_*.dll') } else { @() }
    foreach ($module in $modules) {
        $complete = [IO.File]::Exists("$Path/include/opencv5/opencv2/$module.hpp") -and
            [IO.File]::Exists("$Path/lib/libopencv_$module.dll.a") -and
            ($dlls | Where-Object { [IO.Path]::GetFileName($_) -like "libopencv_$module-*.dll" })
        if (-not $complete) { $missing.Add("opencv_$module"); $packages.Add('opencv') }
    }
    if (-not [IO.File]::Exists("$Path/bin/Qt6Core5Compat.dll")) { $missing.Add('Qt6Core5Compat.dll'); $packages.Add('qt6-5compat') }

    $problem = if (-not $missing.Count) {
        $null
    } elseif (-not $hasOpenCV -and [IO.Directory]::Exists("$Path/include/opencv4")) {
        'has OpenCV 4, but this project needs OpenCV 5'
    } elseif ($hasCompiler -and -not $hasOpenCV) {
        'has g++ but no OpenCV 5'
    } elseif (-not $hasCompiler -and -not $hasOpenCV) {
        'has no g++ or OpenCV 5'
    } else {
        "is missing $(@($missing | Select-Object -Unique) -join ', ')"
    }
    [pscustomobject]@{ Problem = $problem; Packages = @($packages | Select-Object -Unique) }
}

function Get-SettingToolchain {
    ConvertTo-ToolchainPath (Get-VSCodeSetting (Get-FullPath '.vscode/settings.json') 'opencv.toolchain')
}

function Find-Toolchain([string]$Configured, [string]$ConfiguredSource = 'opencv.toolchain setting') {
    $candidates = [Collections.Generic.List[object]]::new()
    $seen = @{}
    $add = {
        param([string]$Path, [string]$From)
        $full = ConvertTo-ToolchainPath $Path
        if (-not $full -or $seen.ContainsKey($full.ToLower())) { return }
        $seen[$full.ToLower()] = $true
        $parts = Test-ToolchainParts $full
        $candidates.Add([pscustomobject]@{ Path = $full; Source = $From; Problem = $parts.Problem; Packages = $parts.Packages })
    }

    & $add $Configured $ConfiguredSource
    & $add $env:OPENCV_TOOLCHAIN 'OPENCV_TOOLCHAIN variable'
    & $add $defaultToolchain 'default MSYS2 folder'
    foreach ($key in 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Uninstall\*',
        'HKLM:\Software\Microsoft\Windows\CurrentVersion\Uninstall\*') {
        foreach ($entry in @(Get-ItemProperty -Path $key -ErrorAction SilentlyContinue)) {
            if ($entry.DisplayName -like 'MSYS2*' -and $entry.InstallLocation) {
                & $add "$($entry.InstallLocation)/ucrt64" 'MSYS2 installer record'
            }
        }
    }
    & $add "$env:USERPROFILE/scoop/apps/msys2/current/ucrt64" 'Scoop'
    & $add 'C:/tools/msys64/ucrt64' 'Chocolatey'
    foreach ($folder in @($env:PATH -split ';' | Where-Object { $_.Trim() })) {
        try {
            $folder = $folder.Trim().Trim('"').TrimEnd('\', '/')
            if ([IO.File]::Exists("$folder/g++.exe")) {
                & $add ([IO.Path]::GetDirectoryName($folder)) 'PATH'
            } elseif ([IO.File]::Exists("$folder/msys-2.0.dll")) {
                & $add "$folder/../../ucrt64" 'PATH'
            }
        } catch {}
    }

    [pscustomobject]@{
        Selected = $candidates | Where-Object { -not $_.Problem } | Select-Object -First 1
        Candidates = $candidates
    }
}

$configuredSource = 'opencv.toolchain setting'
if (-not $PSBoundParameters.ContainsKey('Toolchain')) {
    $Toolchain = Get-SettingToolchain
} elseif ((ConvertTo-ToolchainPath $Toolchain) -ne (Get-SettingToolchain)) {
    $configuredSource = '-Toolchain'
}
$discovery = Find-Toolchain $Toolchain $configuredSource
$Toolchain = if ($discovery.Selected) { $discovery.Selected.Path } else { $null }
if ($Toolchain) { $env:PATH = "$Toolchain/bin;$env:PATH" }
$compiler = "$Toolchain/bin/g++.exe"

function Get-CompilerFlags([string]$BuildMode) {
    $flags = @('-std=c++17', '-Wall', '-Wextra', '-Iinclude', '-isystem', "$Toolchain/include/opencv5")
    if ($BuildMode -eq 'Release') { $flags += @('-O2', '-DNDEBUG') } else { $flags += @('-g', '-O0') }
    if ($Strict) { $flags += '-Werror' }
    $flags
}

function Write-CompileCommands {
    $directory = $root.Replace('\', '/')
    $flags = @(Get-CompilerFlags 'Debug' | Where-Object { $_ -ne '-Werror' })
    $files = @(Get-Files src '.cpp') + @(Get-Files tests '.cpp') + @(Get-Files templates '.cpp') +
        @(Get-Files include '.hpp' -Recurse)
    $entries = @(foreach ($file in $files) {
            [ordered]@{
                directory = $directory
                file = "$directory/$file"
                arguments = @($compiler) + $flags + @('-c', $file)
            }
        })
    $json = ConvertTo-Json -InputObject $entries -Depth 4
    $path = Get-FullPath 'build/compile_commands.json'
    if ([IO.File]::Exists($path) -and [IO.File]::ReadAllText($path) -eq $json) { return }
    [void][IO.Directory]::CreateDirectory((Get-FullPath 'build'))
    [IO.File]::WriteAllText($path, $json)
}

function Show-ToolchainNotice {
    $configured = $discovery.Candidates | Where-Object { $_.Source -eq $configuredSource } | Select-Object -First 1
    if (-not $configured -or -not $configured.Problem) { return }
    Write-Host "Note: opencv.toolchain is $($configured.Path), which $($configured.Problem)." -ForegroundColor Yellow
    Write-Host "      Using $Toolchain ($($discovery.Selected.Source)) instead. Set opencv.toolchain in" -ForegroundColor Yellow
    Write-Host "      .vscode/settings.json to $Toolchain so the debugger uses it too." -ForegroundColor Yellow
}

function Initialize-Toolchain([switch]$NoWrite) {
    if (-not $Toolchain) {
        Stop-WithError "No MSYS2 UCRT64 toolchain with OpenCV 5 was found.`nRun the task '1. Check setup' to see why. $installHint"
    }
    Show-ToolchainNotice
    if (-not $NoWrite) { Write-CompileCommands }
}

function Get-BuildKey([string[]]$Sources, [string]$BuildMode) {
    @(
        "compiler: $compiler"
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
    if ($Toolchain) { Write-CompileCommands }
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

function Write-Result([string]$Status, [string]$Text) {
    $color = @{ OK = 'Green'; FOUND = 'Cyan'; WARN = 'Yellow'; FAIL = 'Red' }[$Status]
    $label = "[$Status]".PadRight(8)
    Write-Host $label -ForegroundColor $color -NoNewline
    Write-Host $Text
    $script:report.Add("$label$Text")
    if ($Status -eq 'FAIL') { $script:failed = $true }
}

function Add-Diagnosis([string]$Text) { $script:diagnosis.Add($Text) }

function Add-Advice([string]$Text) {
    if (-not $script:advice.Contains($Text)) { $script:advice.Add($Text) }
}

function Get-VSCodeExtensions {
    $folders = @("$env:USERPROFILE/.vscode/extensions", "$env:USERPROFILE/.vscode-insiders/extensions")
    if ($env:VSCODE_EXTENSIONS) { $folders = @($env:VSCODE_EXTENSIONS) + $folders }
    foreach ($folder in $folders) {
        if (-not [IO.Directory]::Exists($folder)) { continue }
        $removed = try { (Read-JsoncFile "$folder/.obsolete").PSObject.Properties.Name } catch { @() }
        [IO.Directory]::GetDirectories($folder) | ForEach-Object { [IO.Path]::GetFileName($_) } |
            Where-Object { $removed -notcontains $_ }
    }
}

function Protect-Text([string]$Text) {
    foreach ($pair in @(@($env:USERPROFILE, '~'), @($env:USERNAME, '<user>'), @($env:COMPUTERNAME, '<computer>'))) {
        if (-not $pair[0]) { continue }
        foreach ($form in $pair[0], $pair[0].Replace('\', '/')) {
            $Text = [regex]::Replace($Text, [regex]::Escape($form), $pair[1], 'IgnoreCase')
        }
    }
    $shorten = [Text.RegularExpressions.MatchEvaluator] {
        param($Match)
        $path = $Match.Value.Replace('\', '/')
        if ($path -match '^(C:/msys64|C:/tools/msys64|~/scoop/apps/msys2)(/|$)') { return $path }
        "<folder>/$(@($path.Split('/') | Where-Object { $_ })[-1])"
    }
    $path = '(?<![\w<])(?:[A-Za-z]:|~)[\\/][^\r\n",()]*?(?=\s\(|[\r\n",()]|\.?[ \t]*$)'
    [regex]::Replace($Text, $path, $shorten, 'Multiline')
}

function Test-Redaction {
    $sample = @(
        "[FOUND] D:/Team X/Bob's tools/ucrt64 (PATH) has no g++ or OpenCV 5"
        "  Found $env:USERPROFILE\My Projects\mingw64, which has g++ but no OpenCV 5."
        "[OK]    MSYS2 UCRT64 toolchain: C:/msys64/ucrt64 (default MSYS2 folder) on $env:COMPUTERNAME"
    ) -join "`n"
    $clean = Protect-Text $sample
    $leaked = @('Team X', "Bob's", 'My Projects', $env:USERNAME, $env:COMPUTERNAME) | Where-Object { $_ -and $clean.Contains($_) }
    if ($leaked.Count -or -not $clean.Contains('C:/msys64/ucrt64') -or -not $clean.Contains('<folder>/mingw64')) {
        Stop-WithError "The diagnostics report is not redacted correctly:`n$clean"
    }
    Write-Host 'OK       diagnostics reports hide user, computer and folder names'
}

function Test-NoPersonalPaths {
    if ((& cmd /c 'git rev-parse --is-inside-work-tree 2>nul') -ne 'true') {
        Write-Host 'SKIP     personal path check needs a git checkout'
        return
    }
    $found = @(& git grep --cached -I -n -i -E '[a-z]:[\\/]+users[\\/]+[^\\/"]+|/hom[e]/[^/"]+/')
    if ($found.Count) {
        Stop-WithError "Files to be committed contain a personal folder path:`n$($found -join "`n")"
    }
    Write-Host 'OK       no personal folder paths in files to be committed'
}

function Complete-Diagnostics {
    if ($script:failed -and $script:diagnosis.Count) {
        Write-Host "`nDiagnosis" -ForegroundColor Red
        foreach ($line in $script:diagnosis) { Write-Host "  $line" }
    }
    if ($script:advice.Count) {
        Write-Host "`nRecommended action" -ForegroundColor Yellow
        foreach ($line in $script:advice) { Write-Host "  - $line" }
    }

    $lines = @(
        'OpenCV environment diagnostics'
        "Windows:    $([Environment]::OSVersion.VersionString)"
        "PowerShell: $($PSVersionTable.PSVersion)"
        ''
    ) + $script:report
    if ($script:diagnosis.Count) { $lines += @('', 'Diagnosis') + @($script:diagnosis | ForEach-Object { "  $_" }) }
    if ($script:advice.Count) { $lines += @('', 'Recommended action') + @($script:advice | ForEach-Object { "  - $_" }) }
    [void][IO.Directory]::CreateDirectory((Get-FullPath 'build'))
    [IO.File]::WriteAllText((Get-FullPath 'build/diagnostics.txt'), (Protect-Text ($lines -join "`r`n")) + "`r`n")
    Write-Host "`nReport for GitHub issues: build/diagnostics.txt"
    Write-Host 'Your user name, computer name and folder names are removed. Read it before posting anyway.'

    if (-not $script:failed) { Write-Host "`nReady: $Toolchain" -ForegroundColor Green }
    -not $script:failed
}

function Get-ToolchainDescription($Candidate) {
    if ($Candidate.Problem -ne 'has g++ but no OpenCV 5') { return $Candidate.Problem }
    $version = try { @(& "$($Candidate.Path)/bin/g++.exe" -dumpversion)[0] } catch { '' }
    "has g++ $version but no OpenCV 5"
}

function Test-MissingToolchain {
    $found = @($discovery.Candidates | Where-Object { $_.Problem -ne 'does not exist' })
    $msys = $found | Where-Object { [IO.File]::Exists("$($_.Path)/../usr/bin/pacman.exe") } | Select-Object -First 1
    $other = $found | Where-Object { $_.Problem -ne 'has no g++ or OpenCV 5' } | Select-Object -First 1
    if ($msys) {
        $msysRoot = ConvertTo-ToolchainPath "$($msys.Path)/.."
        $list = ($msys.Packages | ForEach-Object { "mingw-w64-ucrt-x86_64-$_" }) -join ' '
        Add-Diagnosis "MSYS2 is installed at $msysRoot, but its UCRT64 environment $($msys.Problem)."
        Add-Advice "Open MSYS2 UCRT64 and run: pacman -Syu, then pacman -S --needed $list"
    } elseif ($other) {
        Add-Diagnosis "Found $($other.Path), which $(Get-ToolchainDescription $other)."
        Add-Diagnosis 'This project needs MSYS2 UCRT64 with OpenCV 5. The other compiler can stay installed.'
    } else {
        Add-Diagnosis 'No C++ compiler with OpenCV 5 was found.'
    }
    Add-Advice $installHint
    Add-Advice 'If MSYS2 is installed somewhere else, set opencv.toolchain in .vscode/settings.json to its ucrt64 folder.'
}

function Test-Setup {
    $script:report = [Collections.Generic.List[string]]::new()
    $script:diagnosis = [Collections.Generic.List[string]]::new()
    $script:advice = [Collections.Generic.List[string]]::new()
    $script:failed = $false
    Write-Host "OpenCV environment diagnostics`n"

    $os = [Environment]::OSVersion.Version
    if ([Environment]::Is64BitOperatingSystem) {
        Write-Result OK "Windows x64 ($os)"
    } else {
        Write-Result FAIL "Windows is 32-bit ($os)"
        Add-Diagnosis 'MSYS2 UCRT64 needs 64-bit Windows.'
    }

    $inEditor = $env:CI -ne 'true'
    if ($inEditor) {
        $extensions = @(Get-VSCodeExtensions)
        $cpptools = $extensions | Where-Object { $_ -like 'ms-vscode.cpptools-[0-9]*' } | Sort-Object | Select-Object -Last 1
        if ($cpptools) {
            Write-Result OK "VS Code C/C++ extension ($cpptools)"
        } else {
            Write-Result WARN 'VS Code C/C++ extension not found'
            Add-Advice 'In VS Code, install the C/C++ extension (ms-vscode.cpptools).'
        }
        if ($extensions | Where-Object { $_ -like 'franneck94.c-cpp-runner-*' }) {
            Write-Result WARN 'C/C++ Runner extension is installed; when enabled it rewrites files in .vscode/'
            Add-Advice 'Disable the C/C++ Runner extension for this workspace.'
        }
    }

    if ($discovery.Selected) {
        Write-Result OK "MSYS2 UCRT64 toolchain: $Toolchain ($($discovery.Selected.Source))"
    } else {
        Write-Result FAIL 'No MSYS2 UCRT64 toolchain with OpenCV 5'
    }
    foreach ($candidate in $discovery.Candidates) {
        if ($candidate -eq $discovery.Selected) { continue }
        $missing = $candidate.Problem -eq 'does not exist'
        if ($missing -and $candidate.Source -notin $configuredSource, 'OPENCV_TOOLCHAIN variable') { continue }
        $status = if ($missing) { 'WARN' } else { 'FOUND' }
        Write-Result $status "$($candidate.Path) ($($candidate.Source)) $(Get-ToolchainDescription $candidate)"
    }
    if (-not $discovery.Selected) {
        Test-MissingToolchain
        return Complete-Diagnostics
    }

    Write-Result OK "$(@(& $compiler --version)[0])"
    Write-Result OK "$(@(& "$Toolchain/bin/gdb.exe" --version)[0])"
    Write-Result OK "OpenCV headers, libraries and DLLs: $($modules -join ', ')"
    Write-Result OK 'Qt runtime for OpenCV windows'

    Write-CompileCommands
    Write-Result OK 'IntelliSense compile commands: build/compile_commands.json'
    if ($inEditor) {
        $setting = Get-SettingToolchain
        if ($setting -eq $Toolchain) {
            Write-Result OK 'opencv.toolchain matches, so the debugger finds gdb and the DLLs'
        } else {
            Write-Result WARN "opencv.toolchain is $setting, so the debugger cannot find gdb and the DLLs"
            Add-Advice "Set opencv.toolchain in .vscode/settings.json to `"$Toolchain`", then run Developer: Reload Window."
        }
    }

    [void][IO.Directory]::CreateDirectory((Get-FullPath 'build/check'))
    [IO.File]::WriteAllText((Get-FullPath 'build/check/probe.cpp'), $probeCode)
    $flags = Get-CompilerFlags 'Debug'
    & $compiler @flags 'build/check/probe.cpp' -o 'build/check/probe.exe' '@config/opencv-libs.txt' | Out-Host
    if ($LASTEXITCODE -ne 0) {
        Write-Result FAIL 'A small OpenCV program does not build'
        Add-Diagnosis 'The compiler output above shows why.'
        Add-Advice "Reinstall the packages. Open MSYS2 UCRT64 and run: pacman -S $packageList"
        return Complete-Diagnostics
    }
    $result = & (Get-FullPath 'build/check/probe.exe')
    $code = $LASTEXITCODE
    $major, $headerVersion, $libraryVersion, $ui = "$result".Split(' ')
    if ($code -eq -1073741515) {
        Write-Result FAIL 'The OpenCV test program cannot start because a DLL is missing'
        Add-Advice "Open MSYS2 UCRT64 and run: pacman -S --needed $packageList"
    } elseif ($code -ne 0) {
        Write-Result FAIL "The OpenCV test program failed with exit code $code"
    } elseif ($major -ne '5') {
        Write-Result FAIL "This project needs OpenCV 5, but found $headerVersion"
        Add-Advice 'Open MSYS2 UCRT64 and run: pacman -Syu'
    } elseif ($headerVersion -ne $libraryVersion) {
        Write-Result FAIL "OpenCV headers are $headerVersion but the library is $libraryVersion"
        Add-Advice 'Open MSYS2 UCRT64 and run: pacman -S mingw-w64-ucrt-x86_64-opencv'
    } else {
        Write-Result OK "OpenCV $libraryVersion builds and runs; windows use $ui"
    }
    Complete-Diagnostics
}

function Get-ImageSize([string]$Path) {
    Add-Type -AssemblyName System.Drawing
    $image = [Drawing.Image]::FromFile((Get-FullPath $Path))
    try { "$($image.Width)x$($image.Height)" } finally { $image.Dispose() }
}

function Test-ImageOutput([string]$Program, [string]$Output) {
    $printed = & (Get-FullPath "build/release/$Program.exe") $sampleImage $Output
    if ($LASTEXITCODE -ne 0) { Stop-WithError "$Program.exe failed." }
    $expected = Get-ImageSize $sampleImage
    $size = Get-ImageSize $Output
    if ($size -ne $expected) { Stop-WithError "$Output is $size, expected $expected." }
    Write-Host "OK       $Program.exe wrote $Output"
    "$printed"
}

function New-FakeToolchain([string]$Folder, [string[]]$Files) {
    $path = Get-FullPath "build/verify/$Folder"
    foreach ($file in $Files) {
        [void][IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName("$path/$file"))
        if (-not $file.EndsWith('/')) { [IO.File]::WriteAllText("$path/$file", '') }
    }
    $path
}

function Test-Fallback([string]$Configured, [string]$ExpectedProblem, [string[]]$Mentions = @()) {
    $result = Find-Toolchain $Configured
    $first = $result.Candidates[0]
    $unmentioned = @($Mentions | Where-Object { ", $($first.Problem -replace '^is missing ', '')," -notlike "*, $_,*" })
    if ($first.Problem -notlike $ExpectedProblem -or $unmentioned.Count) {
        Stop-WithError "$Configured was reported as '$($first.Problem)', expected '$ExpectedProblem' naming $($Mentions -join ', ')."
    }
    if ($result.Selected.Path -ne $Toolchain -or $result.Selected.Source -ne 'OPENCV_TOOLCHAIN variable') {
        Stop-WithError "Discovery chose $($result.Selected.Path) ($($result.Selected.Source)) instead of OPENCV_TOOLCHAIN."
    }
}

function Test-Discovery {
    $saved = $env:OPENCV_TOOLCHAIN
    try {
        $env:OPENCV_TOOLCHAIN = $Toolchain
        Test-Fallback (New-FakeToolchain 'other-compiler' @('bin/g++.exe')) 'has g++ but no OpenCV 5'
        $partial = New-FakeToolchain 'partial' @('bin/g++.exe', 'bin/gdb.exe', 'include/opencv5/opencv2/',
            'lib/libopencv_core.dll.a', 'bin/Qt6Core5Compat.dll')
        Test-Fallback $partial 'is missing *' @($modules | ForEach-Object { "opencv_$_" })
        Test-Fallback (Get-FullPath 'build/verify/missing') 'does not exist'
    } finally {
        $env:OPENCV_TOOLCHAIN = $saved
    }
    Write-Host 'OK       toolchain discovery skips missing and incomplete folders'
}

function Test-Settings {
    $folder = Get-FullPath 'build/verify/settings'
    [void][IO.Directory]::CreateDirectory($folder)
    $cases = @(
        @("{`n    // note`n    `"opencv.toolchain`": `"C:/old`",`n    `"a`": `"x//y`",`n}`n", '// note'),
        @("{`n    `"[cpp]`": { `"opencv.toolchain`": `"inner`" }`n}`n", '"inner"'),
        @('{}', ''),
        @('', ''),
        @("// only a comment`n/* and another */`n", "// only a comment`n/* and another */"),
        @("{`n    `"opencv.toolchain`" /* a */ : // b`n        `"C:/old`"`n}`n", "`"opencv.toolchain`" /* a */ : // b")
    )
    for ($i = 0; $i -lt $cases.Count; $i++) {
        $file = "$folder/$i.json"
        [IO.File]::WriteAllText($file, $cases[$i][0])
        $ok = Set-VSCodeSetting $file 'opencv.toolchain' 'D:/tools/ucrt64'
        $text = [IO.File]::ReadAllText($file)
        if (-not $ok -or (Get-VSCodeSetting $file 'opencv.toolchain') -ne 'D:/tools/ucrt64' -or -not $text.Contains($cases[$i][1])) {
            Stop-WithError "Setting opencv.toolchain failed for settings case $i."
        }
    }
    $missing = "$folder/new/settings.json"
    if (-not (Set-VSCodeSetting $missing 'opencv.toolchain' 'D:/x') -or (Get-VSCodeSetting $missing 'opencv.toolchain') -ne 'D:/x') {
        Stop-WithError 'Setting opencv.toolchain failed when settings.json was missing.'
    }
    $invalid = "$folder/invalid.json"
    [IO.File]::WriteAllText($invalid, '{ "a": }')
    if ((Set-VSCodeSetting $invalid 'opencv.toolchain' 'D:/x') -or [IO.File]::ReadAllText($invalid) -ne '{ "a": }') {
        Stop-WithError 'An invalid settings.json was changed.'
    }
    Write-Host 'OK       opencv.toolchain is read and written in settings.json with comments'
}

function Invoke-Verify {
    $script:Strict = $true
    Remove-BuildFolder
    if (-not (Test-Setup)) { exit 1 }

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
    [void](Test-ImageOutput 'main' 'build/verify/edges.png')
    $printed = Test-ImageOutput 'shapes' 'build/verify/shapes.png'
    if ($printed -notmatch '^6 shapes ') { Stop-WithError "shapes.exe should find 6 shapes in the sample, but printed: $printed" }
    Write-Host 'OK       shapes.exe finds the 6 shapes in the sample'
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
    Test-Discovery
    Test-Settings
    Test-Redaction
    Test-NoPersonalPaths

    Write-Host "`nAll checks passed" -ForegroundColor Green
}

switch ($Action) {
    'check' { if (-not (Test-Setup)) { exit 1 } }
    'new' { New-Program }
    'build' {
        Initialize-Toolchain
        $file = Resolve-ProgramSource
        Build-Program @($file) (Get-OutputPath $file $Mode) $Mode
    }
    'run' {
        Initialize-Toolchain
        $file = Resolve-ProgramSource
        $output = Get-OutputPath $file 'Debug'
        Build-Program @($file) $output 'Debug'
        & (Get-FullPath $output)
        exit $LASTEXITCODE
    }
    'build-all' {
        Initialize-Toolchain
        Build-AllPrograms $Mode
    }
    'build-tests' {
        Initialize-Toolchain
        Build-Tests
    }
    'test' {
        Initialize-Toolchain
        Invoke-Tests
    }
    'verify' {
        Initialize-Toolchain -NoWrite
        Invoke-Verify
    }
    'clean' { Remove-BuildFolder }
}

exit 0
