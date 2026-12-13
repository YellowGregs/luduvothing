#pragma once

namespace ldv::game
{
    int __fastcall newcclosure_fn(void* state);
    int __fastcall hookfunction_fn(void* state);
    int __fastcall hookmetamethod_fn(void* state);

    void register_closures(void* thread, int table);
}
