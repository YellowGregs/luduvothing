#include "core/jobs.h"
#include <cstdio>
#include <windows.h>
#include "core/paths.h"
#include "core/protocol.h"

namespace ldv::core
{
    long LogSize()
    {
        const std::string path = TempPath(Protocol::kLogFile);
        FILE* file = fopen(path.c_str(), "rb");
        if (!file) return 0;
        fseek(file, 0, SEEK_END);
        const long size = ftell(file);
        fclose(file);
        return size;
    }

    std::string LastResult(long offset)
    {
        const std::string path = TempPath(Protocol::kLogFile);
        FILE* file = fopen(path.c_str(), "r");
        if (!file) return "";

        fseek(file, offset, SEEK_SET);
        std::string result;
        char buffer[512];
        while (fgets(buffer, sizeof(buffer), file))
        {
            std::string line = buffer;
            while (!line.empty() && (line.back() == '\n' || line.back() == '\r')) line.pop_back();
            const size_t position = line.find("result: ");
            if (position != std::string::npos) result = line.substr(position + 8);
        }
        fclose(file);

        if (result == "ok") return "job: ok";
        if (!result.empty()) return "job: " + result;
        return "";
    }

    bool SendJob(const std::string& bytecode, std::string& status)
    {
        const std::string path = TempPath(Protocol::kJobFile);
        FILE* file = fopen(path.c_str(), "wb");
        if (!file)
        {
            status = "cannot write job";
            return false;
        }

        fwrite(bytecode.data(), 1, bytecode.size(), file);
        fclose(file);

        HANDLE event = CreateEventW(nullptr, FALSE, FALSE, Protocol::kEvent);
        if (!event)
        {
            status = "event failed";
            return false;
        }

        SetEvent(event);
        CloseHandle(event);
        status = "sent " + std::to_string(bytecode.size()) + " bytes";
        return true;
    }

    bool ReadJob(std::vector<unsigned char>& out)
    {
        const std::string path = TempPath(Protocol::kJobFile);
        FILE* file = fopen(path.c_str(), "rb");
        if (!file) return false;

        fseek(file, 0, SEEK_END);
        const long size = ftell(file);
        fseek(file, 0, SEEK_SET);
        if (size <= 0 || size > 4 * 1024 * 1024)
        {
            fclose(file);
            return false;
        }

        out.resize((size_t)size);
        const size_t read = fread(out.data(), 1, out.size(), file);
        fclose(file);
        return read == out.size();
    }
}
