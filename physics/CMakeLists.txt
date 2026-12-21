# MX-5 Cup physics library (engine-independent, no Godot headers).
# Build:  cmake -S physics -B build/physics  &&  cmake --build build/physics --config Release
# Test:   ctest --test-dir build/physics -C Release --output-on-failure
cmake_minimum_required(VERSION 3.24)
project(mx5_physics VERSION 0.1.0 LANGUAGES CXX)

set(CMAKE_CXX_STANDARD 20)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_CXX_EXTENSIONS OFF)

include(FetchContent)
# Dependencies pinned by commit (licences: nlohmann/json MIT, GoogleTest BSD-3-Clause).
FetchContent_Declare(nlohmann_json
  GIT_REPOSITORY https://github.com/nlohmann/json.git
  GIT_TAG 55f93686c01528224f448c19128836e7df245f72   # v3.12.0
  GIT_SHALLOW FALSE)
set(JSON_BuildTests OFF CACHE INTERNAL "")
FetchContent_Declare(googletest
  GIT_REPOSITORY https://github.com/google/googletest.git
  GIT_TAG 52eb8108c5bdec04579160ae17225d66034bd723   # v1.17.0
  GIT_SHALLOW FALSE)
set(gtest_force_shared_crt ON CACHE BOOL "" FORCE)
set(INSTALL_GTEST OFF CACHE BOOL "" FORCE)
FetchContent_MakeAvailable(nlohmann_json googletest)

# Determinism flags (PHYSICS_MODEL §2.6, ADR-026 item 8): IEEE semantics, no FP contraction.
function(mx5_set_flags target)
  if(MSVC)
    # /fp:precise without /fp:contract: VS 2022 does not contract under /fp:precise unless
    # /fp:contract is given (checked at run time by test DET-FMA). x64 uses SSE2, no x87.
    target_compile_options(${target} PRIVATE /W4 /permissive- /Zc:__cplusplus /fp:precise /utf-8 /EHsc)
    target_compile_definitions(${target} PRIVATE _CRT_SECURE_NO_WARNINGS)
  else()
    target_compile_options(${target} PRIVATE -Wall -Wextra -Wpedantic -ffp-contract=off -fno-fast-math)
  endif()
endfunction()

# Core library: the stage-1 step has no third-party dependency; json is used by the loaders only.
add_library(mx5_core
  src/units.cpp
  src/parameter_db.cpp
  src/stage1_params.cpp
  src/vehicle.cpp
  src/fp_env.cpp
  src/tyre_mx5t1.cpp
  src/wheel_block.cpp
  src/engine.cpp
  src/drivetrain.cpp
  src/brakes.cpp
  src/component_params.cpp
  src/scenario.cpp
  src/telemetry.cpp
  src/runner.cpp)
target_include_directories(mx5_core PUBLIC include)
target_link_libraries(mx5_core PUBLIC nlohmann_json::nlohmann_json)
target_compile_definitions(mx5_core PUBLIC MX5_COMPILER_ID="${CMAKE_CXX_COMPILER_ID} ${CMAKE_CXX_COMPILER_VERSION}")
mx5_set_flags(mx5_core)

add_executable(mx5_headless apps/mx5_headless.cpp)
target_link_libraries(mx5_headless PRIVATE mx5_core)
mx5_set_flags(mx5_headless)

enable_testing()
add_executable(mx5_tests
  tests/test_units.cpp
  tests/test_loader.cpp
  tests/test_body.cpp
  tests/test_convergence.cpp
  tests/test_tyre.cpp
  tests/test_wheel_block.cpp
  tests/test_engine.cpp
  tests/test_drivetrain.cpp
  tests/test_brakes.cpp
  tests/test_determinism.cpp
  tests/test_perf.cpp)
target_link_libraries(mx5_tests PRIVATE mx5_core GTest::gtest_main)
target_compile_definitions(mx5_tests PRIVATE
  MX5_DB_PATH="${CMAKE_CURRENT_SOURCE_DIR}/../config/vehicle/mx5_cup_2026.json"
  MX5_SCENARIO_DIR="${CMAKE_CURRENT_SOURCE_DIR}/scenarios")
mx5_set_flags(mx5_tests)
include(GoogleTest)
gtest_discover_tests(mx5_tests DISCOVERY_TIMEOUT 60 PROPERTIES TIMEOUT 600)
