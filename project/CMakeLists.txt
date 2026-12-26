# mvc2 - ReXGlue Recompiled Project
#
# The SDK package provides rexglue_project and the rexglue_setup_* functions.

cmake_minimum_required(VERSION 3.25)
project(mvc2 LANGUAGES CXX)

set(CMAKE_CXX_STANDARD 23)
set(CMAKE_CXX_STANDARD_REQUIRED ON)

if (REXSDK_DIR)
  add_subdirectory("${REXSDK_DIR}" rexglue-sdk)
else ()
  find_package(rexglue 0.16.0 REQUIRED CONFIG)
endif ()
option(REXGLUE_PREGENERATED "Build from the committed generated/ sources without running codegen" OFF)
if (REXGLUE_PREGENERATED)
  # No game executable on the build machine: use the generated sources as they are.
  function (rexglue_add_codegen target_name)
    add_custom_target(${target_name})
  endfunction ()
endif ()
rexglue_project(mvc2 OUTPUT_DIR generated/default)

# Host sources. src/main.cpp stays on the executable.
set(MVC2_HOST_SOURCES src/mvc2_hooks.cpp)

# OBJECT and never STATIC, an archive drops the REX_EXPORT symbols.
add_library(mvc2_common OBJECT ${MVC2_HOST_SOURCES})
rexglue_setup_host_library(mvc2_common)

if (WIN32)
  add_executable(mvc2 WIN32 src/main.cpp)
else ()
  add_executable(mvc2 src/main.cpp)
endif ()

rexglue_setup_target(mvc2)
target_link_libraries(mvc2 PRIVATE mvc2_common)
