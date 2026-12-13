#pragma once
#include <string>
#include <vector>

namespace ldv::core
{
    long LogSize();
    std::string LastResult(long offset);
    bool SendJob(const std::string& bytecode, std::string& status);
    bool ReadJob(std::vector<unsigned char>& out);
}
