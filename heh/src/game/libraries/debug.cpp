#include "game/libraries/debug.h"
#include "config/offsets.h"
#include "game/vm.h"

namespace ldv::game
{
    using namespace ldv::config;

    namespace
    {
        // C values are inline, lua points at a UpVal (value pointer at +8)
        TValue* upvalue_slot(Closure* closure, int index)
        {
            if (!closure || index < 1 || index > closure_nupvalues(closure)) return nullptr;

            if (closure->isC) return &closure->c.upvals[index - 1];

            TValue* ref = &closure->l.uprefs[index - 1];
            if (ref->tt == kLuaUpvalTag)
            {
                void* upvalue = ref->value.gc;
                return upvalue ? *(TValue**)((char*)upvalue + 8) : nullptr;
            }
            return ref;
        }
    }

    int __fastcall debug_getupvalue_fn(void* state)
    {
        if (g_type(state, 1) != kLuaFunction)
        {
            g_pushnil(state);
            return 1;
        }

        auto* closure = (Closure*)g_topointer(state, 1);
        const TValue* value = upvalue_slot(closure, (int)g_tointeger(state, 2, nullptr));
        if (!value)
        {
            g_pushnil(state);
            return 1;
        }

        push_tvalue(state, value);
        return 1;
    }

    int __fastcall debug_getupvalues_fn(void* state)
    {
        if (g_type(state, 1) != kLuaFunction)
        {
            g_pushnil(state);
            return 1;
        }

        auto* closure = (Closure*)g_topointer(state, 1);
        if (!closure)
        {
            g_pushnil(state);
            return 1;
        }

        const int count = closure_nupvalues(closure);
        g_createtable(state, count, 0);
        const int table = g_gettop(state);
        for (int i = 1; i <= count; i++)
        {
            const TValue* value = upvalue_slot(closure, i);
            g_pushinteger(state, i);
            if (value)
                push_tvalue(state, value);
            else
                g_pushnil(state);

            g_rawset(state, table);
        }
        return 1;
    }

    int __fastcall debug_setupvalue_fn(void* state)
    {
        if (g_type(state, 1) != kLuaFunction)
            return 0;

        auto* closure = (Closure*)g_topointer(state, 1);
        TValue* slot = upvalue_slot(closure, (int)g_tointeger(state, 2, nullptr));
        if (!slot)
            return 0;

        const TValue* value = *(TValue**)((char*)state + kLuaStateTop) - 1;
        *slot = *value;
        // barrier the new value or the GC can free it
        if (value->tt >= kLuaString) safe_barrier(state, closure, value->value.gc);
        return 0;
    }

    int __fastcall debug_getinfo_fn(void* state)
    {
        if (g_type(state, 1) != kLuaFunction)
        {
            g_pushnil(state);
            return 1;
        }

        auto* closure = (Closure*)g_topointer(state, 1);
        if (!closure)
        {
            g_pushnil(state);
            return 1;
        }

        g_createtable(state, 0, 3);
        g_pushstring(state, closure->isC ? "C" : "Lua");
        g_setfield(state, -2, "what");
        g_pushinteger(state, closure_nupvalues(closure));
        g_setfield(state, -2, "nups");
        return 1;
    }

    void register_debug(void* thread, int table)
    {
        // game debug is readonly, so chain to it and add ours
        g_getfield(thread, table, "debug");
        const bool has_debug = g_type(thread, -1) == kLuaTable;
        g_createtable(thread, 0, 6);
        if (has_debug)
        {
            g_pushvalue(thread, -2);
            g_setfield(thread, -2, "__index");
        }
        g_pushcclosure(thread, debug_getupvalue_fn, "getupvalue", 0, nullptr);
        g_setfield(thread, -2, "getupvalue");
        g_pushcclosure(thread, debug_getupvalues_fn, "getupvalues", 0, nullptr);
        g_setfield(thread, -2, "getupvalues");
        g_pushcclosure(thread, debug_setupvalue_fn, "setupvalue", 0, nullptr);
        g_setfield(thread, -2, "setupvalue");
        g_pushcclosure(thread, debug_getinfo_fn, "getinfo", 0, nullptr);
        g_setfield(thread, -2, "getinfo");
        g_setfield(thread, table, "debug");
        g_settop(thread, -2);
    }
}
