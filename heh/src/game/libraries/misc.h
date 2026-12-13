#pragma once

namespace ldv::game
{
    int __fastcall getgenv_fn(void* state);
    int __fastcall getrenv_fn(void* state);
    int __fastcall getreg_fn(void* state);
    int __fastcall identify_fn(void* state);
    int __fastcall getname_fn(void* state);
    int __fastcall getidentity_fn(void* state);
    int __fastcall setidentity_fn(void* state);

    void register_misc(void* thread, int table);
}
