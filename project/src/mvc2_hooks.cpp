// mvc2 - ReXGlue hooks (none yet: the recompiled program runs as generated)

#include <rex/ppc/hook.h>

#include "generated/default/mvc2_funcs.h"
#include "mvc2_settings.h"

Mvc2Settings& GetMvc2Settings() {
  static Mvc2Settings settings;
  return settings;
}
