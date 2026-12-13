#include "game/libraries/misc.h"
#include "config/offsets.h"
#include "game/vm.h"

namespace ldv::game
{
    using namespace ldv::config;

    int __fastcall getgenv_fn(void* state)
    {
        g_getfield(state, kRegistryIndex, "ldv_genv");
        return 1;
    }

    int __fastcall getrenv_fn(void* state)
    {
        g_getfield(state, kRegistryIndex, "ldv_renv");
        // game may not have set the script env yet
        if (g_type(state, -1) != kLuaTable)
        {
            g_settop(state, -2);
            g_getfield(state, kRegistryIndex, "ldv_env");
        }
        return 1;
    }

    int __fastcall getreg_fn(void* state)
    {
        g_pushvalue(state, kRegistryIndex);
        return 1;
    }

    int __fastcall identify_fn(void* state)
    {
        g_pushstring(state, "ember");
        g_pushstring(state, "1.0.0");
        return 2;
    }

    int __fastcall getname_fn(void* state)
    {
        g_pushstring(state, "ember");
        return 1;
    }

    int __fastcall getidentity_fn(void* state)
    {
        g_pushinteger(state, 8); // 7 broke game.gui
        return 1;
    }

    // todo: setidentity is a stub, it does not change the identity
    int __fastcall setidentity_fn(void* state)
    {
        (void)state;
        return 0;
    }

    void register_misc(void* thread, int table)
    {
        g_pushcclosure(thread, getgenv_fn, "getgenv", 0, nullptr);
        g_setfield(thread, table, "getgenv");
        g_pushcclosure(thread, getrenv_fn, "getrenv", 0, nullptr);
        g_setfield(thread, table, "getrenv");
        g_pushcclosure(thread, getreg_fn, "getreg", 0, nullptr);
        g_setfield(thread, table, "getreg");
        g_pushcclosure(thread, identify_fn, "identifyexecutor", 0, nullptr);
        g_setfield(thread, table, "identifyexecutor");
        g_pushcclosure(thread, getname_fn, "getexecutorname", 0, nullptr);
        g_setfield(thread, table, "getexecutorname");
        g_pushcclosure(thread, getidentity_fn, "getidentity", 0, nullptr);
        g_setfield(thread, table, "getidentity");
        g_pushcclosure(thread, getidentity_fn, "getthreadidentity", 0, nullptr);
        g_setfield(thread, table, "getthreadidentity");
        g_pushcclosure(thread, setidentity_fn, "setthreadidentity", 0, nullptr);
        g_setfield(thread, table, "setthreadidentity");
        g_pushcclosure(thread, getidentity_fn, "getthreadcontext", 0, nullptr);
        g_setfield(thread, table, "getthreadcontext");
        g_pushcclosure(thread, setidentity_fn, "setthreadcontext", 0, nullptr);
        g_setfield(thread, table, "setthreadcontext");
    }
}
