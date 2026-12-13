#include <windows.h>
#include "core/application.h"

int WINAPI wWinMain(HINSTANCE instance, HINSTANCE, PWSTR, int)
{
    const bool viewer = wcsstr(GetCommandLineW(), L"--viewer") != nullptr;
    return ldv::core::Run(instance, viewer);
}
