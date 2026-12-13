#pragma once
#include <cstdint>

namespace ldv::config
{
    // todo: these move every build, pattern-scan them instead of hardcoding
    // #define EMBER_DUMP_OFFSETS 1 // turn on when the table breaks
    constexpr uintptr_t kLuauExecute = 0x9BCEC0; //pattern 41 57 41 56
    constexpr uintptr_t kLuauLoad = 0xAFCC80; // bytecode only
    constexpr uintptr_t kLuaNewThread = 0xA3310;
    constexpr uintptr_t kLuaPCall = 0xA6B00;
    constexpr uintptr_t kLuaGetTop = 0xA3470;
    constexpr uintptr_t kLuaSetTop = 0xA3480;
    constexpr uintptr_t kLuaToLString = 0xA40B0;
    constexpr uintptr_t kLuaPushValue = 0xA3860;
    constexpr uintptr_t kLuaPushThread = 0xA55F0;
    constexpr uintptr_t kLuaGetField = 0xA5780;
    constexpr uintptr_t kLuaGetFEnv = 0xA6220; // probable
    constexpr uintptr_t kLuaPushCClosure = 0xA51F0; // five args
    constexpr uintptr_t kLuaPushString = 0xA4FF0;
    constexpr uintptr_t kLuaPushInteger = 0xA4AD0;
    constexpr uintptr_t kLuaPushNil = 0xA4900;
    constexpr uintptr_t kLuaGetMetatable = 0xA6060;
    constexpr uintptr_t kLuaNext = 0xA7150;
    constexpr uintptr_t kLuaRawSet = 0xA65D0;
    constexpr uintptr_t kLuaNamecallAtom = 0xA42C0;
    constexpr uintptr_t kLuaTopointer = 0xA4870;
    constexpr uintptr_t kLuaToBoolean = 0xA3FA0;
    constexpr uintptr_t kLuaToIntegerX = 0xA3E00; // number converter (0xA4020 is the vector one)
    constexpr uintptr_t kLuaPushBoolean = 0xA5400;
    constexpr uintptr_t kLuaMNewgco = 0x9B4F70; // closure allocator
    constexpr uintptr_t kLuaCBarrier = 0x3D73C0; // luaC_barrier_
    constexpr uintptr_t kLuaCreateTable = 0xA5DC0;
    constexpr uintptr_t kLuaSetMetatable = 0xA6810;
    constexpr uintptr_t kLuaSetField = 0xA6420;
    constexpr uintptr_t kLuaType = 0xA39A0;

    constexpr int kLuaString = 5;
    constexpr int kLuaTable = 7; // live client reports 7, not 6
    constexpr int kLuaFunction = 8;
    constexpr int kRegistryIndex = -10000;
    constexpr int kGlobalsIndex = -10002;
}
