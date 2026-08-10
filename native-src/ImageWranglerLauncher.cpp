#define WIN32_LEAN_AND_MEAN
#define NOMINMAX
#include <windows.h>
#include <string>

static std::wstring Quote(const std::wstring& s) {
    return L"\"" + s + L"\"";
}

int WINAPI wWinMain(HINSTANCE, HINSTANCE, PWSTR, int) {
    wchar_t module[MAX_PATH * 4]{};
    if (!GetModuleFileNameW(nullptr, module, ARRAYSIZE(module))) {
        return 2;
    }

    std::wstring appRoot = module;
    const auto slash = appRoot.find_last_of(L"\\/");
    if (slash == std::wstring::npos) return 3;
    appRoot.resize(slash);

    const std::wstring script = appRoot + L"\\src\\ImageWrangler.ps1";
    if (GetFileAttributesW(script.c_str()) == INVALID_FILE_ATTRIBUTES) {
        MessageBoxW(nullptr,
            L"Image Wrangler could not find its settings script.\n\nPlease repair or reinstall Image Wrangler.",
            L"Image Wrangler", MB_OK | MB_ICONERROR);
        return 4;
    }

    const std::wstring command =
        L"powershell.exe -NoLogo -NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File " +
        Quote(script) + L" -Action Settings";

    STARTUPINFOW si{};
    si.cb = sizeof(si);
    PROCESS_INFORMATION pi{};

    std::wstring mutableCommand = command;
    BOOL ok = CreateProcessW(
        nullptr,
        mutableCommand.data(),
        nullptr,
        nullptr,
        FALSE,
        CREATE_NO_WINDOW,
        nullptr,
        appRoot.c_str(),
        &si,
        &pi
    );

    if (!ok) {
        MessageBoxW(nullptr,
            L"Image Wrangler could not launch PowerShell settings.\n\nPlease repair or reinstall Image Wrangler.",
            L"Image Wrangler", MB_OK | MB_ICONERROR);
        return 5;
    }

    CloseHandle(pi.hThread);
    CloseHandle(pi.hProcess);
    return 0;
}
