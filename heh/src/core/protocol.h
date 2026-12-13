#pragma once

namespace ldv::core::Protocol
{
    constexpr wchar_t kEvent[] = L"Local\\ldv_exec";
    constexpr wchar_t kMutex[] = L"Local\\ldv_runtime";

    constexpr char kJobFile[] = "ldv_job.bc";
    constexpr char kLogFile[] = "ember.log";
    constexpr char kRuntimeDll[] = "ember.dll";
}
