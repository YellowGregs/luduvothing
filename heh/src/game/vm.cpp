#include "game/vm.h"
#include <cstdarg>
#include <cstdio>
#include "config/offsets.h"
#include "core/logging.h"

namespace ldv::game
{
    using namespace ldv::config;

    ExecuteFn g_execute = nullptr;
    LoadFn g_load = nullptr;
    NewThreadFn g_newthread = nullptr;
    PCallFn g_pcall = nullptr;
    GetTopFn g_gettop = nullptr;
    SetTopFn g_settop = nullptr;
    ToLStringFn g_tolstring = nullptr;
    PushValueFn g_pushvalue = nullptr;
    PushThreadFn g_pushthread = nullptr;
    GetFieldFn g_getfield = nullptr;
    GetFEnvFn g_getfenv = nullptr;
    PushCClosureFn g_pushcclosure = nullptr;
    PushStringFn g_pushstring = nullptr;
    PushIntegerFn g_pushinteger = nullptr;
    PushNilFn g_pushnil = nullptr;
    GetMetatableFn g_getmetatable = nullptr;
    NextFn g_next = nullptr;
    RawSetFn g_rawset = nullptr;
    NamecallAtomFn g_namecallatom = nullptr;
    TopointerFn g_topointer = nullptr;
    ToBooleanFn g_toboolean = nullptr;
    PushBooleanFn g_pushboolean = nullptr;
    ToIntegerFn g_tointeger = nullptr;
    NewGcoFn g_newgco = nullptr;
    BarrierFn g_barrier = nullptr;
    CreateTableFn g_createtable = nullptr;
    SetMetatableFn g_setmetatable = nullptr;
    SetFieldFn g_setfield = nullptr;
    TypeFn g_type = nullptr;

    void log_line(const char* format, ...)
    {
        char text[1024];
        va_list args;
        va_start(args, format);
        vsnprintf(text, sizeof(text), format, args);
        va_end(args);

        ldv::core::LogLine(text);
    }

    void init_vm(uintptr_t base)
    {
        g_execute = (ExecuteFn)(base + kLuauExecute);
        g_load = (LoadFn)(base + kLuauLoad);
        g_getfield = (GetFieldFn)(base + kLuaGetField);
        g_getfenv = (GetFEnvFn)(base + kLuaGetFEnv);
        g_type = (TypeFn)(base + kLuaType);
        g_pushvalue = (PushValueFn)(base + kLuaPushValue);
        g_pushthread = (PushThreadFn)(base + kLuaPushThread);
        g_pushcclosure = (PushCClosureFn)(base + kLuaPushCClosure);
        g_pushstring = (PushStringFn)(base + kLuaPushString);
        g_pushinteger = (PushIntegerFn)(base + kLuaPushInteger);
        g_pushnil = (PushNilFn)(base + kLuaPushNil);
        g_getmetatable = (GetMetatableFn)(base + kLuaGetMetatable);
        g_next = (NextFn)(base + kLuaNext);
        g_rawset = (RawSetFn)(base + kLuaRawSet);
        g_namecallatom = (NamecallAtomFn)(base + kLuaNamecallAtom);
        g_topointer = (TopointerFn)(base + kLuaTopointer);
        g_toboolean = (ToBooleanFn)(base + kLuaToBoolean);
        g_pushboolean = (PushBooleanFn)(base + kLuaPushBoolean);
        g_newgco = (NewGcoFn)(base + kLuaMNewgco);
        g_barrier = (BarrierFn)(base + kLuaCBarrier);
        g_createtable = (CreateTableFn)(base + kLuaCreateTable);
        g_setmetatable = (SetMetatableFn)(base + kLuaSetMetatable);
        g_setfield = (SetFieldFn)(base + kLuaSetField);
        g_newthread = (NewThreadFn)(base + kLuaNewThread);
        g_pcall = (PCallFn)(base + kLuaPCall);
        g_gettop = (GetTopFn)(base + kLuaGetTop);
        g_settop = (SetTopFn)(base + kLuaSetTop);
        g_tolstring = (ToLStringFn)(base + kLuaToLString);
        g_tointeger = (ToIntegerFn)(base + kLuaToIntegerX);
    }

    constexpr int kProtoNups = 3;

    int closure_nupvalues(Closure* closure)
    {
        if (!closure) return 0;
        if (closure->isC) return closure->nupvalues;
        // todo: Proto::nups is +3 here, verify it on the next Luau update
        const unsigned char* proto = (const unsigned char*)closure->l.p;
        return proto ? proto[kProtoNups] : 0;
    }

    void safe_barrier(void* state, void* owner, void* value)
    {
        if (!state || !owner || !value) return;
        // luaC_barrier_ only takes a white value from a black owner
        const unsigned char owner_marked = *(unsigned char*)((char*)owner + 1);
        const unsigned char value_marked = *(unsigned char*)((char*)value + 1);
        if ((owner_marked & 4) && (value_marked & 3) == 3) g_barrier(state, owner, value);
    }

    void push_tvalue(void* state, const TValue* value)
    {
        TValue* top = *(TValue**)((char*)state + kLuaStateTop);
        *top = *value;
        *(TValue**)((char*)state + kLuaStateTop) = top + 1;
    }
}
