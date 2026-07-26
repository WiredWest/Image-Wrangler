#include <windows.h>
#include <shlobj.h>
#include <shellapi.h>
#include <string>
#include <vector>
#include <algorithm>
#include <cwctype>
#include <new>

static HINSTANCE g_hInstance = nullptr;
static long g_dllRefs = 0;

static const CLSID CLSID_ImageWrangler =
{0xd2e1a5cc,0x84c2,0x47c0,{0x93,0xd1,0x6e,0x9c,0x8a,0x41,0x8f,0x22}};

struct CommandDef {
    std::wstring verb;
};

static std::wstring GuidString() {
    wchar_t buf[64]{};
    StringFromGUID2(CLSID_ImageWrangler, buf, 64);
    return buf;
}

static std::wstring ModulePath() {
    wchar_t buf[MAX_PATH * 4]{};
    GetModuleFileNameW(g_hInstance, buf, ARRAYSIZE(buf));
    return buf;
}

static std::wstring ParentPath(std::wstring path) {
    auto pos = path.find_last_of(L"\\/");
    if (pos != std::wstring::npos) path.resize(pos);
    return path;
}

static std::wstring AppRoot() {
    // DLL is installed at <Image Wrangler>\App\native\ImageWranglerShell-v24.dll.
    // Parent #1 = native, parent #2 = App.
    return ParentPath(ParentPath(ModulePath()));
}

static std::wstring Lower(std::wstring s) {
    std::transform(s.begin(), s.end(), s.begin(), [](wchar_t c){return (wchar_t)towlower(c);});
    return s;
}

static bool EndsWith(const std::wstring& s, const std::wstring& suffix) {
    if (suffix.size() > s.size()) return false;
    return Lower(s.substr(s.size() - suffix.size())) == Lower(suffix);
}

static std::vector<int> ParseInts(const std::wstring& text, const std::vector<int>& fallback) {
    std::vector<int> out;
    size_t start = 0;
    while (start <= text.size()) {
        size_t end = text.find(L';', start);
        std::wstring part = text.substr(start, end == std::wstring::npos ? std::wstring::npos : end - start);
        if (!part.empty()) {
            int v = _wtoi(part.c_str());
            if (v > 0) out.push_back(v);
        }
        if (end == std::wstring::npos) break;
        start = end + 1;
    }
    if (out.empty()) return fallback;
    return out;
}

static std::wstring ReadRegString(const wchar_t* name) {
    const wchar_t* key = L"Software\\Wired West\\Image Wrangler\\ShellPresets";
    DWORD type = 0;
    DWORD cb = 0;
    if (RegGetValueW(HKEY_CURRENT_USER, key, name, RRF_RT_REG_SZ, &type, nullptr, &cb) != ERROR_SUCCESS || cb < sizeof(wchar_t))
        return L"";
    std::vector<wchar_t> buf(cb / sizeof(wchar_t) + 1);
    if (RegGetValueW(HKEY_CURRENT_USER, key, name, RRF_RT_REG_SZ, &type, buf.data(), &cb) != ERROR_SUCCESS)
        return L"";
    return std::wstring(buf.data());
}

static std::vector<int> Widths() {
    return ParseInts(ReadRegString(L"Widths"), {320,640,800,1024,1200,1600,1920,2560});
}
static std::vector<int> Heights() {
    return ParseInts(ReadRegString(L"Heights"), {320,480,600,720,1080,1440,2160});
}
static std::vector<int> SizesKB() {
    return ParseInts(ReadRegString(L"SizesKB"), {100,250,500,1024,2048,5120,10240,25600});
}

static HRESULT SetRegString(HKEY root, const std::wstring& subkey, const wchar_t* name, const std::wstring& value) {
    HKEY h = nullptr;
    LONG r = RegCreateKeyExW(root, subkey.c_str(), 0, nullptr, 0, KEY_SET_VALUE, nullptr, &h, nullptr);
    if (r != ERROR_SUCCESS) return HRESULT_FROM_WIN32(r);
    r = RegSetValueExW(h, name, 0, REG_SZ, reinterpret_cast<const BYTE*>(value.c_str()),
                       static_cast<DWORD>((value.size()+1)*sizeof(wchar_t)));
    RegCloseKey(h);
    return HRESULT_FROM_WIN32(r);
}

static void DeleteTree(HKEY root, const std::wstring& subkey) {
    RegDeleteTreeW(root, subkey.c_str());
}

static void RegisterHandlerFor(const std::wstring& classPath, const std::wstring& guid) {
    SetRegString(HKEY_CURRENT_USER,
        L"Software\\Classes\\" + classPath + L"\\shellex\\ContextMenuHandlers\\ImageWrangler",
        nullptr, guid);
}


static std::wstring QuoteArg(const std::wstring& value) {
    return L"\"" + value + L"\"";
}

static bool FileExists(const std::wstring& path) {
    DWORD attr = GetFileAttributesW(path.c_str());
    return attr != INVALID_FILE_ATTRIBUTES && !(attr & FILE_ATTRIBUTE_DIRECTORY);
}

static bool LaunchPowerShell(const std::wstring& script, const std::wstring& arguments) {
    if (!FileExists(script)) {
        std::wstring msg = L"Image Wrangler could not find:\n\n" + script;
        MessageBoxW(nullptr, msg.c_str(), L"Image Wrangler", MB_OK | MB_ICONERROR);
        return false;
    }

    std::wstring params =
        L"-NoLogo -NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File " +
        QuoteArg(script);

    if (!arguments.empty()) {
        params += L" ";
        params += arguments;
    }

    HINSTANCE result = ShellExecuteW(
        nullptr, L"open", L"powershell.exe", params.c_str(), AppRoot().c_str(), SW_HIDE
    );

    if (reinterpret_cast<INT_PTR>(result) <= 32) {
        std::wstring msg =
            L"Image Wrangler could not launch PowerShell.\n\nScript:\n" + script +
            L"\n\nShellExecute error: " +
            std::to_wstring(reinterpret_cast<INT_PTR>(result));
        MessageBoxW(nullptr, msg.c_str(), L"Image Wrangler", MB_OK | MB_ICONERROR);
        return false;
    }
    return true;
}

static HBITMAP LoadMenuBitmap(const std::wstring& iconPath, int cx, int cy) {
    HICON icon = reinterpret_cast<HICON>(
        LoadImageW(nullptr, iconPath.c_str(), IMAGE_ICON, cx, cy, LR_LOADFROMFILE)
    );
    if (!icon) return nullptr;

    BITMAPINFO bmi{};
    bmi.bmiHeader.biSize = sizeof(BITMAPINFOHEADER);
    bmi.bmiHeader.biWidth = cx;
    bmi.bmiHeader.biHeight = -cy;
    bmi.bmiHeader.biPlanes = 1;
    bmi.bmiHeader.biBitCount = 32;
    bmi.bmiHeader.biCompression = BI_RGB;

    HDC screen = GetDC(nullptr);
    void* bits = nullptr;
    HBITMAP bitmap = CreateDIBSection(screen, &bmi, DIB_RGB_COLORS, &bits, nullptr, 0);
    if (!bitmap) {
        ReleaseDC(nullptr, screen);
        DestroyIcon(icon);
        return nullptr;
    }

    HDC mem = CreateCompatibleDC(screen);
    HGDIOBJ old = SelectObject(mem, bitmap);
    if (bits) ZeroMemory(bits, static_cast<SIZE_T>(cx) * cy * 4);
    DrawIconEx(mem, 0, 0, icon, cx, cy, 0, nullptr, DI_NORMAL);
    SelectObject(mem, old);
    DeleteDC(mem);
    ReleaseDC(nullptr, screen);
    DestroyIcon(icon);
    return bitmap;
}

class ImageWranglerMenu : public IShellExtInit, public IContextMenu {
    long refs_ = 1;
    std::vector<std::wstring> paths_;
    std::vector<CommandDef> commands_;
    UINT firstId_ = 0;
    UINT lastId_ = 0;
    HBITMAP menuBitmap_ = nullptr;

    bool AddLeaf(HMENU menu, const std::wstring& text, const std::wstring& verb) {
        UINT offset = static_cast<UINT>(commands_.size());
        if (firstId_ + offset > lastId_) return false;
        if (!AppendMenuW(menu, MF_STRING, firstId_ + offset, text.c_str())) return false;
        commands_.push_back({verb});
        return true;
    }

    void LaunchSettings() {
        std::wstring script = AppRoot() + L"\\src\\ImageWrangler.ps1";
        LaunchPowerShell(script, L"-Action Settings");
    }

    void LaunchVerb(const std::wstring& verb) {
        std::wstring script = AppRoot() + L"\\src\\Invoke-ImageWranglerShell.ps1";
        for (const auto& path : paths_) {
            std::wstring args =
                L"-Verb " + QuoteArg(verb) +
                L" -Path " + QuoteArg(path);
            LaunchPowerShell(script, args);
        }
    }

    bool PdfOnly() const {
        if (paths_.empty()) return false;
        for (const auto& p : paths_) {
            DWORD attr = GetFileAttributesW(p.c_str());
            if (attr != INVALID_FILE_ATTRIBUTES && (attr & FILE_ATTRIBUTE_DIRECTORY)) return false;
            if (!EndsWith(p, L".pdf")) return false;
        }
        return true;
    }

public:
    ImageWranglerMenu() { InterlockedIncrement(&g_dllRefs); }
    ~ImageWranglerMenu() {
        if (menuBitmap_) {
            DeleteObject(menuBitmap_);
            menuBitmap_ = nullptr;
        }
        InterlockedDecrement(&g_dllRefs);
    }

    IFACEMETHODIMP QueryInterface(REFIID riid, void** ppv) override {
        if (!ppv) return E_POINTER;
        *ppv = nullptr;
        if (IsEqualIID(riid, IID_IUnknown) || IsEqualIID(riid, IID_IShellExtInit))
            *ppv = static_cast<IShellExtInit*>(this);
        else if (IsEqualIID(riid, IID_IContextMenu))
            *ppv = static_cast<IContextMenu*>(this);
        else
            return E_NOINTERFACE;
        AddRef();
        return S_OK;
    }

    IFACEMETHODIMP_(ULONG) AddRef() override {
        return static_cast<ULONG>(InterlockedIncrement(&refs_));
    }

    IFACEMETHODIMP_(ULONG) Release() override {
        long r = InterlockedDecrement(&refs_);
        if (!r) delete this;
        return static_cast<ULONG>(r);
    }

    IFACEMETHODIMP Initialize(PCIDLIST_ABSOLUTE, IDataObject* data, HKEY) override {
        paths_.clear();
        if (!data) return E_INVALIDARG;

        FORMATETC fmt{CF_HDROP, nullptr, DVASPECT_CONTENT, -1, TYMED_HGLOBAL};
        STGMEDIUM stg{};
        HRESULT hr = data->GetData(&fmt, &stg);
        if (FAILED(hr)) return hr;

        HDROP drop = reinterpret_cast<HDROP>(stg.hGlobal);
        UINT count = DragQueryFileW(drop, 0xFFFFFFFF, nullptr, 0);
        for (UINT i=0; i<count; ++i) {
            UINT len = DragQueryFileW(drop, i, nullptr, 0);
            std::vector<wchar_t> buf(len + 1);
            DragQueryFileW(drop, i, buf.data(), len + 1);
            paths_.emplace_back(buf.data());
        }
        ReleaseStgMedium(&stg);
        return paths_.empty() ? E_FAIL : S_OK;
    }

    IFACEMETHODIMP QueryContextMenu(HMENU menu, UINT index, UINT first, UINT last, UINT flags) override {
        if (flags & CMF_DEFAULTONLY) return MAKE_HRESULT(SEVERITY_SUCCESS, FACILITY_NULL, 0);

        commands_.clear();
        firstId_ = first;
        lastId_ = last;

        HMENU root = CreatePopupMenu();
        if (!root) return E_OUTOFMEMORY;

        if (PdfOnly()) {
            AddLeaf(root, L"Optimize PDF", L"pdf:Balanced");
            AddLeaf(root, L"Maximum Quality", L"pdf:MaximumQuality");
            AddLeaf(root, L"Smallest File", L"pdf:Smallest");
            AppendMenuW(root, MF_SEPARATOR, 0, nullptr);
            AddLeaf(root, L"Image Wrangler Settings...", L"@settings");
        } else {
            AddLeaf(root, L"Convert to JPEG", L"format:jpg");
            AddLeaf(root, L"Convert to PNG", L"format:png");
            AddLeaf(root, L"Convert to HEIC", L"format:heic");
            AddLeaf(root, L"Convert to TIFF", L"format:tiff");
            AddLeaf(root, L"Convert to BMP", L"format:bmp");
            AddLeaf(root, L"Convert to GIF", L"format:gif");
            AddLeaf(root, L"Convert to WEBP", L"format:webp");

            AppendMenuW(root, MF_SEPARATOR, 0, nullptr);

            AddLeaf(root, L"Convert to PDF", L"format:pdf");
            AddLeaf(root, L"Convert to Optimized PDF", L"imagepdf:Optimized");

            AppendMenuW(root, MF_SEPARATOR, 0, nullptr);

            HMENU width = CreatePopupMenu();
            for (int v : Widths())
                AddLeaf(width, std::to_wstring(v) + L" px", L"resize-width:" + std::to_wstring(v));
            AppendMenuW(root, MF_POPUP, reinterpret_cast<UINT_PTR>(width), L"Resize by Width");

            HMENU height = CreatePopupMenu();
            for (int v : Heights())
                AddLeaf(height, std::to_wstring(v) + L" px", L"resize-height:" + std::to_wstring(v));
            AppendMenuW(root, MF_POPUP, reinterpret_cast<UINT_PTR>(height), L"Resize by Height");

            HMENU size = CreatePopupMenu();
            for (int kb : SizesKB()) {
                std::wstring label;
                if (kb >= 1024 && kb % 1024 == 0)
                    label = std::to_wstring(kb/1024) + L" MB";
                else
                    label = std::to_wstring(kb) + L" KB";
                AddLeaf(size, label, L"maxbytes:" + std::to_wstring(static_cast<long long>(kb) * 1024));
            }
            AppendMenuW(root, MF_POPUP, reinterpret_cast<UINT_PTR>(size), L"Resize to File Size");

            AppendMenuW(root, MF_SEPARATOR, 0, nullptr);
            AddLeaf(root, L"Image Wrangler Settings...", L"@settings");
        }

        if (!InsertMenuW(menu, index, MF_BYPOSITION | MF_POPUP,
                         reinterpret_cast<UINT_PTR>(root), L"Image Wrangler")) {
            DestroyMenu(root);
            return HRESULT_FROM_WIN32(GetLastError());
        }

        if (menuBitmap_) {
            DeleteObject(menuBitmap_);
            menuBitmap_ = nullptr;
        }

        menuBitmap_ = LoadMenuBitmap(
            AppRoot() + L"\\assets\\ImageWrangler-ContextMenu.ico",
            GetSystemMetrics(SM_CXSMICON),
            GetSystemMetrics(SM_CYSMICON)
        );

        if (menuBitmap_) {
            MENUITEMINFOW mii{};
            mii.cbSize = sizeof(mii);
            mii.fMask = MIIM_BITMAP;
            mii.hbmpItem = menuBitmap_;
            SetMenuItemInfoW(menu, index, TRUE, &mii);
        }

        return MAKE_HRESULT(SEVERITY_SUCCESS, FACILITY_NULL, static_cast<USHORT>(commands_.size()));
    }

    IFACEMETHODIMP InvokeCommand(CMINVOKECOMMANDINFO* info) override {
        if (!info) return E_INVALIDARG;
        if (HIWORD(info->lpVerb)) return E_FAIL;

        UINT offset = LOWORD(info->lpVerb);
        if (offset >= commands_.size()) return E_INVALIDARG;

        const auto& verb = commands_[offset].verb;
        if (verb == L"@settings") LaunchSettings();
        else LaunchVerb(verb);
        return S_OK;
    }

    IFACEMETHODIMP GetCommandString(UINT_PTR, UINT, UINT*, LPSTR, UINT) override {
        return E_NOTIMPL;
    }
};

class ClassFactory : public IClassFactory {
    long refs_ = 1;
public:
    ClassFactory() { InterlockedIncrement(&g_dllRefs); }
    ~ClassFactory() { InterlockedDecrement(&g_dllRefs); }

    IFACEMETHODIMP QueryInterface(REFIID riid, void** ppv) override {
        if (!ppv) return E_POINTER;
        *ppv = nullptr;
        if (IsEqualIID(riid, IID_IUnknown) || IsEqualIID(riid, IID_IClassFactory))
            *ppv = static_cast<IClassFactory*>(this);
        else
            return E_NOINTERFACE;
        AddRef();
        return S_OK;
    }
    IFACEMETHODIMP_(ULONG) AddRef() override { return InterlockedIncrement(&refs_); }
    IFACEMETHODIMP_(ULONG) Release() override {
        long r = InterlockedDecrement(&refs_);
        if (!r) delete this;
        return r;
    }
    IFACEMETHODIMP CreateInstance(IUnknown* outer, REFIID riid, void** ppv) override {
        if (outer) return CLASS_E_NOAGGREGATION;
        auto* obj = new (std::nothrow) ImageWranglerMenu();
        if (!obj) return E_OUTOFMEMORY;
        HRESULT hr = obj->QueryInterface(riid, ppv);
        obj->Release();
        return hr;
    }
    IFACEMETHODIMP LockServer(BOOL lock) override {
        if (lock) InterlockedIncrement(&g_dllRefs);
        else InterlockedDecrement(&g_dllRefs);
        return S_OK;
    }
};

extern "C" BOOL APIENTRY DllMain(HINSTANCE h, DWORD reason, LPVOID) {
    if (reason == DLL_PROCESS_ATTACH) {
        g_hInstance = h;
        DisableThreadLibraryCalls(h);
    }
    return TRUE;
}

STDAPI DllCanUnloadNow(void) {
    return g_dllRefs == 0 ? S_OK : S_FALSE;
}

STDAPI DllGetClassObject(REFCLSID clsid, REFIID riid, LPVOID* ppv) {
    if (!IsEqualCLSID(clsid, CLSID_ImageWrangler)) return CLASS_E_CLASSNOTAVAILABLE;
    auto* factory = new (std::nothrow) ClassFactory();
    if (!factory) return E_OUTOFMEMORY;
    HRESULT hr = factory->QueryInterface(riid, ppv);
    factory->Release();
    return hr;
}

STDAPI DllRegisterServer(void) {
    DeleteTree(HKEY_CURRENT_USER, L"Software\\Classes\\CLSID\\{32BE43FF-F57C-44D8-B204-7785A7985529}");
    std::wstring guid = GuidString();
    std::wstring clsidBase = L"Software\\Classes\\CLSID\\" + guid;

    HRESULT hr = SetRegString(HKEY_CURRENT_USER, clsidBase, nullptr, L"Image Wrangler Shell Extension");
    if (FAILED(hr)) return hr;
    hr = SetRegString(HKEY_CURRENT_USER, clsidBase + L"\\InprocServer32", nullptr, ModulePath());
    if (FAILED(hr)) return hr;
    hr = SetRegString(HKEY_CURRENT_USER, clsidBase + L"\\InprocServer32", L"ThreadingModel", L"Apartment");
    if (FAILED(hr)) return hr;

    const wchar_t* exts[] = {L".jpg",L".jpeg",L".png",L".webp",L".heic",L".heif",L".tif",L".tiff",L".bmp",L".gif",L".pdf"};
    for (const auto* ext : exts)
        RegisterHandlerFor(std::wstring(L"SystemFileAssociations\\") + ext, guid);
    RegisterHandlerFor(L"Directory", guid);

    return S_OK;
}

STDAPI DllUnregisterServer(void) {
    std::wstring guid = GuidString();
    DeleteTree(HKEY_CURRENT_USER, L"Software\\Classes\\CLSID\\" + guid);

    const wchar_t* exts[] = {L".jpg",L".jpeg",L".png",L".webp",L".heic",L".heif",L".tif",L".tiff",L".bmp",L".gif",L".pdf"};
    for (const auto* ext : exts)
        DeleteTree(HKEY_CURRENT_USER, std::wstring(L"Software\\Classes\\SystemFileAssociations\\") + ext + L"\\shellex\\ContextMenuHandlers\\ImageWrangler");
    DeleteTree(HKEY_CURRENT_USER, L"Software\\Classes\\Directory\\shellex\\ContextMenuHandlers\\ImageWrangler");

    return S_OK;
}
