#pragma once

#include <cstddef>
#include <cstdint>

namespace ldv::game
{
    using ExecuteFn = void(__fastcall*)(void* state);
    using LoadFn = int(__fastcall*)(void* state, const char* chunkname, const char* data, size_t size, int env);
    using NewThreadFn = void*(__fastcall*)(void* state);
    using PCallFn = int(__fastcall*)(void* state, int nargs, int nresults, int errfunc);
    using GetTopFn = int(__fastcall*)(void* state);
    using SetTopFn = void(__fastcall*)(void* state, int index);
    using ToLStringFn = const char*(__fastcall*)(void* state, int index, size_t* len);
    using PushValueFn = void(__fastcall*)(void* state, int index);
    using PushThreadFn = void(__fastcall*)(void* state);
    using GetFieldFn = int(__fastcall*)(void* state, int index, const char* key);
    using GetFEnvFn = void(__fastcall*)(void* state, int index);
    using CreateTableFn = void(__fastcall*)(void* state, int array_size, int hash_size);
    using SetMetatableFn = void(__fastcall*)(void* state, int index);
    using SetFieldFn = void(__fastcall*)(void* state, int index, const char* key);
    using TypeFn = int(__fastcall*)(void* state, int index);
    using CFn = int(__fastcall*)(void* state);
    using PushCClosureFn = void(__fastcall*)(void* state, CFn fn, const char* debugname, int nup, void* cont);
    using NewGcoFn = void*(__fastcall*)(void* state, size_t size, unsigned char memcat, int type, int flag);
    using BarrierFn = void(__fastcall*)(void* state, void* owner, void* value);
    using PushStringFn = const char*(__fastcall*)(void* state, const char* value);
    using PushIntegerFn = void(__fastcall*)(void* state, int value);
    using PushNilFn = void(__fastcall*)(void* state);
    using GetMetatableFn = int(__fastcall*)(void* state, int index);
    using NextFn = int(__fastcall*)(void* state, int index);
    using RawSetFn = void(__fastcall*)(void* state, int index);
    using NamecallAtomFn = const char*(__fastcall*)(void* state, int* atom);
    using TopointerFn = const void*(__fastcall*)(void* state, int index);
    using ToBooleanFn = int(__fastcall*)(void* state, int index);
    using PushBooleanFn = void(__fastcall*)(void* state, int value);
    using ToIntegerFn = long long(__fastcall*)(void* state, int index, int* isnum);

    struct TValue
    {
        union
        {
            void* gc;
            double number;
        } value;
        unsigned int extra;
        unsigned int tt;
    };

    struct Closure
    {
        unsigned char tt, marked, memcat;
        unsigned char isC, nupvalues, stacksize, preload;
        void* gclist;
        void* env;
        union
        {
            struct {
                void* f;
                void* cont;
                void* debugname;
                TValue upvals[1];
            } c;
            struct {
                void* p;
                TValue uprefs[1];
            } l;
        };
    };

    constexpr int kLuaStateTop = 8;
    constexpr int kLuaStateMemcat = 4;
    constexpr int kLuaStateGlobal = 0x18;
    constexpr unsigned int kLuaUpvalTag = 16;
    constexpr int kTableReadonly = 4;

    extern ExecuteFn g_execute;
    extern LoadFn g_load;
    extern NewThreadFn g_newthread;
    extern PCallFn g_pcall;
    extern GetTopFn g_gettop;
    extern SetTopFn g_settop;
    extern ToLStringFn g_tolstring;
    extern PushValueFn g_pushvalue;
    extern PushThreadFn g_pushthread;
    extern GetFieldFn g_getfield;
    extern GetFEnvFn g_getfenv;
    extern PushCClosureFn g_pushcclosure;
    extern PushStringFn g_pushstring;
    extern PushIntegerFn g_pushinteger;
    extern PushNilFn g_pushnil;
    extern GetMetatableFn g_getmetatable;
    extern NextFn g_next;
    extern RawSetFn g_rawset;
    extern NamecallAtomFn g_namecallatom;
    extern TopointerFn g_topointer;
    extern ToBooleanFn g_toboolean;
    extern PushBooleanFn g_pushboolean;
    extern ToIntegerFn g_tointeger;
    extern NewGcoFn g_newgco;
    extern BarrierFn g_barrier;
    extern CreateTableFn g_createtable;
    extern SetMetatableFn g_setmetatable;
    extern SetFieldFn g_setfield;
    extern TypeFn g_type;

    void log_line(const char* format, ...);
    void init_vm(uintptr_t base);
    int closure_nupvalues(Closure* closure);
    void safe_barrier(void* state, void* owner, void* value);
    void push_tvalue(void* state, const TValue* value);
}
