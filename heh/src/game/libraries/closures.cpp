#include "game/libraries/closures.h"
#include "config/offsets.h"
#include "game/vm.h"

namespace ldv::game
{
    using namespace ldv::config;

    // todo: newcclosure is a plain copy, it does not wrap the function at all
    int __fastcall newcclosure_fn(void* state)
    {
        g_pushvalue(state, 1);
        return 1;
    }

    int __fastcall hookfunction_fn(void* state)
    {
        if (g_type(state, 1) != kLuaFunction || g_type(state, 2) != kLuaFunction)
        {
            g_pushnil(state);
            return 1;
        }

        auto* target = (Closure*)g_topointer(state, 1);
        auto* hook = (Closure*)g_topointer(state, 2);
        if (!target || !hook)
        {
            g_pushnil(state);
            return 1;
        }

        const int target_count = closure_nupvalues(target);
        const int hook_count = closure_nupvalues(hook);

        // C hooks write one slot past their upvalues, so a Lua target needs +1
        const int needed = (hook->isC && !target->isC) ? hook_count + 1 : hook_count;
        if (needed > target_count)
        {
            g_pushnil(state);
            return 1;
        }

        if (target->isC)
        {
            // C values are inline so we rebuild one on the stack
            TValue* top = *(TValue**)((char*)state + kLuaStateTop);
            for (int i = 0; i < target_count; i++) top[i] = target->c.upvals[i];
            *(TValue**)((char*)state + kLuaStateTop) = top + target_count;
            g_pushcclosure(state, (CFn)target->c.f, nullptr, target_count, target->c.cont);
        }
        else
        {
            // header + one TValue per upvalue
            const size_t size = 0x30 + 0x10 * target_count;
            void* raw = g_newgco(state, size, *(unsigned char*)((char*)state + kLuaStateMemcat), 8, 0);
            if (!raw)
            {
                g_pushnil(state);
                return 1;
            }

            auto* clone = (Closure*)raw;
            clone->tt = 8;
            clone->marked = *(unsigned char*)(*(char**)((char*)state + kLuaStateGlobal) + 0x20) & 3;
            clone->memcat = *(unsigned char*)((char*)state + kLuaStateMemcat);
            clone->isC = 0;
            clone->nupvalues = target->nupvalues;
            clone->stacksize = target->stacksize;
            clone->preload = 0;
            clone->gclist = nullptr;
            clone->env = target->env;
            clone->l.p = target->l.p;
            for (int i = 0; i < target_count; i++) clone->l.uprefs[i] = target->l.uprefs[i];

            g_pushvalue(state, 1);
            TValue* slot = *(TValue**)((char*)state + kLuaStateTop) - 1;
            slot->value.gc = clone;
        }

        target->isC = hook->isC;
        target->nupvalues = hook->nupvalues;
        target->stacksize = hook->stacksize;
        target->preload = hook->preload;
        target->env = hook->env;
        safe_barrier(state, target, target->env);
        if (hook->isC)
        {
            target->c.f = hook->c.f;
            target->c.cont = hook->c.cont;
            target->c.debugname = hook->c.debugname;
            for (int i = 0; i < hook_count; i++) target->c.upvals[i] = hook->c.upvals[i];
            for (int i = 0; i < hook_count; i++) if (hook->c.upvals[i].value.gc) safe_barrier(state, target, hook->c.upvals[i].value.gc);
        }
        else
        {
            target->l.p = hook->l.p;
            for (int i = 0; i < hook_count; i++) target->l.uprefs[i] = hook->l.uprefs[i];
            if (target->marked & 4)
            {
                safe_barrier(state, target, target->l.p);
                for (int i = 0; i < hook_count; i++) safe_barrier(state, target, target->l.uprefs[i].value.gc);
            }
        }
        return 1;
    }

    int __fastcall hookmetamethod_fn(void* state)
    {
        const char* name = g_tolstring(state, 2, nullptr);
        if (name == nullptr) return 0;

        unsigned char* table = nullptr;
        bool was_readonly = false;
        if (g_type(state, 1) == kLuaTable)
        {
            table = (unsigned char*)g_topointer(state, 1);
            if (table)
            {
                was_readonly = (table[kTableReadonly] & 1) != 0;
                table[kTableReadonly] &= ~1;
            }
        }

        if (!g_getmetatable(state, 1))
        {
            if (table && was_readonly) table[kTableReadonly] |= 1;
            g_pushnil(state);
            return 1;
        }

        // copy the metatable, change one key, leave the games copy alone
        const int mt = g_gettop(state);
        g_createtable(state, 0, 4);
        const int copy = g_gettop(state);

        g_pushnil(state);
        while (g_next(state, mt))
        {
            g_pushvalue(state, -2);
            g_pushvalue(state, -2);
            g_rawset(state, copy);
            g_settop(state, -2);
        }

        g_getfield(state, copy, name);
        g_pushvalue(state, 3);
        g_setfield(state, copy, name);

        g_pushvalue(state, copy);
        g_setmetatable(state, 1);
        if (table && was_readonly) table[kTableReadonly] |= 1;
        return 1;
    }

    void register_closures(void* thread, int table)
    {
        g_pushcclosure(thread, hookfunction_fn, "hookfunction", 0, nullptr);
        g_setfield(thread, table, "hookfunction");
        g_pushcclosure(thread, newcclosure_fn, "newcclosure", 0, nullptr);
        g_setfield(thread, table, "newcclosure");
        g_pushcclosure(thread, hookmetamethod_fn, "hookmetamethod", 0, nullptr);
        g_setfield(thread, table, "hookmetamethod");
    }
}
