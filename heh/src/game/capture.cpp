#include "game/capture.h"
#include <cctype>
#include <cstdint>
#include <cstdio>
#include <fstream>
#include <mutex>
#include <set>
#include <string>
#include <windows.h>

namespace ldv::game
{
    namespace
    {
        constexpr size_t kMaxScripts = 512;
        constexpr size_t kMaxBytes = 64u * 1024u * 1024u;

        std::mutex g_mutex;
        std::set<std::string> g_seen;
        size_t g_bytes = 0;
        bool g_cleared = false;

        std::string temp_dir()
        {
            char temp[MAX_PATH];
            const DWORD length = GetTempPathA(MAX_PATH, temp);
            if (length == 0 || length >= MAX_PATH) return "";
            return std::string(temp) + "ldv_scripts";
        }

        // clear once, or every start piles files up
        void clear_once(const std::string& dir)
        {
            if (g_cleared) return;
            g_cleared = true;

            WIN32_FIND_DATAA data;
            HANDLE handle = FindFirstFileA((dir + "\\*").c_str(), &data);
            if (handle == INVALID_HANDLE_VALUE) return;

            do
            {
                const std::string name = data.cFileName;
                if (name == "." || name == "..") continue;
                DeleteFileA((dir + "\\" + name).c_str());
            }
            while (FindNextFileA(handle, &data));

            FindClose(handle);
        }

        std::string file_name(const std::string& name)
        {
            std::string out;
            out.reserve(name.size() + 8);
            for (const char ch : name)
            {
                const unsigned char value = static_cast<unsigned char>(ch);
                if (std::isalnum(value) || ch == '_' || ch == '-' || ch == '.') out.push_back(ch);
                else out.push_back('_');
            }
            if (out.size() > 120) out.resize(120);

            // names can clean to the same text, so hash the original
            std::uint32_t hash = 2166136261u;
            for (const char ch : name)
            {
                hash ^= static_cast<std::uint8_t>(ch);
                hash *= 16777619u;
            }
            char suffix[16];
            std::snprintf(suffix, sizeof(suffix), ".%08x", hash);
            out += suffix;
            out += ".luac";
            return out;
        }
    }

    void capture_loaded_script(const char* chunkname, const void* data, size_t size)
    {
        if (chunkname == nullptr || data == nullptr || size == 0 || size > 4u * 1024u * 1024u)
            return;

        std::string name = chunkname;
        if (!name.empty() && name[0] == '@') name.erase(0, 1);
        if (name.empty() || name[0] == '=' || name.find(".luau") == std::string::npos)
            return;

        const std::string dir = temp_dir();
        if (dir.empty()) return;

        std::lock_guard<std::mutex> lock(g_mutex);
        CreateDirectoryA(dir.c_str(), nullptr);
        clear_once(dir);

        if (g_seen.size() >= kMaxScripts || g_bytes + size > kMaxBytes) return;
        if (!g_seen.insert(name).second) return;

        const std::string file = file_name(name);
        {
            std::ofstream out(dir + "\\" + file, std::ios::binary | std::ios::trunc);
            if (!out) return;
            out.write(static_cast<const char*>(data), static_cast<std::streamsize>(size));
            if (!out) return;
        }

        {
            std::ofstream index(dir + "\\index.txt", std::ios::binary | std::ios::app);
            if (index) index << name << '|' << file << '|' << size << '\n';
        }

        g_bytes += size;
    }
}
