#include <windows.h>
#include "config/offsets.h"
#include "core/logging.h"
#include "core/protocol.h"
#include "game/hooks.h"
#include "game/vm.h"

namespace ldv::game
{
    using namespace ldv::config;

    HANDLE g_event = nullptr;
    bool g_busy = false;

    namespace
    {
        using namespace ldv::core;

        HANDLE g_runtime_mutex = nullptr;

        void close_handles()
        {
            if (g_event)
            {
                CloseHandle(g_event);
                g_event = nullptr;
            }
            if (g_runtime_mutex)
            {
                CloseHandle(g_runtime_mutex);
                g_runtime_mutex = nullptr;
            }
        }

        DWORD WINAPI init_thread(LPVOID)
        {
            // stops a second DLL copy from hooking the process
            g_runtime_mutex = CreateMutexW(nullptr, FALSE, Protocol::kMutex);
            if (!g_runtime_mutex)
            {
                log_line("result: failed: runtime mutex");
                return 0;
            }
            if (GetLastError() == ERROR_ALREADY_EXISTS)
            {
                CloseHandle(g_runtime_mutex);
                g_runtime_mutex = nullptr;
                log_line("runtime already loaded");
                return 0;
            }

            // hack: 200ms is just a guess for waiting on the luau module
            Sleep(200);

            const uintptr_t base = (uintptr_t)GetModuleHandleA(nullptr);
            const unsigned char* entry = (const unsigned char*)(base + kLuauExecute);
            log_line("base=%p execute=%02X %02X %02X %02X", (void*)base, entry[0], entry[1], entry[2], entry[3]);

            g_event = CreateEventW(nullptr, FALSE, FALSE, Protocol::kEvent);
            if (!g_event)
            {
                log_line("event failed: %lu", GetLastError());
                close_handles();
                return 0;
            }

            init_vm(base);
            if (!install_hooks(base))
            {
                close_handles();
                return 0;
            }

            return 0;
        }
    }

    void start_runtime()
    {
        CreateThread(nullptr, 0, init_thread, nullptr, 0, nullptr);
    }
}

BOOL WINAPI DllMain(HINSTANCE instance, DWORD reason, LPVOID)
{
    if (reason == DLL_PROCESS_ATTACH)
    {
        DisableThreadLibraryCalls(instance);
        ldv::game::start_runtime();
    }
    return TRUE;
}
