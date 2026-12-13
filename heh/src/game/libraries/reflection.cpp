#include "game/libraries/reflection.h"
#include "config/offsets.h"
#include "game/vm.h"

namespace ldv::game
{
    using namespace ldv::config;

    int __fastcall isreadonly_fn(void* state)
    {
        bool readonly = false;
        if (g_type(state, 1) == kLuaTable)
        {
            const unsigned char* table = (const unsigned char*)g_topointer(state, 1);
            // readonly is bit 0 in the table header
            if (table) readonly = (table[kTableReadonly] & 1) != 0;
        }
        g_pushboolean(state, readonly ? 1 : 0);
        return 1;
    }

    int __fastcall setreadonly_fn(void* state)
    {
        if (g_type(state, 1) == kLuaTable)
        {
            unsigned char* table = (unsigned char*)g_topointer(state, 1);
            if (table)
            {
                if (g_toboolean(state, 2)) table[kTableReadonly] |= 1;
                else table[kTableReadonly] &= ~1;
            }
        }
        return 0;
    }

    int __fastcall make_writeable_fn(void* state)
    {
        if (g_type(state, 1) == kLuaTable)
        {
            unsigned char* table = (unsigned char*)g_topointer(state, 1);
            if (table) table[kTableReadonly] &= ~1;
        }
        g_pushvalue(state, 1);
        return 1;
    }

    int __fastcall getrawmetatable_fn(void* state)
    {
        // getmetatable leaves the stack alone, so push nil
        if (!g_getmetatable(state, 1)) g_pushnil(state);
        return 1;
    }

    int __fastcall setrawmetatable_fn(void* state)
    {
        unsigned char* table = nullptr;
        bool was_readonly = false;
        if (g_type(state, 1) == kLuaTable)
        {
            table = (unsigned char*)g_topointer(state, 1);
            // setmetatable fails on readonly, so drop the bit first
            if (table)
            {
                was_readonly = (table[kTableReadonly] & 1) != 0;
                table[kTableReadonly] &= ~1;
            }
        }
        g_pushvalue(state, 2);
        g_setmetatable(state, 1);
        if (table && was_readonly)
            table[kTableReadonly] |= 1;
        return 0;
    }

    int __fastcall getnamecallmethod_fn(void* state)
    {
        const char* name = g_namecallatom(state, nullptr);
        if (name)
            g_pushstring(state, name);
        else
            g_pushnil(state);
        return 1;
    }

    void register_reflection(void* thread, int table)
    {
        g_pushcclosure(thread, getrawmetatable_fn, "getrawmetatable", 0, nullptr);
        g_setfield(thread, table, "getrawmetatable");
        g_pushcclosure(thread, isreadonly_fn, "isreadonly", 0, nullptr);
        g_setfield(thread, table, "isreadonly");
        g_pushcclosure(thread, setreadonly_fn, "setreadonly", 0, nullptr);
        g_setfield(thread, table, "setreadonly");
        g_pushcclosure(thread, make_writeable_fn, "make_writeable", 0, nullptr);
        g_setfield(thread, table, "make_writeable");
        g_pushcclosure(thread, setrawmetatable_fn, "setrawmetatable", 0, nullptr);
        g_setfield(thread, table, "setrawmetatable");
        g_pushcclosure(thread, getnamecallmethod_fn, "getnamecallmethod", 0, nullptr);
        g_setfield(thread, table, "getnamecallmethod");
    }
}
