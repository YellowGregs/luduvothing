#pragma once
#include <chrono>
#include <cstdio>
#include <ctime>
#include "core/paths.h"
#include "core/protocol.h"

namespace ldv::core // loggy stuff heh
{
    inline void LogLine(const char* text)
    {
        const auto now = std::chrono::system_clock::now();
        const auto ms = std::chrono::duration_cast<std::chrono::milliseconds>(now.time_since_epoch()).count() % 1000;
        const std::time_t seconds = std::chrono::system_clock::to_time_t(now);
        std::tm utc{};
        gmtime_s(&utc, &seconds);

        char stamp[32];
        std::strftime(stamp, sizeof(stamp), "%Y-%m-%dT%H:%M:%S", &utc);

        FILE* file = fopen(TempPath(Protocol::kLogFile).c_str(), "a");
        if (!file) return;
        fprintf(file, "%s.%03lldZ [ember] %s\n", stamp, (long long)ms, text);
        fclose(file);
    }
}
