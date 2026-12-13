#pragma once
#include <string>

namespace ldv::lua
{
    bool Compile(const std::string& source, std::string& bytecode, std::string& error);
}
