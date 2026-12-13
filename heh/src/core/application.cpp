#include <algorithm>
#include <cfloat>
#include <cstring>
#include <string>
#include <vector>
#include <windows.h>
#include <windowsx.h>
#include <d3d11.h>
#include "imgui.h"
#include "imgui_impl_dx11.h"
#include "imgui_impl_win32.h"
#include "core/application.h"
#include "core/decompiler.h"
#include "core/jobs.h"
#include "core/paths.h"
#include "core/process.h"
#include "core/protocol.h"
#include "core/scripts.h"
#include "lua/execution.h"

// todo: this file owns the whole UI, split the tabs into separate files

extern IMGUI_IMPL_API LRESULT ImGui_ImplWin32_WndProcHandler(HWND window, UINT message, WPARAM wparam, LPARAM lparam);

namespace ldv::core
{
    namespace
    {
        constexpr float kTitleHeight = 34.0f;
        constexpr float kTitleButtonWidth = 46.0f;
        constexpr int kResizeBorder = 6;
        constexpr int kMinWidth = 620;
        constexpr int kMinHeight = 460;
        constexpr ImGuiWindowFlags kOverlayFlags = ImGuiWindowFlags_NoDecoration | ImGuiWindowFlags_NoMove | ImGuiWindowFlags_NoSavedSettings | ImGuiWindowFlags_NoScrollbar | ImGuiWindowFlags_NoNav;

        ID3D11Device* g_device = nullptr;
        ID3D11DeviceContext* g_context = nullptr;
        IDXGISwapChain* g_swapchain = nullptr;
        ID3D11RenderTargetView* g_target = nullptr;

        char g_code[16384] = "print('ember')";
        std::string g_status = "not attached";
        std::string g_result;
        long g_result_offset = 0;

        std::vector<ScriptEntry> g_scripts;
        int g_script_index = -1;
        std::string g_script_text;
        std::string g_script_note;
        bool g_scripts_loaded = false;
        bool g_open_execution = false;
        bool g_open_viewer = false;

        std::string g_runtime_log;
        std::string g_client_log;
        std::string g_log_combined;
        int g_log_tab = 2;
        bool g_logs_loaded = false;
        bool g_log_scroll = false;
        bool g_log_live = true;
        double g_log_next = 0.0;

        bool attach() // ember is auto attached
        {
            if (IsRuntimeRunning())
            {
                g_status = "attached";
                return true;
            }

            const DWORD pid = FindClient();
            if (!pid)
            {
                g_status = "game not found";
                return false;
            }

            const std::string dll = RuntimeDllPath();
            if (!Inject(pid, dll.c_str()))
            {
                g_status = "inject failed";
                return false;
            }

            for (int i = 0; i < 30; ++i)
            {
                if (IsRuntimeRunning())
                {
                    g_status = "attached";
                    return true;
                }
                Sleep(100);
            }

            g_status = "attach failed";
            return false;
        }

        std::string read_script_file(const char* name)
        {
            return ReadFileText(ScriptFilePath(name));
        }

        std::string read_prelude()
        {
            const std::string api = read_script_file("api.luau");
            const std::string draw = read_script_file("draw.luau");
            if (draw.empty()) return "";
            return api.empty() ? draw : api + "\n" + draw;
        }

        bool execute()
        {
            std::string bytecode;
            std::string error;
            const std::string prelude = read_prelude();
            if (prelude.empty())
            {
                g_status = "draw library missing";
                return false;
            }
            const std::string source = prelude + "\n" + g_code;
            if (!lua::Compile(source, bytecode, error))
            {
                g_status = "compile: " + error;
                return false;
            }

            g_result.clear();
            g_result_offset = LogSize();
            return SendJob(bytecode, g_status);
        }

        void select_script(int index)
        {
            g_script_index = index;
            g_script_text.clear();
            g_script_note.clear();

            if (index < 0 || index >= (int)g_scripts.size()) return;

            const ScriptEntry& entry = g_scripts[index];
            g_script_note = entry.note;
            if (entry.path.empty()) return;

            g_script_text = ReadFileText(entry.path);

            if (g_script_text.empty() && entry.kind == "local")
            {
                char full[MAX_PATH];
                if (GetFullPathNameA(entry.path.c_str(), MAX_PATH, full, nullptr) != 0) g_script_text = ReadFileText(full);
                if (g_script_text.empty()) g_script_note = "Cannot read " + entry.path;
            }
        }

        void refresh_scripts()
        {
            const std::string selected = g_script_index >= 0 && g_script_index < (int)g_scripts.size() ? g_scripts[g_script_index].name : "";
            CollectScripts(g_scripts);
            g_scripts_loaded = true;

            int index = -1;
            for (int i = 0; i < (int)g_scripts.size(); ++i)
            {
                if (g_scripts[i].name == selected)
                {
                    index = i;
                    break;
                }
            }
            if (index == -1 && !g_scripts.empty()) index = 0;
            select_script(index);
        }

        void create_target()
        {
            ID3D11Texture2D* back = nullptr;
            g_swapchain->GetBuffer(0, __uuidof(ID3D11Texture2D), (void**)&back);
            if (!back) return;
            g_device->CreateRenderTargetView(back, nullptr, &g_target);
            back->Release();
        }

        void drop_target()
        {
            if (!g_target) return;
            g_target->Release();
            g_target = nullptr;
        }

        bool create_device(HWND window)
        {
            DXGI_SWAP_CHAIN_DESC desc = {};
            desc.BufferCount = 2;
            desc.BufferDesc.Format = DXGI_FORMAT_R8G8B8A8_UNORM;
            desc.BufferUsage = DXGI_USAGE_RENDER_TARGET_OUTPUT;
            desc.OutputWindow = window;
            desc.SampleDesc.Count = 1;
            desc.Windowed = TRUE;
            desc.SwapEffect = DXGI_SWAP_EFFECT_DISCARD;

            D3D_FEATURE_LEVEL levels[] = { D3D_FEATURE_LEVEL_11_0, D3D_FEATURE_LEVEL_10_0 };
            D3D_FEATURE_LEVEL level;
            HRESULT result = D3D11CreateDeviceAndSwapChain(nullptr, D3D_DRIVER_TYPE_HARDWARE, nullptr, 0, levels, 2, D3D11_SDK_VERSION, &desc, &g_swapchain, &g_device, &level, &g_context);
            if (FAILED(result)) return false;

            create_target();
            return true;
        }

        void drop_device()
        {
            drop_target();
            if (g_swapchain) { g_swapchain->Release(); g_swapchain = nullptr; }
            if (g_context) { g_context->Release(); g_context = nullptr; }
            if (g_device) { g_device->Release(); g_device = nullptr; }
        }

        void apply_style()
        {
            ImGui::StyleColorsDark();
            ImGuiStyle& style = ImGui::GetStyle();
            style.WindowRounding = 4.0f;
            style.FrameRounding = 4.0f;
            style.TabRounding = 4.0f;
            style.GrabRounding = 4.0f;
            style.WindowPadding = ImVec2(10.0f, 10.0f);
            style.ItemSpacing = ImVec2(8.0f, 8.0f);
        }

        enum class WindowAction
        {
            Minimize,
            Maximize,
            Close
        };

        void window_button(const char* id, float x, WindowAction action, HWND window, bool close_style)
        {
            ImGui::SetCursorPos(ImVec2(x, 0.0f));
            ImGui::InvisibleButton(id, ImVec2(kTitleButtonWidth, kTitleHeight));

            const bool hovered = ImGui::IsItemHovered();
            ImDrawList* list = ImGui::GetWindowDrawList();
            const ImVec2 min = ImGui::GetItemRectMin();
            const ImVec2 max = ImGui::GetItemRectMax();
            const ImVec2 center((min.x + max.x) * 0.5f, (min.y + max.y) * 0.5f);
            if (hovered)
            {
                const ImU32 fill = close_style ? IM_COL32(190, 55, 55, 255) : IM_COL32(255, 255, 255, 20);
                list->AddRectFilled(min, max, fill);
            }

            const ImU32 color = IM_COL32(205, 205, 210, 255);
            if (action == WindowAction::Minimize)
            {
                list->AddLine(ImVec2(center.x - 5.0f, center.y), ImVec2(center.x + 5.0f, center.y), color);
            }
            else if (action == WindowAction::Maximize)
            {
                if (IsZoomed(window))
                {
                    list->AddRect(
                        ImVec2(center.x - 4.0f, center.y - 3.0f),
                        ImVec2(center.x + 5.0f, center.y + 6.0f), color);
                    list->AddRect(
                        ImVec2(center.x - 2.0f, center.y - 5.0f),
                        ImVec2(center.x + 3.0f, center.y + 2.0f), color);
                }
                else
                {
                    list->AddRect(
                        ImVec2(center.x - 4.0f, center.y - 4.0f),
                        ImVec2(center.x + 4.0f, center.y + 4.0f), color);
                }
            }
            else
            {
                list->AddLine(
                    ImVec2(center.x - 4.0f, center.y - 4.0f),
                    ImVec2(center.x + 4.0f, center.y + 4.0f), color);
                list->AddLine(
                    ImVec2(center.x + 4.0f, center.y - 4.0f),
                    ImVec2(center.x - 4.0f, center.y + 4.0f), color);
            }

            if (!ImGui::IsItemClicked()) return;
            if (action == WindowAction::Minimize) ShowWindow(window, SW_MINIMIZE);
            else if (action == WindowAction::Maximize) ShowWindow(window, IsZoomed(window) ? SW_RESTORE : SW_MAXIMIZE);
            else PostQuitMessage(0);
        }

        void draw_title_bar(HWND window)
        {
            ImGuiViewport* viewport = ImGui::GetMainViewport();
            ImGui::SetNextWindowPos(viewport->Pos);
            ImGui::SetNextWindowSize(ImVec2(viewport->Size.x, kTitleHeight));
            ImGui::PushStyleVar(ImGuiStyleVar_WindowPadding, ImVec2(12.0f, 0.0f));
            ImGui::PushStyleVar(ImGuiStyleVar_WindowRounding, 0.0f);
            ImGui::PushStyleColor(ImGuiCol_WindowBg, ImVec4(0.05f, 0.05f, 0.06f, 1.0f));

            ImGui::Begin("##title", nullptr, kOverlayFlags);
            ImGui::SetCursorPosY((kTitleHeight - ImGui::GetTextLineHeight()) * 0.5f);
            ImGui::TextUnformatted("ember");

            const float start = viewport->Size.x - kTitleButtonWidth * 3.0f;
            window_button("##minimize", start, WindowAction::Minimize, window, false);
            window_button("##maximize", start + kTitleButtonWidth, WindowAction::Maximize, window, false);
            window_button("##close", start + kTitleButtonWidth * 2.0f, WindowAction::Close, window, true);

            ImGui::End();
            ImGui::PopStyleColor();
            ImGui::PopStyleVar(2);
        }

        void tab_execution()
        {
            const float height = ImGui::GetContentRegionAvail().y - 86.0f;
            ImGui::InputTextMultiline("##code", g_code, sizeof(g_code), ImVec2(-FLT_MIN, height > 80.0f ? height : 80.0f), ImGuiInputTextFlags_AllowTabInput);

            if (ImGui::Button("attach", ImVec2(110.0f, 0.0f))) attach();
            ImGui::SameLine();
            if (ImGui::Button("execute", ImVec2(110.0f, 0.0f))) execute();
            ImGui::SameLine();
            ImGui::TextDisabled("%s", g_status.c_str());

            static double next = 0.0;
            if (ImGui::GetTime() > next)
            {
                if (g_status == "not attached" && IsRuntimeRunning()) g_status = "attached";
                g_result = LastResult(g_result_offset);
                next = ImGui::GetTime() + 0.5;
            }
            if (!g_result.empty()) ImGui::TextWrapped("%s", g_result.c_str());
        }

        void tab_scripts()
        {
            if (!g_scripts_loaded) refresh_scripts();

            static bool was_busy = false;
            const bool busy = DecompileBusy();
            if (was_busy && !busy) refresh_scripts();
            was_busy = busy;

            if (ImGui::Button("refresh")) refresh_scripts();
            ImGui::SameLine();
            ImGui::TextDisabled("%d scripts", (int)g_scripts.size());

            ImGui::BeginChild("##list", ImVec2(310.0f, 0.0f), true);
            for (int i = 0; i < (int)g_scripts.size(); ++i)
            {
                const std::string label = g_scripts[i].name + "(" + g_scripts[i].kind + ")";
                if (ImGui::Selectable(label.c_str(), i == g_script_index)) select_script(i);
            }
            ImGui::EndChild();

            ImGui::SameLine();
            ImGui::BeginChild("##preview", ImVec2(0.0f, 0.0f), true);
            if (g_script_index >= 0 && g_script_index < (int)g_scripts.size())
            {
                if (ImGui::Button("use in editor"))
                {
                    strncpy_s(g_code, g_script_text.c_str(), sizeof(g_code) - 1);
                    g_open_execution = true;
                }
                ImGui::SameLine();
                if (ImGui::Button("copy")) ImGui::SetClipboardText(g_script_text.c_str());

                ImGui::Separator();
                if (!g_script_note.empty()) ImGui::TextWrapped("%s", g_script_note.c_str());
                if (g_script_text.empty()) ImGui::TextDisabled("No source captured.");
                else
                {
                    ImGui::BeginChild("##source", ImVec2(0.0f, 0.0f), false, ImGuiWindowFlags_HorizontalScrollbar);
                    ImGui::TextUnformatted(g_script_text.c_str());
                    ImGui::EndChild();
                }
            }
            else ImGui::TextDisabled("Select a script.");
            ImGui::EndChild();
        }

        bool has_stamp(const std::string& line)
        {
            return line.size() >= 24 && line[4] == '-' && line[7] == '-' && line[10] == 'T' && line[13] == ':' && line[16] == ':' && line[19] == '.' && line[23] == 'Z';
        }

        void split_lines(const std::string& text, std::vector<std::string>& lines)
        {
            size_t start = 0;
            while (start < text.size())
            {
                const size_t end = text.find('\n', start);
                std::string line = text.substr(start, end == std::string::npos ? std::string::npos : end - start);
                if (!line.empty() && line.back() == '\r') line.pop_back();
                if (!line.empty()) lines.push_back(line);
                if (end == std::string::npos) break;
                start = end + 1;
            }
        }

        struct LogRow
        {
            std::string stamp;
            std::string text;
        };

        std::string merge_logs(const std::string& client, const std::string& ember)
        {
            std::vector<std::string> client_lines;
            std::vector<std::string> ember_lines;
            split_lines(client, client_lines);
            split_lines(ember, ember_lines);

            std::vector<LogRow> rows;
            rows.reserve(client_lines.size() + ember_lines.size());

            for (const std::string& line : client_lines)
            {
                const std::string stamp = has_stamp(line) ? line.substr(0, 24) : "";
                rows.push_back({ stamp, "client | " + line });
            }
            for (const std::string& line : ember_lines)
            {
                const std::string stamp = has_stamp(line) ? line.substr(0, 24) : "";
                rows.push_back({ stamp, "ember  | " + line });
            }

            std::stable_sort(rows.begin(), rows.end(), [](const LogRow& a, const LogRow& b)
            {
                if (a.stamp.empty() != b.stamp.empty()) return !a.stamp.empty();
                return a.stamp < b.stamp;
            });

            std::string merged;
            bool note = false;
            for (const LogRow& row : rows)
            {
                if (row.stamp.empty() && !note)
                {
                    merged += "--- lines without timestamps ---\n";
                    note = true;
                }
                merged += row.text;
                merged += '\n';
            }
            return merged;
        }

        void refresh_logs()
        {
            g_runtime_log = ReadFileText(TempPath(Protocol::kLogFile));
            g_client_log = ClientLogTail(256 * 1024);
            g_log_combined = merge_logs(g_client_log, g_runtime_log);
        }

        void tab_logs()
        {
            if (!g_logs_loaded)
            {
                refresh_logs();
                g_logs_loaded = true;
                g_log_scroll = true;
                g_log_next = ImGui::GetTime() + 1.0;
            }

            if (ImGui::Button("refresh"))
            {
                refresh_logs();
                g_log_scroll = true;
                g_log_next = ImGui::GetTime() + 1.0;
            }
            ImGui::SameLine();
            ImGui::Checkbox("live", &g_log_live);
            if (g_log_live && ImGui::GetTime() >= g_log_next)
            {
                refresh_logs();
                g_log_next = ImGui::GetTime() + 1.0;
            }
            ImGui::SameLine();
            const std::string* text = &g_log_combined;
            if (g_log_tab == 0) text = &g_runtime_log;
            else if (g_log_tab == 1) text = &g_client_log;
            if (ImGui::Button("copy")) ImGui::SetClipboardText(text->c_str());
            ImGui::SameLine();
            if (ImGui::RadioButton("combined", g_log_tab == 2)) g_log_tab = 2;
            ImGui::SameLine();
            if (ImGui::RadioButton("ember", g_log_tab == 0)) g_log_tab = 0;
            ImGui::SameLine();
            if (ImGui::RadioButton("client", g_log_tab == 1)) g_log_tab = 1;

            ImGui::Separator();
            ImGui::BeginChild("##log", ImVec2(0.0f, 0.0f), true, ImGuiWindowFlags_HorizontalScrollbar);
            const bool follow = g_log_scroll || (g_log_live && ImGui::GetScrollY() >= ImGui::GetScrollMaxY() - 2.0f);
            ImGui::TextUnformatted(text->c_str());
            if (follow) ImGui::SetScrollHereY(1.0f);
            g_log_scroll = false;
            ImGui::EndChild();
        }

        void draw_content()
        {
            ImGuiViewport* viewport = ImGui::GetMainViewport();
            ImGui::SetNextWindowPos(ImVec2(viewport->Pos.x, viewport->Pos.y + kTitleHeight));
            ImGui::SetNextWindowSize(ImVec2(viewport->Size.x, viewport->Size.y - kTitleHeight));
            ImGui::PushStyleVar(ImGuiStyleVar_WindowRounding, 0.0f);
            ImGui::Begin("##content", nullptr, kOverlayFlags);

            if (ImGui::BeginTabBar("##tabs"))
            {
                const ImGuiTabItemFlags flags = g_open_execution ? ImGuiTabItemFlags_SetSelected : 0;
                if (ImGui::BeginTabItem("Execution", nullptr, flags))
                {
                    g_open_execution = false;
                    tab_execution();
                    ImGui::EndTabItem();
                }
                const ImGuiTabItemFlags viewer_flags = g_open_viewer ? ImGuiTabItemFlags_SetSelected : 0;
                if (ImGui::BeginTabItem("Script Viewer", nullptr, viewer_flags))
                {
                    g_open_viewer = false;
                    tab_scripts();
                    ImGui::EndTabItem();
                }
                if (ImGui::BeginTabItem("Logs"))
                {
                    tab_logs();
                    ImGui::EndTabItem();
                }
                ImGui::EndTabBar();
            }

            ImGui::End();
            ImGui::PopStyleVar();
        }

        LRESULT WINAPI window_proc(HWND window, UINT message, WPARAM wparam, LPARAM lparam)
        {
            if (ImGui_ImplWin32_WndProcHandler(window, message, wparam, lparam)) return TRUE;

            switch (message)
            {
            case WM_NCHITTEST:
            {
                POINT point = { GET_X_LPARAM(lparam), GET_Y_LPARAM(lparam) };
                RECT rect;
                GetWindowRect(window, &rect);
                const int x = point.x - rect.left;
                const int y = point.y - rect.top;
                const int width = rect.right - rect.left;
                const int height = rect.bottom - rect.top;

                const bool left = x < kResizeBorder;
                const bool right = x >= width - kResizeBorder;
                const bool top = y < kResizeBorder;
                const bool bottom = y >= height - kResizeBorder;
                if (top && left) return HTTOPLEFT;
                if (top && right) return HTTOPRIGHT;
                if (bottom && left) return HTBOTTOMLEFT;
                if (bottom && right) return HTBOTTOMRIGHT;
                if (left) return HTLEFT;
                if (right) return HTRIGHT;
                if (top) return HTTOP;
                if (bottom) return HTBOTTOM;
                if (y < (int)kTitleHeight && x < width - (int)(kTitleButtonWidth * 3.0f)) return HTCAPTION;
                return HTCLIENT;
            }
            case WM_NCLBUTTONDBLCLK:
                if (wparam == HTCAPTION)
                {
                    ShowWindow(window, IsZoomed(window) ? SW_RESTORE : SW_MAXIMIZE);
                    return 0;
                }
                break;
            case WM_GETMINMAXINFO:
            {
                MINMAXINFO* info = (MINMAXINFO*)lparam;
                info->ptMinTrackSize.x = kMinWidth;
                info->ptMinTrackSize.y = kMinHeight;
                return 0;
            }
            case WM_SIZE:
                if (g_device && wparam != SIZE_MINIMIZED)
                {
                    drop_target();
                    g_swapchain->ResizeBuffers(0, (UINT)LOWORD(lparam), (UINT)HIWORD(lparam), DXGI_FORMAT_UNKNOWN, 0);
                    create_target();
                }
                return 0;
            case WM_DESTROY:
                PostQuitMessage(0);
                return 0;
            }
            return DefWindowProcW(window, message, wparam, lparam);
        }

        DWORD WINAPI watch_thread(LPVOID)
        {
            for (;;)
            {
                Sleep(1000);
                if (IsRuntimeRunning()) continue;
                const DWORD pid = FindClient();
                if (!pid) continue;
                const std::string dll = RuntimeDllPath();
                Inject(pid, dll.c_str());
            }
        }
    }

    int Run(HINSTANCE instance, bool viewer)
    {
        g_open_viewer = viewer;
        ImGui_ImplWin32_EnableDpiAwareness();

        WNDCLASSEXW window_class = {
            sizeof(window_class), CS_CLASSDC, window_proc, 0, 0,
            instance, nullptr, nullptr, nullptr, nullptr, L"EmberExecutor", nullptr
        };
        RegisterClassExW(&window_class);

        HWND window = CreateWindowW(window_class.lpszClassName, L"ember", WS_POPUP | WS_THICKFRAME | WS_MINIMIZEBOX | WS_MAXIMIZEBOX, 140, 140, 760, 560, nullptr, nullptr, instance, nullptr);

        if (!window) return 1;

        if (!create_device(window))
        {
            drop_device();
            UnregisterClassW(window_class.lpszClassName, instance);
            return 1;
        }

        ShowWindow(window, SW_SHOWDEFAULT);
        UpdateWindow(window);
        HANDLE watcher = CreateThread(nullptr, 0, watch_thread, nullptr, 0, nullptr);
        if (watcher) CloseHandle(watcher);

        g_result_offset = LogSize();

        IMGUI_CHECKVERSION();
        ImGui::CreateContext();
        ImGui::GetIO().IniFilename = nullptr;
        apply_style();
        ImGui_ImplWin32_Init(window);
        ImGui_ImplDX11_Init(g_device, g_context);

        bool done = false;
        while (!done)
        {
            MSG message;
            while (PeekMessage(&message, nullptr, 0, 0, PM_REMOVE))
            {
                TranslateMessage(&message);
                DispatchMessage(&message);
                if (message.message == WM_QUIT) done = true;
            }
            if (done) break;

            if (g_swapchain->Present(0, 0) == DXGI_ERROR_DEVICE_REMOVED)
            {
                drop_device();
                if (!create_device(window)) break;
            }

            ImGui_ImplDX11_NewFrame();
            ImGui_ImplWin32_NewFrame();
            ImGui::NewFrame();
            draw_title_bar(window);
            draw_content();
            ImGui::Render();

            const float clear[4] = { 0.05f, 0.05f, 0.06f, 1.0f };
            g_context->OMSetRenderTargets(1, &g_target, nullptr);
            g_context->ClearRenderTargetView(g_target, clear);
            ImGui_ImplDX11_RenderDrawData(ImGui::GetDrawData());
            g_swapchain->Present(1, 0);
        }

        ImGui_ImplDX11_Shutdown();
        ImGui_ImplWin32_Shutdown();
        ImGui::DestroyContext();
        drop_device();
        DestroyWindow(window);
        UnregisterClassW(window_class.lpszClassName, instance);
        return 0;
    }
}
