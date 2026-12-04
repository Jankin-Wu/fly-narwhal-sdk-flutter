cmake_minimum_required(VERSION 3.14)

set(PROJECT_NAME "flynarwhal_sdk")
project(${PROJECT_NAME} LANGUAGES CXX)

# Select exactly one prebuilt white-box library for the build target.
# FLUTTER_TARGET_PLATFORM (for example windows-arm64) is authoritative;
# FLY_SDK_WB_OS / FLY_SDK_WB_ARCH override it for cross builds.
set(_fn_os "windows")
set(_fn_arch "")

if(DEFINED FLUTTER_TARGET_PLATFORM AND FLUTTER_TARGET_PLATFORM MATCHES "^([a-z]+)-(.+)$")
  set(_fn_os "${CMAKE_MATCH_1}")
  set(_fn_arch "${CMAKE_MATCH_2}")
endif()

if(DEFINED ENV{FLY_SDK_WB_OS} AND NOT "$ENV{FLY_SDK_WB_OS}" STREQUAL "")
  set(_fn_os "$ENV{FLY_SDK_WB_OS}")
endif()

if(DEFINED ENV{FLY_SDK_WB_ARCH} AND NOT "$ENV{FLY_SDK_WB_ARCH}" STREQUAL "")
  set(_fn_arch "$ENV{FLY_SDK_WB_ARCH}")
endif()

if(_fn_arch STREQUAL "")
  if(CMAKE_SYSTEM_PROCESSOR MATCHES "^(ARM64|arm64|aarch64)$")
    set(_fn_arch "arm64")
  else()
    set(_fn_arch "x64")
  endif()
endif()

if(_fn_arch MATCHES "^(arm64|aarch64)$")
  set(_fn_arch "arm64")
elseif(_fn_arch MATCHES "^(x64|amd64|x86_64)$")
  set(_fn_arch "x64")
else()
  message(FATAL_ERROR "Unsupported FLY_SDK_WB_ARCH: ${_fn_arch}")
endif()

if(NOT _fn_os STREQUAL "windows")
  message(FATAL_ERROR "A Windows app cannot bundle a ${_fn_os} white-box library")
endif()

set(_fn_library
  "${CMAKE_CURRENT_SOURCE_DIR}/../whitebox/windows-${_fn_arch}/fly_narwhal_wb.dll")
if(NOT EXISTS "${_fn_library}")
  message(FATAL_ERROR
    "White-box library for windows-${_fn_arch} is missing: ${_fn_library}")
endif()

message(STATUS "[flynarwhal_sdk] bundling white-box for windows-${_fn_arch}")

set(flynarwhal_sdk_bundled_libraries "${_fn_library}" PARENT_SCOPE)
