#define WIN32_LEAN_AND_MEAN
#define NOMINMAX
#include <windows.h>
#include <wincodec.h>
#include <wrl/client.h>
#include <oleauto.h>
#include <propvarutil.h>
#include <iostream>
#include <string>
#include <algorithm>
#include <cmath>

using Microsoft::WRL::ComPtr;

static std::wstring HrMessage(HRESULT hr) {
    wchar_t* buffer = nullptr;
    DWORD flags = FORMAT_MESSAGE_ALLOCATE_BUFFER |
                  FORMAT_MESSAGE_FROM_SYSTEM |
                  FORMAT_MESSAGE_IGNORE_INSERTS;
    DWORD len = FormatMessageW(
        flags, nullptr, static_cast<DWORD>(hr),
        MAKELANGID(LANG_NEUTRAL, SUBLANG_DEFAULT),
        reinterpret_cast<wchar_t*>(&buffer), 0, nullptr
    );

    std::wstring text;
    if (len && buffer) {
        text.assign(buffer, len);
        LocalFree(buffer);
        while (!text.empty() && (text.back() == L'\r' || text.back() == L'\n')) {
            text.pop_back();
        }
    }

    if (text.empty()) {
        wchar_t code[32]{};
        swprintf_s(code, L"0x%08X", static_cast<unsigned int>(hr));
        text = code;
    }
    return text;
}

static int Fail(const wchar_t* step, HRESULT hr) {
    std::wcerr << L"ERROR: " << step << L"\n";
    std::wcerr << L"HRESULT: 0x" << std::hex
               << static_cast<unsigned long>(hr) << std::dec << L"\n";
    std::wcerr << HrMessage(hr) << L"\n";

    if (hr == REGDB_E_CLASSNOTREG) {
        std::wcerr << L"Windows HEIF encoder is not registered.\n";
    } else if (hr == WINCODEC_ERR_UNSUPPORTEDOPERATION) {
        std::wcerr << L"The Windows image/HEIF codec does not support this operation.\n";
    } else if (hr == WINCODEC_ERR_COMPONENTNOTFOUND) {
        std::wcerr << L"Windows does not have a codec for this source image format.\n";
    }
    return 2;
}

static HRESULT CreateFactory(ComPtr<IWICImagingFactory>& factory) {
    return CoCreateInstance(
        CLSID_WICImagingFactory, nullptr, CLSCTX_INPROC_SERVER,
        IID_PPV_ARGS(&factory)
    );
}

static HRESULT ProbeHeifEncoder() {
    ComPtr<IWICBitmapEncoder> encoder;
    return CoCreateInstance(
        CLSID_WICHeifEncoder, nullptr, CLSCTX_INPROC_SERVER,
        IID_PPV_ARGS(&encoder)
    );
}

static UINT ReadExifOrientation(IWICBitmapFrameDecode* frame) {
    if (!frame) return 1;

    ComPtr<IWICMetadataQueryReader> reader;
    HRESULT hr = frame->GetMetadataQueryReader(&reader);
    if (FAILED(hr) || !reader) return 1;

    const wchar_t* queries[] = {
        L"/app1/ifd/{ushort=274}",
        L"/ifd/{ushort=274}"
    };

    for (const auto* query : queries) {
        PROPVARIANT value;
        PropVariantInit(&value);

        hr = reader->GetMetadataByName(query, &value);
        if (SUCCEEDED(hr)) {
            UINT orientation = 1;
            if (value.vt == VT_UI2) orientation = value.uiVal;
            else if (value.vt == VT_UI4) orientation = static_cast<UINT>(value.ulVal);
            PropVariantClear(&value);

            if (orientation >= 1 && orientation <= 8) {
                return orientation;
            }
        } else {
            PropVariantClear(&value);
        }
    }

    return 1;
}

static WICBitmapTransformOptions OrientationTransform(UINT orientation) {
    switch (orientation) {
        case 2: return WICBitmapTransformFlipHorizontal;
        case 3: return WICBitmapTransformRotate180;
        case 4: return WICBitmapTransformFlipVertical;
        case 5: return static_cast<WICBitmapTransformOptions>(
                    WICBitmapTransformRotate90 | WICBitmapTransformFlipHorizontal);
        case 6: return WICBitmapTransformRotate90;
        case 7: return static_cast<WICBitmapTransformOptions>(
                    WICBitmapTransformRotate270 | WICBitmapTransformFlipHorizontal);
        case 8: return WICBitmapTransformRotate270;
        default: return WICBitmapTransformRotate0;
    }
}

static HRESULT OpenOrientedSource(
    IWICImagingFactory* factory,
    const std::wstring& input,
    ComPtr<IWICBitmapSource>& source,
    UINT& width,
    UINT& height
) {
    ComPtr<IWICBitmapDecoder> decoder;
    HRESULT hr = factory->CreateDecoderFromFilename(
        input.c_str(), nullptr, GENERIC_READ,
        WICDecodeMetadataCacheOnLoad, &decoder
    );
    if (FAILED(hr)) return hr;

    ComPtr<IWICBitmapFrameDecode> frame;
    hr = decoder->GetFrame(0, &frame);
    if (FAILED(hr)) return hr;

    UINT orientation = ReadExifOrientation(frame.Get());
    WICBitmapTransformOptions transform = OrientationTransform(orientation);

    if (transform != WICBitmapTransformRotate0) {
        ComPtr<IWICBitmapFlipRotator> rotator;
        hr = factory->CreateBitmapFlipRotator(&rotator);
        if (FAILED(hr)) return hr;

        hr = rotator->Initialize(frame.Get(), transform);
        if (FAILED(hr)) return hr;

        source = rotator;
    } else {
        source = frame;
    }

    return source->GetSize(&width, &height);
}

static void CalculateTargetSize(
    UINT sourceWidth,
    UINT sourceHeight,
    int requestedWidth,
    int requestedHeight,
    bool neverUpscale,
    UINT& targetWidth,
    UINT& targetHeight
) {
    targetWidth = sourceWidth;
    targetHeight = sourceHeight;

    if (requestedWidth <= 0 && requestedHeight <= 0) return;

    double scaleX = requestedWidth > 0
        ? static_cast<double>(requestedWidth) / sourceWidth
        : 1.0e30;

    double scaleY = requestedHeight > 0
        ? static_cast<double>(requestedHeight) / sourceHeight
        : 1.0e30;

    double scale = (std::min)(scaleX, scaleY);

    if (neverUpscale && scale > 1.0) scale = 1.0;
    if (scale <= 0.0 || scale > 1.0e20) scale = 1.0;

    targetWidth = (std::max<UINT>)(
        1, static_cast<UINT>(std::llround(sourceWidth * scale))
    );
    targetHeight = (std::max<UINT>)(
        1, static_cast<UINT>(std::llround(sourceHeight * scale))
    );
}

static void TrySetOptions(IPropertyBag2* bag, int quality) {
    if (!bag) return;
    quality = std::clamp(quality, 1, 100);

    PROPBAG2 q{};
    q.dwType = PROPBAG2_TYPE_DATA;
    q.pstrName = const_cast<LPOLESTR>(L"ImageQuality");

    VARIANT qv;
    VariantInit(&qv);
    qv.vt = VT_R4;
    qv.fltVal = static_cast<float>(quality) / 100.0f;
    bag->Write(1, &q, &qv);
    VariantClear(&qv);

    PROPBAG2 compression{};
    compression.dwType = PROPBAG2_TYPE_DATA;
    compression.pstrName = const_cast<LPOLESTR>(L"HeifCompressionMethod");

    VARIANT cv;
    VariantInit(&cv);
    cv.vt = VT_UI1;
    cv.bVal = static_cast<BYTE>(WICHeifCompressionHEVC);
    bag->Write(1, &compression, &cv);
    VariantClear(&cv);
}

static HRESULT GetImageSize(
    const std::wstring& input,
    UINT& width,
    UINT& height
) {
    ComPtr<IWICImagingFactory> factory;
    HRESULT hr = CreateFactory(factory);
    if (FAILED(hr)) return hr;

    ComPtr<IWICBitmapSource> source;
    return OpenOrientedSource(factory.Get(), input, source, width, height);
}

static HRESULT EncodeHeic(
    const std::wstring& input,
    const std::wstring& output,
    int quality,
    int requestedWidth,
    int requestedHeight,
    bool neverUpscale,
    UINT& finalWidth,
    UINT& finalHeight
) {
    ComPtr<IWICImagingFactory> factory;
    HRESULT hr = CreateFactory(factory);
    if (FAILED(hr)) return hr;

    ComPtr<IWICBitmapSource> source;
    UINT sourceWidth = 0, sourceHeight = 0;
    hr = OpenOrientedSource(
        factory.Get(), input, source, sourceWidth, sourceHeight
    );
    if (FAILED(hr)) return hr;

    CalculateTargetSize(
        sourceWidth, sourceHeight,
        requestedWidth, requestedHeight,
        neverUpscale,
        finalWidth, finalHeight
    );

    ComPtr<IWICBitmapSource> working = source;

    if (finalWidth != sourceWidth || finalHeight != sourceHeight) {
        ComPtr<IWICBitmapScaler> scaler;
        hr = factory->CreateBitmapScaler(&scaler);
        if (FAILED(hr)) return hr;

        hr = scaler->Initialize(
            source.Get(),
            finalWidth,
            finalHeight,
            WICBitmapInterpolationModeFant
        );
        if (FAILED(hr)) return hr;

        working = scaler;
    }

    DeleteFileW(output.c_str());

    ComPtr<IWICStream> stream;
    hr = factory->CreateStream(&stream);
    if (FAILED(hr)) return hr;

    hr = stream->InitializeFromFilename(output.c_str(), GENERIC_WRITE);
    if (FAILED(hr)) return hr;

    ComPtr<IWICBitmapEncoder> encoder;
    hr = CoCreateInstance(
        CLSID_WICHeifEncoder, nullptr, CLSCTX_INPROC_SERVER,
        IID_PPV_ARGS(&encoder)
    );
    if (FAILED(hr)) return hr;

    hr = encoder->Initialize(stream.Get(), WICBitmapEncoderNoCache);
    if (FAILED(hr)) return hr;

    ComPtr<IWICBitmapFrameEncode> frame;
    ComPtr<IPropertyBag2> properties;
    hr = encoder->CreateNewFrame(&frame, &properties);
    if (FAILED(hr)) return hr;

    TrySetOptions(properties.Get(), quality);

    hr = frame->Initialize(properties.Get());
    if (FAILED(hr)) return hr;

    hr = frame->SetSize(finalWidth, finalHeight);
    if (FAILED(hr)) return hr;

    GUID pixelFormat = GUID_WICPixelFormat24bppBGR;
    hr = frame->SetPixelFormat(&pixelFormat);
    if (FAILED(hr)) return hr;

    ComPtr<IWICFormatConverter> converter;
    hr = factory->CreateFormatConverter(&converter);
    if (FAILED(hr)) return hr;

    hr = converter->Initialize(
        working.Get(),
        pixelFormat,
        WICBitmapDitherTypeNone,
        nullptr,
        0.0,
        WICBitmapPaletteTypeCustom
    );
    if (FAILED(hr)) return hr;

    hr = frame->WriteSource(converter.Get(), nullptr);
    if (FAILED(hr)) return hr;

    hr = frame->Commit();
    if (FAILED(hr)) return hr;

    hr = encoder->Commit();
    if (FAILED(hr)) return hr;

    WIN32_FILE_ATTRIBUTE_DATA data{};
    if (!GetFileAttributesExW(output.c_str(), GetFileExInfoStandard, &data)) {
        return HRESULT_FROM_WIN32(GetLastError());
    }

    ULARGE_INTEGER size{};
    size.HighPart = data.nFileSizeHigh;
    size.LowPart = data.nFileSizeLow;
    if (size.QuadPart == 0) return E_FAIL;

    return S_OK;
}

int wmain(int argc, wchar_t** argv) {
    HRESULT init = CoInitializeEx(nullptr, COINIT_MULTITHREADED);
    if (FAILED(init) && init != RPC_E_CHANGED_MODE) {
        return Fail(L"CoInitializeEx", init);
    }

    bool shouldUninit = SUCCEEDED(init);

    if (argc == 2 && _wcsicmp(argv[1], L"--probe") == 0) {
        HRESULT hr = ProbeHeifEncoder();
        if (SUCCEEDED(hr)) {
            std::wcout << L"READY\n";
            if (shouldUninit) CoUninitialize();
            return 0;
        }

        int code = Fail(L"Create Windows HEIF encoder", hr);
        if (shouldUninit) CoUninitialize();
        return code;
    }

    if (argc == 3 && _wcsicmp(argv[1], L"--size") == 0) {
        UINT width = 0, height = 0;
        HRESULT hr = GetImageSize(argv[2], width, height);
        if (FAILED(hr)) {
            int code = Fail(L"Read image dimensions through Windows WIC", hr);
            if (shouldUninit) CoUninitialize();
            return code;
        }

        std::wcout << width << L" " << height << L"\n";
        if (shouldUninit) CoUninitialize();
        return 0;
    }

    if (argc < 3 || argc > 7) {
        std::wcerr
            << L"Usage:\n"
            << L"  ImageWranglerHeic.exe --probe\n"
            << L"  ImageWranglerHeic.exe --size image\n"
            << L"  ImageWranglerHeic.exe input output [quality] [width] [height] [neverUpscale]\n";
        if (shouldUninit) CoUninitialize();
        return 64;
    }

    int quality = argc >= 4 ? _wtoi(argv[3]) : 90;
    int width = argc >= 5 ? _wtoi(argv[4]) : 0;
    int height = argc >= 6 ? _wtoi(argv[5]) : 0;
    bool neverUpscale = argc >= 7 ? (_wtoi(argv[6]) != 0) : true;

    quality = std::clamp(quality, 1, 100);
    width = (std::max)(width, 0);
    height = (std::max)(height, 0);

    UINT finalWidth = 0, finalHeight = 0;
    HRESULT hr = EncodeHeic(
        argv[1], argv[2], quality,
        width, height, neverUpscale,
        finalWidth, finalHeight
    );

    if (FAILED(hr)) {
        int code = Fail(L"Encode HEIC with Windows WIC", hr);
        if (shouldUninit) CoUninitialize();
        return code;
    }

    std::wcout << L"OK " << finalWidth << L" " << finalHeight << L"\n";

    if (shouldUninit) CoUninitialize();
    return 0;
}
