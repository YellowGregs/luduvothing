#pragma once
#include <string>
#include <windows.h>

namespace ldv::core
{
    inline std::string TempPath(const char* name)
    {
        char dir[MAX_PATH];
        const DWORD size = GetTempPathA(MAX_PATH, dir);
        if (size == 0 || size >= MAX_PATH) return name;
        return std::string(dir) + name;
    }

    inline std::string ExeDir()
    {
        char path[MAX_PATH];
        const DWORD size = GetModuleFileNameA(nullptr, path, MAX_PATH);
        if (size == 0 || size >= MAX_PATH) return "";

        std::string dir(path, size);
        const size_t slash = dir.find_last_of("\\/");
        if (slash != std::string::npos) dir.resize(slash + 1);
        return dir;
    }

    inline bool PathExists(const std::string& path)
    {
        return GetFileAttributesA(path.c_str()) != INVALID_FILE_ATTRIBUTES;
    }

    inline std::string ScriptsDir()
    {
        const std::string dir = ExeDir();
        const std::string local = dir + "scripts";
        return PathExists(local) ? local : dir + "..\\..\\scripts";
    }

    inline std::string ScriptFilePath(const char* name)
    {
        const std::string dir = ExeDir();
        const std::string local = dir + "scripts\\" + name;
        return PathExists(local) ? local : dir + "..\\..\\scripts\\" + name;
    }
}
