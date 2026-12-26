# Marvel vs. Capcom 2 build kit - builds MvC2.exe from YOUR OWN copy of the game.
#
#   build.ps1 [-Game <package file, default.xex or game folder>] [-Force] [-NoInstall]
#
# Steps: install the free build tools if needed (Git, CMake, Ninja, LLVM, Visual Studio Build
# Tools), build the ReXGlue SDK, unpack your Marvel vs. Capcom 2 package, check that it is the version
# this kit is made for, recompile it, and write MvC2.exe next to your game files.
param(
  [string] $Game = "",
  [switch] $Force,
  [switch] $NoInstall
)
$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'

$Kit = Split-Path -Parent $PSScriptRoot
$Work = Join-Path $Kit '_build'
$SdkCommit = 'f46d2b821c3339c5c00bf5f486ef08365a8a5042'
$XexSha256 = '5fad6f78c9b1dc4e023e881c569c08ef97afe95f1b48358a772aa01bd8b8c046'
$PackageName = 'A2812C82909AAE65CF0754B0B912B30B0F99941F58'   # the XBLA package, in 58410976\000D0000\

function Step($text) { Write-Host ""; Write-Host "==> $text" -ForegroundColor Cyan }
function Fail($text) { Write-Host ""; Write-Host "ERROR: $text" -ForegroundColor Red; exit 1 }
function Run($exe, [string[]] $argList) {
  & $exe @argList
  if ($LASTEXITCODE -ne 0) { Fail "$exe failed (exit code $LASTEXITCODE)." }
}
function Refresh-Path {
  $machine = [Environment]::GetEnvironmentVariable('Path', 'Machine')
  $user = [Environment]::GetEnvironmentVariable('Path', 'User')
  $env:Path = "$machine;$user"
}
function Is-XboxPackage($path) {
  try {
    $fs = [System.IO.File]::OpenRead($path)
    $b = New-Object byte[] 4
    [void]$fs.Read($b, 0, 4)
    $fs.Close()
    $m = [System.Text.Encoding]::ASCII.GetString($b)
    return ($m -eq 'LIVE' -or $m -eq 'CON ' -or $m -eq 'PIRS')
  } catch { return $false }
}

New-Item -ItemType Directory -Force $Work | Out-Null
Start-Transcript -Path (Join-Path $Work 'build-log.txt') -Force | Out-Null

# ---------------------------------------------------------------------------------------------
Step "Finding your Marvel vs. Capcom 2 files"
if (-not $Game) {
  $cand = Get-ChildItem -Path $Kit, (Split-Path -Parent $Kit) -Recurse -Depth 3 -File -ErrorAction SilentlyContinue |
          Where-Object { $_.FullName -notlike "$Work*" -and ($_.Name -eq $PackageName -or $_.Name -eq 'default.xex' -or
                         ($_.Directory.Name -ieq '000D0000' -and $_.Directory.Parent.Name -ieq '58410976' -and (Is-XboxPackage $_.FullName))) } |
          Select-Object -First 1
  if ($cand) { $Game = $cand.FullName }
}
if (-not $Game) {
  Add-Type -AssemblyName System.Windows.Forms
  $dlg = New-Object System.Windows.Forms.OpenFileDialog
  $dlg.Title = "Select your Marvel vs. Capcom 2 package ($PackageName) or default.xex"
  $dlg.Filter = "Marvel vs. Capcom 2 package or default.xex|*.*"
  if ($dlg.ShowDialog() -ne 'OK') { Fail "No game file selected." }
  $Game = $dlg.FileName
}
if (Test-Path $Game -PathType Container) {
  if (Test-Path (Join-Path $Game 'default.xex')) { $Game = Join-Path $Game 'default.xex' }
  elseif (Test-Path (Join-Path $Game $PackageName)) { $Game = Join-Path $Game $PackageName }
  elseif ($p = Get-ChildItem -Path $Game -Recurse -Depth 3 -File -ErrorAction SilentlyContinue | Where-Object { $_.Directory.Name -ieq '000D0000' -and (Is-XboxPackage $_.FullName) } | Select-Object -First 1) { $Game = $p.FullName }
  else { Fail "No $PackageName or default.xex in $Game." }
}
if (-not (Test-Path $Game -PathType Leaf)) { Fail "Not found: $Game" }
$Game = (Resolve-Path $Game).Path
$isPackage = Is-XboxPackage $Game
if (-not $isPackage -and [System.IO.Path]::GetExtension($Game) -ne '.xex') {
  Fail "$Game is neither an Xbox 360 package nor a .xex file. Extract a .zip or .rar first."
}
Write-Host "Game: $Game"
# MvC2.exe goes next to your game files: it finds the package (in 58410976\000D0000, one folder
# down at most) or a 'game' folder beside it.
if ($isPackage) {
  $OutDir = Split-Path -Parent $Game
  if ((Split-Path -Leaf $OutDir) -ieq '000D0000') {
    $OutDir = Split-Path -Parent $OutDir
    if ((Split-Path -Leaf $OutDir) -ieq '58410976') { $OutDir = Split-Path -Parent $OutDir }
  }
} else {
  $OutDir = Split-Path -Parent (Split-Path -Parent $Game)
  if ((Split-Path -Leaf (Split-Path -Parent $Game)) -ine 'game') { $OutDir = Split-Path -Parent $Game }
}

# ---------------------------------------------------------------------------------------------
Step "Checking the build tools"
Refresh-Path
$vswhere = "${env:ProgramFiles(x86)}\Microsoft Visual Studio\Installer\vswhere.exe"
function Find-VS {
  if (-not (Test-Path $vswhere)) { return $null }
  $p = & $vswhere -latest -products * -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property installationPath
  if ($p) { return $p.Trim() } else { return $null }
}
function Find-Clang {
  foreach ($c in @("$env:ProgramFiles\LLVM\bin\clang.exe", 'C:\LLVM\bin\clang.exe')) {
    if (Test-Path $c) {
      $v = & $c --version 2>$null | Select-Object -First 1
      if ($v -match 'version (\d+)\.' -and [int]$Matches[1] -ge 22) { return (Split-Path -Parent $c) }
    }
  }
  return $null
}
$need = @()
if (-not (Get-Command git -ErrorAction SilentlyContinue)) { $need += @{ id = 'Git.Git'; name = 'Git' } }
if (-not (Get-Command cmake -ErrorAction SilentlyContinue)) { $need += @{ id = 'Kitware.CMake'; name = 'CMake' } }
if (-not (Get-Command ninja -ErrorAction SilentlyContinue)) { $need += @{ id = 'Ninja-build.Ninja'; name = 'Ninja' } }
if (-not (Find-Clang)) { $need += @{ id = 'LLVM.LLVM'; name = 'LLVM Clang 22 or newer' } }
$vsPath = Find-VS
if ($need.Count -gt 0 -or -not $vsPath) {
  if ($NoInstall) { Fail "Missing build tools and -NoInstall was given." }
  if (-not (Get-Command winget -ErrorAction SilentlyContinue)) {
    Fail "winget (App Installer) is needed to install the build tools. Install 'App Installer' from the Microsoft Store and run this again."
  }
  foreach ($t in $need) {
    Write-Host "Installing $($t.name)..."
    & winget install --id $t.id -e --accept-source-agreements --accept-package-agreements --silent
  }
  if (-not $vsPath) {
    Write-Host "Installing Visual Studio 2022 Build Tools (C++ and Windows SDK). This is a large download and can take 10-30 minutes; Windows may ask for permission."
    & winget install --id Microsoft.VisualStudio.2022.BuildTools -e --accept-source-agreements --accept-package-agreements `
      --override "--wait --passive --norestart --add Microsoft.VisualStudio.Workload.VCTools --includeRecommended"
  }
  Refresh-Path
  $vsPath = Find-VS
}
if (-not $vsPath) { Fail "Visual Studio Build Tools with the C++ workload were not found. Install them from https://visualstudio.microsoft.com/downloads/ (Build Tools for Visual Studio, 'Desktop development with C++') and run this again." }
$llvmBin = Find-Clang
if (-not $llvmBin) { Fail "LLVM Clang 22 or newer was not found. Install it from https://github.com/llvm/llvm-project/releases (LLVM-<version>-win64.exe) and run this again." }
foreach ($c in 'git', 'cmake', 'ninja') {
  if (-not (Get-Command $c -ErrorAction SilentlyContinue)) { Fail "$c was not found after installing. Close this window, open a new one and run the build again." }
}

# Load the Visual Studio C++ environment, then put LLVM first.
$devCmd = Join-Path $vsPath 'Common7\Tools\VsDevCmd.bat'
$envDump = & cmd.exe /c "`"$devCmd`" -arch=amd64 -host_arch=amd64 -no_logo >nul && set"
foreach ($line in $envDump) {
  if ($line -match '^([^=]+)=(.*)$') { [Environment]::SetEnvironmentVariable($Matches[1], $Matches[2], 'Process') }
}
$env:Path = "$llvmBin;$env:Path"
Write-Host "Visual Studio: $vsPath"
& clang --version | Select-Object -First 1

# ---------------------------------------------------------------------------------------------
$Sdk = Join-Path $Work 'rexsdk'
$Rexglue = Join-Path $Sdk 'bin\rexglue.exe'
if (-not (Test-Path $Rexglue)) {
  Step "Building the ReXGlue SDK (once; 20-60 minutes depending on your PC)"
  $src = Join-Path $Work 'rexglue-sdk'
  if (-not (Test-Path (Join-Path $src '.git'))) {
    Run git @('clone', 'https://github.com/rexglue/rexglue-sdk.git', $src)
  }
  Push-Location $src
  Run git @('fetch', '--quiet', 'origin', $SdkCommit)
  Run git @('checkout', '--quiet', $SdkCommit)
  Run git @('submodule', 'update', '--init', '--recursive', '--depth', '1', '--jobs', '8')
  Pop-Location
  $sdkBuild = Join-Path $Work 'rexglue-build'
  Run cmake @('-S', $src, '-B', $sdkBuild, '-G', 'Ninja', '-DCMAKE_BUILD_TYPE=Release',
              '-DCMAKE_C_COMPILER=clang', '-DCMAKE_CXX_COMPILER=clang++',
              '-DREXGLUE_BUILD_TESTS=OFF', '-DREXGLUE_ENABLE_TRACY=OFF', "-DCMAKE_INSTALL_PREFIX=$Sdk")
  Run cmake @('--build', $sdkBuild, '--target', 'install')
} else {
  Step "ReXGlue SDK already built"
}

# ---------------------------------------------------------------------------------------------
Step "Reading your game"
$gameFiles = Join-Path $Work 'game_files'
if ($isPackage) {
  if (Test-Path $gameFiles) { Remove-Item -Recurse -Force $gameFiles }
  Run $Rexglue @('vfs', 'dump', $Game, $gameFiles)
  $xex = Join-Path $gameFiles 'default.xex'
  if (-not (Test-Path $xex)) { Fail "The package has no default.xex. Is it the Marvel vs. Capcom 2 game package ($PackageName)?" }
} else {
  $xex = $Game
}
$hash = (Get-FileHash -Algorithm SHA256 $xex).Hash.ToLowerInvariant()
if ($hash -ne $XexSha256) {
  if (-not $Force) {
    Fail "This default.xex is not the Marvel vs. Capcom 2 version this kit was made for (SHA-256 $hash). Run with -Force to try anyway."
  }
  Write-Host "Warning: unexpected game version; continuing because of -Force." -ForegroundColor Yellow
} else {
  Write-Host "Marvel vs. Capcom 2 default.xex verified."
}

# ---------------------------------------------------------------------------------------------
Step "Recompiling Marvel vs. Capcom 2 for Windows (10-30 minutes)"
$proj = Join-Path $Work 'project'
if (Test-Path $proj) { Remove-Item -Recurse -Force $proj }
Copy-Item -Recurse (Join-Path $Kit 'project') $proj
New-Item -ItemType Directory -Force (Join-Path $proj 'assets') | Out-Null
Copy-Item $xex (Join-Path $proj 'assets\default.xex')
$build = Join-Path $proj 'build'
Run cmake @('-S', $proj, '-B', $build, '-G', 'Ninja', '-DCMAKE_BUILD_TYPE=Release',
            '-DCMAKE_C_COMPILER=clang', '-DCMAKE_CXX_COMPILER=clang++', "-DCMAKE_PREFIX_PATH=$Sdk")
Run cmake @('--build', $build)

Step "Making the single-file MvC2.exe"
$runtime = Join-Path $Work 'runtime'
if (Test-Path $runtime) { Remove-Item -Recurse -Force $runtime }
New-Item -ItemType Directory -Force $runtime | Out-Null
Get-ChildItem $build -File | Where-Object { $_.Extension -in '.exe', '.dll' } | Copy-Item -Destination $runtime
$launcher = Join-Path $Work 'launcher.exe'
Run clang-cl @('/nologo', '/std:c++17', '/O2', '/EHsc', '/DUNICODE', '/D_UNICODE',
               (Join-Path $proj 'launcher\launcher.cpp'), "/Fe:$launcher",
               '/link', '/SUBSYSTEM:WINDOWS', 'shell32.lib', 'ole32.lib', 'user32.lib')
$buildId = 'kit-' + (Get-Date -Format 'yyyyMMddHHmmss')
$outExe = Join-Path $OutDir 'MvC2.exe'
& (Join-Path $PSScriptRoot 'pack.ps1') -Launcher $launcher -Runtime $runtime -Out $outExe -BuildId $buildId

Stop-Transcript | Out-Null
Write-Host ""
Write-Host "Done! Your MvC2.exe is here:" -ForegroundColor Green
Write-Host "  $outExe"
Write-Host "Keep it where it is (next to your game files) and double-click it to play."
