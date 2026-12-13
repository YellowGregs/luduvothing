#include "core/process.h"
#include <cstring>
#include <tlhelp32.h>
#include "core/paths.h"
#include "core/protocol.h"

namespace ldv::core
{
    namespace
    {
        DWORD newest_process(const char* name)
        {
            // fixme: this keeps the last match, not the newest process (i coded this part first and i coded it horribly :sob:)
            HANDLE snapshot = CreateToolhelp32Snapshot(TH32CS_SNAPPROCESS, 0);
            if (snapshot == INVALID_HANDLE_VALUE)
                return 0;

            PROCESSENTRY32 entry = {};
            entry.dwSize = sizeof(entry);
            DWORD pid = 0;

            if (Process32First(snapshot, &entry))
            {
                do
                {
                    if (_stricmp(entry.szExeFile, name) == 0) pid = entry.th32ProcessID;
                }
                while (Process32Next(snapshot, &entry));
            }

            CloseHandle(snapshot);
            return pid;
        }

        struct WindowMatch
        {
            DWORD pid = 0;
            long area = 0;
        };

        BOOL CALLBACK find_game_window(HWND window, LPARAM param)
        {
            if (!IsWindowVisible(window) || IsIconic(window)) return TRUE;

            char name[64];
            if (GetClassNameA(window, name, 64) == 0 || _stricmp(name, "SDL_app") != 0) return TRUE;

            char title[128];
            if (GetWindowTextA(window, title, 128) == 0 || strstr(title, "Luduvo") == nullptr) return TRUE;

            RECT client;
            GetClientRect(window, &client);
            const long area = client.right * client.bottom;
            if (area < 320 * 200) return TRUE;

            DWORD pid = 0;
            GetWindowThreadProcessId(window, &pid);

            WindowMatch* match = (WindowMatch*)param;
            if (area > match->area || (area == match->area && pid > match->pid))
            {
                match->pid = pid;
                match->area = area;
            }
            return TRUE;
        }
    }

    DWORD FindClient()
    {
        WindowMatch match;
        EnumWindows(find_game_window, (LPARAM)&match);
        if (match.pid) return match.pid;
        return newest_process("LuduvoGame.exe");
    }

    bool IsRuntimeRunning()
    {
        HANDLE mutex = OpenMutexW(SYNCHRONIZE, FALSE, Protocol::kMutex);
        if (!mutex) return false;

        CloseHandle(mutex);
        return true;
    }

    std::string RuntimeDllPath()
    {
        return ExeDir() + Protocol::kRuntimeDll;
    }

    bool Inject(DWORD pid, const char* dll)
    {
        const DWORD access = PROCESS_CREATE_THREAD | PROCESS_VM_OPERATION | PROCESS_VM_WRITE | PROCESS_QUERY_INFORMATION;

        HANDLE process = OpenProcess(access, FALSE, pid);
        if (!process) return false;

        const size_t size = strlen(dll) + 1;

        void* memory = VirtualAllocEx(process, nullptr, size, MEM_COMMIT | MEM_RESERVE, PAGE_READWRITE);
        if (!memory)
        {
            CloseHandle(process);
            return false;
        }

        bool ok = WriteProcessMemory(process, memory, dll, size, nullptr) != 0;
        if (ok)
        {
            HMODULE kernel = GetModuleHandleA("kernel32.dll");
            const auto load_library = (LPTHREAD_START_ROUTINE)GetProcAddress(kernel, "LoadLibraryA");
            HANDLE thread = CreateRemoteThread(process, nullptr, 0, load_library, memory, 0, nullptr);
            if (thread)
            {
                WaitForSingleObject(thread, 10000);
                DWORD result = 0;
                GetExitCodeThread(thread, &result);
                ok = result != 0;
                CloseHandle(thread);
            }
            else
            {
                ok = false;
            }
        }

        VirtualFreeEx(process, memory, 0, MEM_RELEASE);
        CloseHandle(process);
        return ok;
    }
}
