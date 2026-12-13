#include "game/hooks.h"
#include "MinHook.h"
#include "config/offsets.h"
#include "game/capture.h"
#include "game/environment.h"
#include "game/vm.h"

namespace ldv::game
{
    using namespace ldv::config;

    namespace
    {
        int __fastcall load_detour(void* state, const char* chunkname, const char* data, size_t size, int env)
        {
            // env is filled after this returns, so keep the first table as fallback (plz no lua here)
            if (env != 0 && env != kGlobalsIndex && g_type(state, env) == kLuaTable)
            {
                g_getfield(state, kRegistryIndex, "ldv_env_any");
                const bool have_any = g_type(state, -1) == kLuaTable;
                g_settop(state, -1);
                if (!have_any)
                {
                    g_pushvalue(state, env);
                    g_setfield(state, kRegistryIndex, "ldv_env_any");
                }
            }

            const int result = g_load(state, chunkname, data, size, env);
            if (result == 0)
            {
                g_getfenv(state, -1);
                if (g_type(state, -1) == kLuaTable)
                {
                    g_getfield(state, kRegistryIndex, "ldv_env_any");
                    const bool have_any = g_type(state, -1) == kLuaTable;
                    g_settop(state, -1);
                    if (!have_any)
                    {
                        g_pushvalue(state, -1);
                        g_setfield(state, kRegistryIndex, "ldv_env_any");
                    }
                }
                g_settop(state, -2);
            }

            if (result == 0)
                capture_loaded_script(chunkname, data, size);
            return result;
        }

        void __fastcall detour(void* state)
        {
            // execute ticks constantly, so check the event only when idle
            if (!g_busy && WaitForSingleObject(g_event, 0) == WAIT_OBJECT_0)
            {
                g_busy = true;
                run_job(state);
                g_busy = false;
            }

            g_execute(state);
        }
    }

    bool install_hooks(uintptr_t base)
    {
        if (MH_Initialize() != MH_OK)
        {
            // log_line("failed 1: minhook init");
            return false;
        }
        if (MH_CreateHook((void*)(base + kLuauExecute), &detour, (void**)&g_execute) != MH_OK)
        {
            // log_line("failed 2: create hook");
            MH_Uninitialize();
            return false;
        }
        if (MH_CreateHook((void*)(base + kLuauLoad), &load_detour, (void**)&g_load) != MH_OK)
        {
            // log_line("failed 3: script hook");
            MH_Uninitialize();
            return false;
        }
        if (MH_EnableHook((void*)(base + kLuauExecute)) != MH_OK || MH_EnableHook((void*)(base + kLuauLoad)) != MH_OK)
        {
            // log_line("failed 4: enable hook");
            MH_Uninitialize();
            return false;
        }
        return true;
    }
}
