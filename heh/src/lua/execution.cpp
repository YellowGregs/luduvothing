#include "lua/execution.h"
#include <utility>
#include "Luau/Compiler.h"

namespace ldv::lua
{
    bool Compile(const std::string& source, std::string& bytecode, std::string& error)
    {
        std::string compiled = Luau::compile(source, Luau::CompileOptions());
        if (compiled.empty() || compiled[0] == 0)
        {
            error = compiled.size() > 1 ? compiled.substr(1) : "compile failed";
            return false;
        }

        bytecode = std::move(compiled);
        return true;
    }
}
