#include "flutter_window.h"

#include <dwmapi.h>
#include <flutter/standard_method_codec.h>
#include <shellapi.h>
#include <shlobj.h>
#include <shobjidl.h>

#include <optional>
#include <string>

#include "flutter/generated_plugin_registrant.h"
#include "utils.h"

namespace {

COLORREF ToColorRef(int32_t rgb) {
  return RGB((rgb >> 16) & 0xff, (rgb >> 8) & 0xff, rgb & 0xff);
}

std::wstring Utf16FromUtf8(const std::string& utf8) {
  if (utf8.empty()) return L"";
  int needed = MultiByteToWideChar(CP_UTF8, 0, utf8.data(),
                                   static_cast<int>(utf8.size()), nullptr, 0);
  if (needed <= 0) return L"";
  std::wstring wide(static_cast<size_t>(needed), L'\0');
  MultiByteToWideChar(CP_UTF8, 0, utf8.data(), static_cast<int>(utf8.size()),
                      wide.data(), needed);
  return wide;
}

std::optional<std::string> PickFolderPath(HWND owner,
                                          const std::wstring& start) {
  HRESULT init = CoInitializeEx(nullptr, COINIT_APARTMENTTHREADED |
                                             COINIT_DISABLE_OLE1DDE);
  const bool did_init = SUCCEEDED(init);
  std::optional<std::string> result;
  IFileOpenDialog* dialog = nullptr;
  if (SUCCEEDED(CoCreateInstance(CLSID_FileOpenDialog, nullptr,
                                 CLSCTX_INPROC_SERVER, IID_PPV_ARGS(&dialog))) &&
      dialog != nullptr) {
    DWORD options = 0;
    if (SUCCEEDED(dialog->GetOptions(&options))) {
      dialog->SetOptions(options | FOS_PICKFOLDERS | FOS_FORCEFILESYSTEM |
                         FOS_PATHMUSTEXIST);
    }
    if (!start.empty()) {
      IShellItem* folder = nullptr;
      if (SUCCEEDED(SHCreateItemFromParsingName(start.c_str(), nullptr,
                                                IID_PPV_ARGS(&folder))) &&
          folder != nullptr) {
        dialog->SetFolder(folder);
        folder->Release();
      }
    }
    if (SUCCEEDED(dialog->Show(owner))) {
      IShellItem* item = nullptr;
      if (SUCCEEDED(dialog->GetResult(&item)) && item != nullptr) {
        PWSTR path = nullptr;
        if (SUCCEEDED(item->GetDisplayName(SIGDN_FILESYSPATH, &path)) &&
            path != nullptr) {
          result = Utf8FromUtf16(path);
          CoTaskMemFree(path);
        }
        item->Release();
      }
    }
    dialog->Release();
  }
  if (did_init) CoUninitialize();
  return result;
}

}  // namespace

FlutterWindow::FlutterWindow(const flutter::DartProject& project)
    : project_(project) {}

FlutterWindow::~FlutterWindow() {}

bool FlutterWindow::OnCreate() {
  if (!Win32Window::OnCreate()) {
    return false;
  }

  RECT frame = GetClientArea();

  // The size here must match the window dimensions to avoid unnecessary surface
  // creation / destruction in the startup path.
  flutter_controller_ = std::make_unique<flutter::FlutterViewController>(
      frame.right - frame.left, frame.bottom - frame.top, project_);
  // Ensure that basic setup of the controller was successful.
  if (!flutter_controller_->engine() || !flutter_controller_->view()) {
    return false;
  }
  RegisterPlugins(flutter_controller_->engine());
  SetChildContent(flutter_controller_->view()->GetNativeWindow());

  window_channel_ =
      std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
          flutter_controller_->engine()->messenger(), "letttube/window",
          &flutter::StandardMethodCodec::GetInstance());
  window_channel_->SetMethodCallHandler(
      [this](const auto& call, auto result) {
        HandleWindowCall(call, std::move(result));
      });

  flutter_controller_->engine()->SetNextFrameCallback([&]() {
    this->Show();
  });

  // Flutter can complete the first frame before the "show window" callback is
  // registered. The following call ensures a frame is pending to ensure the
  // window is shown. It is a no-op if the first frame hasn't completed yet.
  flutter_controller_->ForceRedraw();

  return true;
}

void FlutterWindow::HandleWindowCall(
    const flutter::MethodCall<flutter::EncodableValue>& call,
    std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result) {
  const std::string& method = call.method_name();
  const HWND window = GetHandle();

  if (method == "setCaptionColors") {
    const auto* args = std::get_if<flutter::EncodableList>(call.arguments());
    if (args == nullptr || args->size() != 3 ||
        !std::holds_alternative<int32_t>((*args)[0]) ||
        !std::holds_alternative<int32_t>((*args)[1]) ||
        !std::holds_alternative<bool>((*args)[2])) {
      result->Error("invalid_arguments", "Expected RGB colors and dark mode.");
      return;
    }
    const COLORREF background = ToColorRef(std::get<int32_t>((*args)[0]));
    const COLORREF foreground = ToColorRef(std::get<int32_t>((*args)[1]));
    const BOOL dark = std::get<bool>((*args)[2]);
    DwmSetWindowAttribute(window, DWMWA_USE_IMMERSIVE_DARK_MODE, &dark,
                          sizeof(dark));
    DwmSetWindowAttribute(window, DWMWA_CAPTION_COLOR, &background,
                          sizeof(background));
    DwmSetWindowAttribute(window, DWMWA_BORDER_COLOR, &background,
                          sizeof(background));
    DwmSetWindowAttribute(window, DWMWA_TEXT_COLOR, &foreground,
                          sizeof(foreground));
    result->Success();
    return;
  }
  if (method == "minimize") {
    ShowWindow(window, SW_MINIMIZE);
    result->Success();
    return;
  }
  if (method == "maximizeToggle") {
    ShowWindow(window, IsZoomed(window) ? SW_RESTORE : SW_MAXIMIZE);
    result->Success();
    return;
  }
  if (method == "isMaximized") {
    result->Success(flutter::EncodableValue(IsZoomed(window) != FALSE));
    return;
  }
  if (method == "close") {
    PostMessage(window, WM_CLOSE, 0, 0);
    result->Success();
    return;
  }
  if (method == "startDrag") {
    ReleaseCapture();
    SendMessage(window, WM_NCLBUTTONDOWN, HTCAPTION, 0);
    result->Success();
    return;
  }
  if (method == "setAlwaysOnTop") {
    const auto* on_top = std::get_if<bool>(call.arguments());
    const bool enabled = on_top != nullptr && *on_top;
    SetWindowPos(window, enabled ? HWND_TOPMOST : HWND_NOTOPMOST, 0, 0, 0, 0,
                 SWP_NOMOVE | SWP_NOSIZE | SWP_NOACTIVATE);
    result->Success();
    return;
  }
  if (method == "pickFolder") {
    const auto* start = std::get_if<std::string>(call.arguments());
    auto picked = PickFolderPath(
        window, start == nullptr ? std::wstring() : Utf16FromUtf8(*start));
    if (picked) {
      result->Success(flutter::EncodableValue(*picked));
    } else {
      result->Success();
    }
    return;
  }
  if (method == "openFolder") {
    const auto* path = std::get_if<std::string>(call.arguments());
    if (path == nullptr || path->empty()) {
      result->Error("invalid_arguments", "Expected a folder path.");
      return;
    }
    const std::wstring folder = Utf16FromUtf8(*path);
    SHCreateDirectoryExW(nullptr, folder.c_str(), nullptr);
    ShellExecuteW(window, L"explore", folder.c_str(), nullptr, nullptr,
                  SW_SHOWNORMAL);
    result->Success();
    return;
  }
  result->NotImplemented();
}

void FlutterWindow::OnDestroy() {
  if (window_channel_) {
    window_channel_->SetMethodCallHandler(nullptr);
    window_channel_.reset();
  }
  flutter_controller_.reset();

  Win32Window::OnDestroy();
}

LRESULT
FlutterWindow::MessageHandler(HWND hwnd, UINT const message,
                              WPARAM const wparam,
                              LPARAM const lparam) noexcept {
  // Give Flutter, including plugins, an opportunity to handle window messages.
  if (flutter_controller_) {
    std::optional<LRESULT> result =
        flutter_controller_->HandleTopLevelWindowProc(hwnd, message, wparam,
                                                      lparam);
    if (result) {
      return *result;
    }
  }

  switch (message) {
    case WM_FONTCHANGE:
      flutter_controller_->engine()->ReloadSystemFonts();
      break;
    case WM_SIZE:
      if (window_channel_ &&
          (wparam == SIZE_MAXIMIZED || wparam == SIZE_RESTORED)) {
        window_channel_->InvokeMethod(
            "maximizedChanged",
            std::make_unique<flutter::EncodableValue>(wparam ==
                                                      SIZE_MAXIMIZED));
      }
      break;
  }

  return Win32Window::MessageHandler(hwnd, message, wparam, lparam);
}
