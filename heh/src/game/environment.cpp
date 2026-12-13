#include "game/environment.h"
#include <vector>
#include "config/offsets.h"
#include "core/jobs.h"
#include "game/libraries/closures.h"
#include "game/libraries/debug.h"
#include "game/libraries/misc.h"
#include "game/libraries/reflection.h"
#include "game/vm.h"

namespace ldv::game
{
    using namespace ldv::config;

    namespace
    {
        // games tables are frozen, so a raw getfield that has a missing member will abort //  probe inside pcall read the result or something like that kinda forgot FUCKKKKK sdfnkjlofdsoijriofjwerajfw
        int __fastcall probe_api(void* state)
        {
            g_getfield(state, 1, "World");
            if (g_type(state, -1) != 0) return 1;

            g_settop(state, 1);
            g_getfield(state, 1, "game");
            if (g_type(state, -1) == 0) return 0;

            g_getfield(state, -1, "World");
            if (g_type(state, -1) != 0) return 1;

            g_getfield(state, -2, "Players");
            return g_type(state, -1) != 0 ? 1 : 0;
        }

        bool env_has_api(void* state, int env)
        {
            const int top = g_gettop(state);
            if (env < 0 && env > -10000) env = top + env + 1;

            g_pushcclosure(state, probe_api, "ldv_probe", 0, nullptr);
            g_pushvalue(state, env);
            const int result = g_pcall(state, 1, 1, 0);
            const bool found = result == 0 && g_type(state, -1) != 0;
            g_settop(state, top);
            return found;
        }
    }

    void run_job(void* state)
    {
        std::vector<unsigned char> bytecode;
        if (!ldv::core::ReadJob(bytecode))
        {
            log_line("result: failed: no job");
            return;
        }

        // the game loads scripts with env=0, and the global table is the script env so i fucked up like a hour ago..
        {
            const int base = g_gettop(state);
            g_pushthread(state);
            g_getfenv(state, -1);
            if (g_type(state, -1) == kLuaTable && env_has_api(state, -1))
            {
                g_pushvalue(state, -1);
                g_setfield(state, kRegistryIndex, "ldv_env");
            }
            g_settop(state, base);
        }

        const int top = g_gettop(state);
        void* thread = g_newthread(state);
        int load = -1;
        int call = -1;
        const char* error = "";

        if (thread)
        {
            int env = 0;
            g_getfield(thread, kRegistryIndex, "ldv_env");
            if (g_type(thread, -1) == kLuaTable && env_has_api(thread, -1)) env = g_gettop(thread);
            else
                g_settop(thread, 0);

            if (env == 0)
            {
                g_getfield(thread, kRegistryIndex, "ldv_env_any");
                if (g_type(thread, -1) == kLuaTable && env_has_api(thread, -1)) env = g_gettop(thread);
                else g_settop(thread, 0);
            }

         // some builds keep game in the globals. __index only reads it, sooo its safe
            if (env == 0 && env_has_api(thread, kGlobalsIndex))
            {
                g_pushvalue(thread, kGlobalsIndex);
                env = g_gettop(thread);
            }

            if (env == 0)
            {
                // no game API????? than we refuse rather than crashing the client so FUCK YOU luduvo your launcher suck ass or my code sucks :sob:
                // log_line("job env=none"); // this shit has been fixed
                log_line("failed: no game API: start ember after the game");
                g_settop(state, top);
                return;
            }

            // log_line("job env=%d type=%d", env, g_type(thread, env));

            g_pushvalue(thread, 1);
            g_setfield(thread, kRegistryIndex, "ldv_renv");

            //  writable globals with the frozen env as __index
            g_createtable(thread, 0, 1);
            g_createtable(thread, 0, 1);
            g_pushvalue(thread, 1);
            g_setfield(thread, 3, "__index");
            g_setmetatable(thread, 2);

            // shared genv table, also proxied to the frozen env hahHAHAHHAH
            g_getfield(thread, kRegistryIndex, "ldv_genv");
            if (g_type(thread, -1) != kLuaTable)
            {
                g_settop(thread, 2);
                g_createtable(thread, 0, 1);
                g_pushvalue(thread, 3);
                g_setfield(thread, kRegistryIndex, "ldv_genv");
            }

            g_createtable(thread, 0, 1);
            g_pushvalue(thread, 1);
            g_setfield(thread, 4, "__index");
            g_setmetatable(thread, 3);

            register_misc(thread, 2);
            register_reflection(thread, 2);
            register_closures(thread, 2);
            register_debug(thread, 2);

            load = g_load(thread, "@ldv_exec", (const char*)bytecode.data(), bytecode.size(), 2);
            if (load == 0)
            {
                call = g_pcall(thread, 0, 0, 0);
                if (call != 0) error = g_tolstring(thread, -1, nullptr);
            }
            else
            {
                error = g_tolstring(thread, -1, nullptr);
            }
        }

        g_settop(state, top);

        if (load == 0 && call == 0) log_line("result: ok");
        else if (error && error[0]) log_line("result: failed: %s", error);
        else log_line("result: failed");
    }
}
