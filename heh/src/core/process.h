#pragma once
#include <string>
#include <windows.h>

namespace ldv::core
{
    DWORD FindClient();
    bool IsRuntimeRunning();
    std::string RuntimeDllPath();
    bool Inject(DWORD pid, const char* dll);
}
