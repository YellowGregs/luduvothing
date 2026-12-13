#pragma once
#include <cstdint>
#include <windows.h>

namespace ldv::game
{
    extern HANDLE g_event;
    extern bool g_busy;

    bool install_hooks(uintptr_t base);
}
