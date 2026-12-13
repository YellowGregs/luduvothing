cmake_minimum_required(VERSION 3.20)
project(ldv_executor LANGUAGES C CXX)

set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)

set(LUAU_BUILD_CLI OFF CACHE BOOL "" FORCE)
set(LUAU_BUILD_TESTS OFF CACHE BOOL "" FORCE)
set(LUAU_BUILD_WEB OFF CACHE BOOL "" FORCE)
add_subdirectory(third_party/luau EXCLUDE_FROM_ALL)

add_library(minhook STATIC
    third_party/minhook/src/buffer.c
    third_party/minhook/src/hook.c
    third_party/minhook/src/trampoline.c
    third_party/minhook/src/hde/hde64.c
)
target_include_directories(minhook PUBLIC
    third_party/minhook/include
    third_party/minhook/src
)

add_library(imgui STATIC
    third_party/imgui/imgui.cpp
    third_party/imgui/imgui_draw.cpp
    third_party/imgui/imgui_tables.cpp
    third_party/imgui/imgui_widgets.cpp
    third_party/imgui/backends/imgui_impl_win32.cpp
    third_party/imgui/backends/imgui_impl_dx11.cpp
)
target_include_directories(imgui PUBLIC
    third_party/imgui
    third_party/imgui/backends
)

add_library(ldv_runtime SHARED
    src/game/main.cpp
    src/game/vm.cpp
    src/game/hooks.cpp
    src/game/environment.cpp
    src/game/capture.cpp
    src/game/libraries/closures.cpp
    src/game/libraries/debug.cpp
    src/game/libraries/misc.cpp
    src/game/libraries/reflection.cpp
    src/core/jobs.cpp
)
target_include_directories(ldv_runtime PRIVATE src)
target_link_libraries(ldv_runtime PRIVATE minhook)
target_compile_definitions(ldv_runtime PRIVATE _CRT_SECURE_NO_WARNINGS)
set_target_properties(ldv_runtime PROPERTIES OUTPUT_NAME ember)

add_executable(ldv_decomp
    tools/ldv_decomp/main.cpp
    third_party/unluau/unluau.cpp
    third_party/unluau/lifter.cpp
    third_party/unluau/zstddeclib.c
)
target_include_directories(ldv_decomp PRIVATE third_party/unluau)
set_target_properties(ldv_decomp PROPERTIES CXX_STANDARD 20 CXX_STANDARD_REQUIRED ON)

target_link_libraries(ldv_decomp PRIVATE)

add_executable(ldv_ui WIN32
    src/main.cpp
    src/core/application.cpp
    src/core/decompiler.cpp
    src/core/process.cpp
    src/core/jobs.cpp
    src/core/scripts.cpp
    src/lua/execution.cpp
)
target_include_directories(ldv_ui PRIVATE src)
target_link_libraries(ldv_ui PRIVATE imgui Luau.Compiler d3d11 dxgi)
set_target_properties(ldv_ui PROPERTIES OUTPUT_NAME ember)
