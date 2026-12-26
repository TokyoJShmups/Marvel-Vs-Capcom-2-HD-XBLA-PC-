// Marvel vs. Capcom 2 - ReXGlue recompilation (Xbox 360 XBLA) for PC.
// Needs the player's own game files; none are included.

#include <rex/app/title_app.h>
#include <rex/hid/input_system.h>
#include <rex/input_keys.h>
#include <rex/kernel/title_runtime.h>
#include <rex/settings_registry.h>
#include <rex/setting.h>

#include <atomic>
#include <chrono>
#include <cstdlib>
#include <thread>
#include <filesystem>
#include <fstream>
#include <system_error>
#include <vector>

#if defined(_WIN32)
#include <windows.h>
#else
#include <unistd.h>
#endif

#include "generated/default/mvc2_init.h"
#include "mvc2_settings.h"

namespace {

std::filesystem::path ExeDir() {
#if defined(_WIN32)
  wchar_t buf[MAX_PATH * 4] = {};
  GetModuleFileNameW(nullptr, buf, MAX_PATH * 4);
  return std::filesystem::path(buf).parent_path();
#else
  std::error_code ec;
  return std::filesystem::read_symlink("/proc/self/exe", ec).parent_path();
#endif
}

bool IsXboxPackage(const std::filesystem::path& p) {
  std::ifstream f(p, std::ios::binary);
  char magic[4] = {};
  if (!f.read(magic, 4)) return false;
  return std::string(magic, 4) == "LIVE" || std::string(magic, 4) == "CON " ||
         std::string(magic, 4) == "PIRS";
}

bool IsMvc2Package(const std::filesystem::path& p) {
  std::error_code ec;
  return std::filesystem::is_regular_file(p, ec) && std::filesystem::file_size(p, ec) > 1000000 &&
         IsXboxPackage(p);
}

// The player's own copy of the game, beside the program: the XBLA package as downloaded
// (58410976\000D0000\<package>, the 000D0000 folder or the package file itself), or an extracted
// folder holding default.xex. Returns an empty path when none is found.
std::filesystem::path FindGame() {
  // MVC2_HOME is the folder of the single-file launcher (MvC2.exe), when used.
  std::filesystem::path dir = ExeDir();
  if (const char* home = std::getenv("MVC2_HOME"); home && *home)
    dir = std::filesystem::u8path(home);
  std::error_code ec;
  for (const auto& d : {dir / "game", dir / "extracted" / "game", dir})
    if (std::filesystem::is_regular_file(d / "default.xex", ec)) return d;
  // a package in the folders the Xbox 360 keeps it in, or right beside the program
  for (const auto& sub : {dir / "58410976" / "000D0000", dir / "000D0000", dir})
    for (const auto& e : std::filesystem::directory_iterator(sub, ec))
      if (e.is_regular_file(ec) && IsMvc2Package(e.path())) return e.path();
  // one folder level down (e.g. "Marvel vs. Capcom 2\58410976\000D0000\...")
  for (const auto& top : std::filesystem::directory_iterator(dir, ec)) {
    if (!top.is_directory(ec)) continue;
    for (const auto& sub : {top.path() / "58410976" / "000D0000", top.path()})
      for (const auto& e : std::filesystem::directory_iterator(sub, ec))
        if (e.is_regular_file(ec) && IsMvc2Package(e.path())) return e.path();
  }
  return {};
}

}  // namespace

class Mvc2App : public rex::app::TitleApp {
 public:
  Mvc2App() : TitleApp("mvc2", GetRecompiledModule()) {}

 protected:
  rex::Result<void> OnConfigure(rex::SettingsRegistry& settings) override {
    // Defaults for this game; the player's config file and the command line still win.
    // The full (purchased) version of the XBLA game.
    (void)settings.SetText(rex::SettingLayer::kTitle, "kernel.license_mask", "1");
    // Keyboard plays as a controller when no pad is connected.
    (void)settings.SetText(rex::SettingLayer::kTitle, "hid.mnk_mode", "true");
    (void)settings.SetText(rex::SettingLayer::kTitle, "ui.fullscreen", "true");
    // A deeper audio queue: the emulated Dreamcast's sound stream keeps playing through the
    // moments the game is busy loading (menus, between rounds). Default is 8 frames.
    (void)settings.SetText(rex::SettingLayer::kTitle, "apu.max_queued_frames", "24");
    if (auto game = FindGame(); !game.empty()) {
      const auto u8 = game.u8string();
      (void)settings.SetText(rex::SettingLayer::kTitle, "title.game_root",
                             std::string(u8.begin(), u8.end()));
    }
    return settings.Register(GetMvc2Settings());
  }

  rex::Result<void> OnTitleLaunch(rex::kernel::TitleRuntime& title) override {
    if (GetMvc2Settings().escape_quits.Get() && !escape_watch_.joinable()) {
      // Escape quits the game (a clean shutdown, like closing the window).
      escape_watch_ = std::thread([this] {
        while (!stop_watch_.load()) {
          std::this_thread::sleep_for(std::chrono::milliseconds(10));
          if (GetInput().IsKeyDown(rex::VirtualKey::kEscape)) {
            RequestShutdown();
            return;
          }
        }
      });
    }
    return TitleApp::OnTitleLaunch(title);
  }

  void OnShutdown() override {
    stop_watch_ = true;
    if (escape_watch_.joinable()) escape_watch_.join();
    TitleApp::OnShutdown();
  }

 private:
  std::thread escape_watch_;
  std::atomic<bool> stop_watch_{false};
};

REX_TITLE_APP(Mvc2App)
