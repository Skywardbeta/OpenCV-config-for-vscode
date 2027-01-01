param(
    [string]$MsysRoot = 'C:/msys64',
    [switch]$Yes
)

$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'vscode-settings.ps1')
$root = [IO.Path]::GetFullPath([IO.Path]::Combine($PSScriptRoot, '..'))
$settingsFile = Join-Path $root '.vscode/settings.json'
$MsysRoot = [IO.Path]::GetFullPath($MsysRoot).TrimEnd('\', '/').Replace('\', '/')
$toolchain = "$MsysRoot/ucrt64"
$bash = "$MsysRoot/usr/bin/bash.exe"
$installer = @{
    Url = 'https://github.com/msys2/msys2-installer/releases/download/2026-12-16/msys2-x86_64-20261216.exe'
    Sha256 = '1d2718a8800fc9d4c8a366118d45ff522d642021b41b47874cdd62fe436886e1'
    Signer = 'CN=Christoph Reiter, O=Christoph Reiter, L=Graz, C=AT'
}
$packages = @('gcc', 'gdb', 'opencv', 'qt6-5compat') | ForEach-Object { "mingw-w64-ucrt-x86_64-$_" }

function Stop-WithError([string]$Message) {
    Write-Host "Error: $Message" -ForegroundColor Red
    exit 1
}

function Confirm-Step([string]$Question) {
    if ($Yes) { return $true }
    (Read-Host "$Question [y/N]") -match '^(y|yes)$'
}

function Invoke-Pacman([string]$Arguments) {
    $env:MSYSTEM = 'UCRT64'
    $env:CHERE_INVOKING = '1'
    & $bash -lc "pacman $Arguments" | Out-Host
    $LASTEXITCODE
}

function Install-Msys2 {
    $folder = Join-Path ([IO.Path]::GetTempPath()) "msys2-setup-$([guid]::NewGuid())"
    [void][IO.Directory]::CreateDirectory($folder)
    try {
        $file = Join-Path $folder ([IO.Path]::GetFileName($installer.Url))
        Write-Host "Downloading $($installer.Url)"
        & curl.exe -fL --retry 3 -o $file $installer.Url
        if ($LASTEXITCODE -ne 0) { Stop-WithError 'The download failed. Check the internet connection and try again.' }
        $hash = (Get-FileHash -LiteralPath $file -Algorithm SHA256).Hash
        if ($hash -ne $installer.Sha256) { Stop-WithError "The installer's SHA-256 is $hash, not the expected one, so it was not run." }
        $signature = Get-AuthenticodeSignature -FilePath $file
        if ($signature.Status -ne 'Valid' -or $signature.SignerCertificate.Subject -ne $installer.Signer) {
            $signer = if ($signature.SignerCertificate) { $signature.SignerCertificate.Subject } else { 'nobody' }
            Stop-WithError "The installer's signature is $($signature.Status), by $signer, not the MSYS2 maintainer, so it was not run."
        }
        Write-Host 'SHA-256 and signature match the official MSYS2 installer.'
        Write-Host "Installing MSYS2 into $MsysRoot"
        & $file in --confirm-command --accept-messages --root $MsysRoot | Out-Host
        $code = $LASTEXITCODE
        if ($code -ne 0 -or -not [IO.File]::Exists($bash)) { Stop-WithError "The MSYS2 installer failed with exit code $code." }
    } finally {
        Remove-Item -LiteralPath $folder -Recurse -Force -ErrorAction SilentlyContinue
    }
}

function Set-ToolchainSetting {
    $current = Get-VSCodeSetting $settingsFile 'opencv.toolchain'
    if ($current -eq $toolchain) { return }
    $manual = "Set `"opencv.toolchain`": `"$toolchain`" in .vscode/settings.json by hand; the debugger needs it."
    if (-not (Confirm-Step "Set opencv.toolchain in .vscode/settings.json to $toolchain?")) {
        Write-Host "Skipped. $manual"
        return
    }
    if (Set-VSCodeSetting $settingsFile 'opencv.toolchain' $toolchain) {
        Write-Host 'Updated .vscode/settings.json. Run Developer: Reload Window in VS Code.'
        Write-Host 'This path is only for this PC, so leave the change out of commits.'
    } else {
        Write-Host ".vscode/settings.json could not be read, so it was left unchanged. $manual" -ForegroundColor Yellow
    }
}

Write-Host 'This sets up what the project needs:'
Write-Host "  - MSYS2 in $MsysRoot, if it is not there yet (about 100 MB)"
Write-Host "  - $($packages -join ', ') (about 1.5 GB)"
Write-Host "Nothing changes until you answer yes.`n"

if (-not [IO.File]::Exists($bash)) {
    if (-not (Confirm-Step "MSYS2 is not in $MsysRoot. Download the official installer and install it there?")) {
        Write-Host 'Nothing was changed.'
        exit 1
    }
    Install-Msys2
} else {
    Write-Host "MSYS2 is already in $MsysRoot"
}

if (Confirm-Step 'Update MSYS2 and install or update the packages?') {
    [void](Invoke-Pacman '-Syu --noconfirm')
    if ((Invoke-Pacman '-Syu --noconfirm') -ne 0) { Stop-WithError 'pacman -Syu failed. Open MSYS2 UCRT64 and run it there to see why.' }
    if ((Invoke-Pacman "-S --needed --noconfirm $($packages -join ' ')") -ne 0) {
        Stop-WithError 'Installing the packages failed. Open MSYS2 UCRT64 and run: pacman -S --needed mingw-w64-ucrt-x86_64-{gcc,gdb,opencv,qt6-5compat}'
    }
}

Set-ToolchainSetting
Write-Host ''
& (Join-Path $PSScriptRoot 'dev.ps1') check -Toolchain $toolchain
exit $LASTEXITCODE
