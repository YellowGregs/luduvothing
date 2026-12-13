#pragma once
#include <cstddef>
#include <string>
#include <vector>

namespace ldv::core
{
    struct ScriptEntry
    {
        std::string name;
        std::string kind;
        std::string path;
        std::string note;
    };

    void CollectScripts(std::vector<ScriptEntry>& out);
    std::string ReadFileText(const std::string& path);
    std::string ClientLogTail(size_t limit);
}
