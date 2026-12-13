#pragma once

namespace ldv::game
{
    int __fastcall getrawmetatable_fn(void* state);
    int __fastcall setrawmetatable_fn(void* state);
    int __fastcall isreadonly_fn(void* state);
    int __fastcall setreadonly_fn(void* state);
    int __fastcall make_writeable_fn(void* state);
    int __fastcall getnamecallmethod_fn(void* state);

    void register_reflection(void* thread, int table);
}
