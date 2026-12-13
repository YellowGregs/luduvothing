#include "core/decompiler.h"
#include <atomic>
#include <thread>
#include <vector>
#include <windows.h>
#include "core/paths.h"

namespace ldv::core
{
    namespace
    {
        std::atomic<bool> g_busy{ false };

        bool has_pending(const std::string& dir)
        {
            WIN32_FIND_DATAA data;
            HANDLE handle = FindFirstFileA((dir + "\\*.luac").c_str(), &data);
            if (handle == INVALID_HANDLE_VALUE) return false;

            bool pending = false;
            do
            {
                const std::string file = data.cFileName;
                if (file.size() <= 5 || file.compare(file.size() - 5, 5, ".luac") != 0) continue;

                const std::string base = file.substr(0, file.size() - 5);
                if (PathExists(dir + "\\" + base + ".luau")) continue;
                if (PathExists(dir + "\\" + base + ".error.txt")) continue;

                pending = true;
                break;
            } while (FindNextFileA(handle, &data));

            FindClose(handle);
            return pending;
        }

        void run(const std::string& dir)
        {
            const std::string decompiler = ExeDir() + "ldv_decomp.exe";
            if (has_pending(dir) && PathExists(decompiler))
            {
                std::string command = "\"" + decompiler + "\" --dir \"" + dir + "\"";
                std::vector<char> buffer(command.begin(), command.end());
                buffer.push_back(0);

                STARTUPINFOA startup{};
                startup.cb = sizeof(startup);
                startup.dwFlags = STARTF_USESHOWWINDOW;
                startup.wShowWindow = SW_HIDE;

                PROCESS_INFORMATION process{};
                if (CreateProcessA(nullptr, buffer.data(), nullptr, nullptr, FALSE, CREATE_NO_WINDOW,
                    nullptr, nullptr, &startup, &process))
                {
                    // todo: unluau can hang, make the timeout configurable
                    if (WaitForSingleObject(process.hProcess, 10000) == WAIT_TIMEOUT) TerminateProcess(process.hProcess, 1);
                    CloseHandle(process.hThread);
                    CloseHandle(process.hProcess);
                }
            }

            g_busy = false;
        }
    }

    void StartDecompile(const std::string& dir)
    {
        if (dir.empty() || !has_pending(dir)) return;

        bool expected = false;
        if (!g_busy.compare_exchange_strong(expected, true)) return;

        try
        {
            std::thread([dir] { run(dir); }).detach();
        }
        catch (...)
        {
            g_busy = false;
        }
    }

    bool DecompileBusy()
    {
        return g_busy.load();
    }
}
