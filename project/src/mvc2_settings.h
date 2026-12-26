#pragma once

#include <string>

#include <rex/setting.h>

class Mvc2Settings : public rex::SettingOwner {
 public:
  Mvc2Settings() : SettingOwner("mvc2") {}

  REX_SETTING(bool, escape_quits, true, "Pressing Escape quits the game");
};

Mvc2Settings& GetMvc2Settings();
