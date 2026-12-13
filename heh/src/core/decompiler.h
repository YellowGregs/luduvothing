#pragma once
#include <string>

namespace ldv::core
{
    void StartDecompile(const std::string& dir);
    bool DecompileBusy();
}
