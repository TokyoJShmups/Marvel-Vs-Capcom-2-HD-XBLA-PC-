Marvel vs. Capcom 2 - PC build kit (ReXGlue)
============================================

This kit turns YOUR OWN copy of Marvel vs. Capcom 2 (Xbox 360 / Xbox Live Arcade) into a
native Windows program, MvC2.exe. It contains no game code and no game files: you supply the
game, and the recompile runs on your own PC (or in your own private GitHub repository).

You need the Marvel vs. Capcom 2 game package from your Xbox 360. On the console's drive it is
in Content\0000000000000000\58410976\000D0000\ (one file, about 200 MB). Copy the whole
58410976 folder. An extracted folder with default.xex also works. Extract any .zip or .rar first.

The kit checks that your default.xex is the Marvel vs. Capcom 2 version it was made for.


OPTION A - Build on your PC (Windows 10/11, 64-bit)
---------------------------------------------------
1. Unzip this kit to a folder with a short path, e.g. C:\MvC2Kit (not inside OneDrive).
   Put your 58410976 folder in the same folder, or next to it.
2. Double-click Build-MvC2.bat (or drag the game package file onto it).
3. The first time, it installs free build tools with winget: Git, CMake, Ninja, LLVM, and
   Visual Studio 2022 Build Tools (C++). That is a few GB of downloads; Windows may ask for
   permission. Then it builds the ReXGlue SDK once (20-60 minutes) and recompiles the game
   (10-30 minutes). Later builds skip the tool installs and the SDK build.
4. When it says Done, MvC2.exe is next to your game folder. Double-click it to play.

If something fails, the log is in _build\build-log.txt. Run Build-MvC2.bat again after
fixing the problem; finished steps are skipped.
If you have no winget, install "App Installer" from the Microsoft Store.


OPTION B - Build with GitHub (no tools on your PC)
--------------------------------------------------
1. Create a new PRIVATE repository on github.com (it must be private: it will hold
   your game file).
2. Upload into it: the "project" and "tools" folders from this kit, and the ".github"
   folder from the kit's "github" folder (so the repository has
   .github/workflows/build-mvc2.yml at the top).
3. Make a folder "assets" and upload your default.xex (1.7 MB) into it. The package file
   (about 200 MB) needs Git LFS or the command line; default.xex is easier: option A's
   tools, or any STFS extractor, can take it out of the package.
4. Open the Actions tab. The "Build Marvel vs. Capcom 2" run starts by itself (about 40
   minutes the first time). When it is green, open the run and download the "MvC2"
   artifact. Unzip it to get MvC2.exe.


PLAYING
-------
Put MvC2.exe next to your game: the 58410976 folder (or a folder holding it), the package
file itself, or a "game" folder that contains default.xex. MvC2.exe needs the full game
files to run (the gdrom folder and the rest), so with option B keep the package too.
On first start the EXE unpacks its runtime to %LOCALAPPDATA%\MvC2\.
Settings, saves and logs are kept next to MvC2.exe.

  - Full version
  - Fullscreen (--ui.fullscreen=false for a window)
  - Escape quits (--mvc2.escape_quits=false to turn off)
  - Controller: any XInput or SDL gamepad. Keyboard when no pad: Space = A,
    Return = Start, WASD = stick, Shift+arrows = D-pad.
  - Graphics: Direct3D 12; try --gpu.driver=vulkan if the picture looks wrong.
  - Windows may warn about an unknown program the first time: More info -> Run anyway.


IMPORTANT
---------
Do not share the MvC2.exe you build, or your game files: the EXE is a translation of the
game's program. Share this kit instead.

Built with the ReXGlue SDK (https://github.com/rexglue/rexglue-sdk, BSD 3-Clause), which
builds on Xenia. Marvel vs. Capcom 2 is a trademark of Capcom and Marvel; this kit is not
affiliated with or endorsed by Capcom, Marvel or Microsoft.
