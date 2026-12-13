#include "core/scripts.h"
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <set>
#include <vector>
#include <windows.h>
#include "core/decompiler.h"
#include "core/paths.h"

namespace ldv::core
{
    namespace
    {
        std::string env_path(const char* name)
        {
            char value[MAX_PATH];
            const DWORD size = GetEnvironmentVariableA(name, value, MAX_PATH);
            if (size == 0 || size >= MAX_PATH) return "";
            return value;
        }

        bool ends_with(const std::string& value, const char* suffix)
        {
            const size_t length = strlen(suffix);
            return value.size() >= length && value.compare(value.size() - length, length, suffix) == 0;
        }

        // two levels deep and any deeper than that will lists every asset in the cache.. its just weird
        void scan_folder(const std::string& root, const std::string& prefix, const char* kind, int depth, std::vector<ScriptEntry>& out, std::set<std::string>& names)
        {
            if (depth > 2)
                return;

            WIN32_FIND_DATAA data;
            HANDLE handle = FindFirstFileA((root + "\\*").c_str(), &data);
            if (handle == INVALID_HANDLE_VALUE) return;

            do
            {
                const std::string name = data.cFileName;
                if (name == "." || name == "..") continue;

                const std::string full = root + "\\" + name;
                if (data.dwFileAttributes & FILE_ATTRIBUTE_DIRECTORY)
                {
                    scan_folder(full, prefix + name + "/", kind, depth + 1, out, names);
                    continue;
                }

                if (!ends_with(name, ".lua") && !ends_with(name, ".luau")) continue;

                const std::string display = prefix + name;
                if (!names.insert(display).second) continue;
                out.push_back({ display, kind, full, "" });
            } while (FindNextFileA(handle, &data));

            FindClose(handle);
        }

        std::string replace_extension(std::string path, const char* extension)
        {
            const size_t dot = path.rfind('.');
            const size_t slash = path.find_last_of("\\/");
            if (dot != std::string::npos && (slash == std::string::npos || dot > slash))
            path.resize(dot);
            path += extension;
            return path;
        }

        void collect_captures(std::vector<ScriptEntry>& out, std::set<std::string>& names,
            const std::string& content, const std::string& dir)
        {
            const std::string index = ReadFileText(dir + "\\index.txt");
            size_t position = 0;
            while (position < index.size())
            {
                size_t end = index.find('\n', position);
                if (end == std::string::npos) end = index.size();

                std::string line = index.substr(position, end - position);
                position = end + 1;
                if (!line.empty() && line.back() == '\r') line.pop_back();

                const size_t first = line.find('|');
                if (first == std::string::npos) continue;

                const size_t second = line.find('|', first + 1);
                if (second == std::string::npos) continue;

                const std::string name = line.substr(0, first);

                const std::string file = line.substr(first + 1, second - first - 1);
                if (name.empty() || file.empty()) continue;

                if (name.rfind("core://scripts/", 0) == 0 && !content.empty())
                {
                    const std::string local = content + "\\scripts\\" + name.substr(15);
                    if (PathExists(local)) continue;
                }

                if (!names.insert(name).second) continue;

                const std::string source = replace_extension(file, ".luau");
                const std::string source_path = dir + "\\" + source;
                if (PathExists(source_path) && !ReadFileText(source_path).empty())
                {
                    out.push_back({ name, "game", source_path, "" });
                    continue;
                }

                const std::string error_path = replace_extension(file, ".error.txt");
                std::string note = DecompileBusy() ? "ember is decompiling this script in the background so press refresh" : "the game compiled this script but no srcy and can not be recovered :<";
                const std::string error = ReadFileText(dir + "\\" + error_path);
                if (!error.empty()) note += " " + error;
                out.push_back({ name, "game", "", note });
            }
        }

        // newest numeric folder wins (horrible)
        std::string latest_content()
        {
            const std::string versions = env_path("APPDATA") + "\\Luduvo\\Client\\content\\versions";
            std::string best;
            unsigned long long best_value = 0;

            WIN32_FIND_DATAA data;
            HANDLE handle = FindFirstFileA((versions + "\\*").c_str(), &data);
            if (handle == INVALID_HANDLE_VALUE)
                return "";

            do
            {
                if (!(data.dwFileAttributes & FILE_ATTRIBUTE_DIRECTORY))
                    continue;

                const std::string name = data.cFileName;
                if (name == "." || name == "..")
                    continue;

                char* end = nullptr;
                const unsigned long long value = strtoull(name.c_str(), &end, 10);
                if (end == name.c_str() || *end != 0)
                    continue;

                if (value >= best_value)
                {
                    best_value = value;
                    best = versions + "\\" + name;
                }
            } while (FindNextFileA(handle, &data));

            FindClose(handle);
            return best;
        }
    }

    void CollectScripts(std::vector<ScriptEntry>& out)
    {
        out.clear();
        std::set<std::string> names;

        const std::string captures = TempPath("ldv_scripts");
        StartDecompile(captures);

        scan_folder(ScriptsDir(), "", "local", 0, out, names);

        const std::string content = latest_content();
        if (!content.empty())
        {
            for (const char* folder : { "compat", "scripts", "core" }) scan_folder(content + "\\" + folder, std::string("Client/") + folder + "/", "client cache", 0, out, names);
        }

        collect_captures(out, names, content, captures);

        const std::string log = ClientLogTail(512 * 1024);
        size_t position = 0;
        while ((position = log.find("Script '", position)) != std::string::npos)
        {
            const size_t start = position + 8;
            const size_t end = log.find('\'', start);
            if (end == std::string::npos)
                break;

            size_t line_end = log.find('\n', end);
            if (line_end == std::string::npos)
                line_end = log.size();

            if (log.find(" loaded", end) < line_end)
            {
                std::string name = log.substr(start, end - start);
                if (!name.empty() && name[0] == '@')
                    name.erase(0, 1);

                std::string known = name;
                const size_t scheme = known.find("://");
                if (scheme != std::string::npos)
                    known.replace(scheme, 3, "/");

                if (!known.empty() && names.count("Client/" + known))
                {
                    position = line_end;
                    continue;
                }

                // core://scripts/X is the same file as scripts/X in the content cache
                std::string relative = known;
                if (relative.rfind("core/scripts/", 0) == 0)
                    relative.erase(0, 5);

                std::string source;
                if (!content.empty() && relative.rfind("scripts/", 0) == 0)
                {
                    source = content + "\\" + relative;
                    for (char& c : source) if (c == '/') c = '\\';
                    if (!PathExists(source)) source.clear();
                }

                bool listed = false;
                if (!source.empty())
                {
                    for (const ScriptEntry& entry : out) if (entry.path == source) { listed = true; break; }
                }

                if (!name.empty() && !listed && names.insert(name).second)
                {
                    if (!source.empty()) out.push_back({ name, "client cache", source, "" });
                    else out.push_back({ name, "client log", "", "the source is not on this computer: the server sends it with the place" });
                }
            }

            position = line_end;
        }
    }

    std::string ReadFileText(const std::string& path)
    {
        if (path.empty()) return "";

        FILE* file = fopen(path.c_str(), "rb");
        if (!file) return "";

        fseek(file, 0, SEEK_END);
        const long size = ftell(file);
        fseek(file, 0, SEEK_SET);
        if (size <= 0 || size > 2 * 1024 * 1024)
        {
            fclose(file);
            return "";
        }

        std::string text((size_t)size, '\0');
        const size_t read = fread(text.data(), 1, text.size(), file);
        fclose(file);
        text.resize(read);
        return text;
    }

    // tail, minus the torn first line
    std::string ClientLogTail(size_t limit)
    {
        const std::string path = env_path("LOCALAPPDATA") + "\\Luduvo\\client.log";
        FILE* file = fopen(path.c_str(), "rb");
        if (!file) return "";

        fseek(file, 0, SEEK_END);
        const long size = ftell(file);
        long start = size > (long)limit ? size - (long)limit : 0;
        fseek(file, start, SEEK_SET);

        std::string text((size_t)(size - start), '\0');
        const size_t read = fread(text.data(), 1, text.size(), file);
        fclose(file);
        text.resize(read);

        if (start > 0)
        {
            const size_t newline = text.find('\n');
            if (newline != std::string::npos) text.erase(0, newline + 1);
        }
        return text;
    }
}
