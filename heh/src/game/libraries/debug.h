#pragma once

namespace ldv::game
{
    int __fastcall debug_getupvalue_fn(void* state);
    int __fastcall debug_getupvalues_fn(void* state);
    int __fastcall debug_setupvalue_fn(void* state);
    int __fastcall debug_getinfo_fn(void* state);

    void register_debug(void* thread, int table);
}
