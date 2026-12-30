#include "forward_runtime.h"
#include <windows.h>
#include <commctrl.h>
#include <shlobj.h>
#include <flutter/method_result_functions.h>
#include <flutter/standard_method_codec.h>
#include <winrt/Windows.Data.Json.h>
#include <wrl.h>
#include "WebView2.h"

#include <algorithm>
#include <filesystem>
#include <fstream>
#include <utility>

namespace {
using Microsoft::WRL::Callback;
using Microsoft::WRL::ComPtr;
using winrt::Windows::Data::Json::JsonObject;
using winrt::check_hresult;
using Value = flutter::EncodableValue;
using Result = flutter::MethodResult<Value>;
constexpr size_t kLimit = 2097152;
// HTTP 桥同时返回 data 与 body，预留 JSON 转义和响应头空间。
constexpr size_t kReplyLimit = 4 * kLimit + 65536;
constexpr char kUnavailable[] = "无法启动组件，请安装或修复 Microsoft Edge WebView2 Runtime";

std::wstring Quote(const std::string& text) {
  return winrt::Windows::Data::Json::JsonValue::CreateStringValue(
             winrt::to_hstring(text)).Stringify().c_str();
}
}  // namespace

struct ForwardRuntime::Job : std::enable_shared_from_this<Job> {
  flutter::MethodChannel<Value>& channel;
  std::unique_ptr<Result> result;
  HWND window = nullptr;
  ComPtr<ICoreWebView2Controller> controller;
  ComPtr<ICoreWebView2> view;
  std::wstring script;
  int requests = 0;

  Job(flutter::MethodChannel<Value>& owner, std::unique_ptr<Result> response)
      : channel(owner), result(std::move(response)) {}

  void Finish(const char* error, const std::string& value = {}) {
    if (!result) return;
    auto response = std::move(result);
    if (controller) controller->Close();
    view.Reset();
    controller.Reset();
    if (window) DestroyWindow(window);
    window = nullptr;
    if (error) response->Error("widget", error);
    else response->Success(Value(value));
  }

  static LRESULT CALLBACK Timer(HWND hwnd, UINT msg, WPARAM wp, LPARAM lp,
                                UINT_PTR, DWORD_PTR data) {
    if (msg == WM_TIMER && wp == 1) {
      reinterpret_cast<Job*>(data)->Finish("组件运行超时");
      return 0;
    }
    return DefSubclassProc(hwnd, msg, wp, lp);
  }

  void Start(const std::string& input) {
    if (input.size() > kLimit) return Finish("组件数据超过限制");
    auto json = JsonObject::Parse(winrt::to_hstring(input));
    auto seconds = std::clamp(json.GetNamedNumber(L"timeoutSeconds", 30), 1., 120.);
    wchar_t path[32768];
    auto length = GetModuleFileNameW(nullptr, path, ARRAYSIZE(path));
    if (!length || length == ARRAYSIZE(path)) return Finish("无法定位组件脚本");
    std::ifstream file(std::filesystem::path(path).parent_path() /
                     L"data/flutter_assets/assets/scripts/forward.js", std::ios::binary);
    std::string host((std::istreambuf_iterator<char>(file)), {});
    if (host.empty()) return Finish("无法读取组件运行脚本");
    script = std::wstring(L"window.CoveBridge={send:(id,payload)=>window.chrome.webview."
                          L"postMessage(JSON.stringify({id,payload}))};(") +
             winrt::to_hstring(host).c_str() + L")(" + Quote(input) + L");true";
    window = CreateWindowExW(0, L"STATIC", nullptr, WS_POPUP, 0, 0, 1, 1,
                             nullptr, nullptr, GetModuleHandle(nullptr), nullptr);
    if (!window || !SetWindowSubclass(window, Timer, 1, reinterpret_cast<DWORD_PTR>(this)) ||
        !SetTimer(window, 1, static_cast<UINT>(seconds * 1000), nullptr)) {
      return Finish("无法创建组件窗口");
    }
    PWSTR local = nullptr;
    check_hresult(SHGetKnownFolderPath(FOLDERID_LocalAppData, 0, nullptr, &local));
    auto folder = std::filesystem::path(local) / L"CovePlayer/ForwardWebView2";
    CoTaskMemFree(local);
    auto ready = Callback<ICoreWebView2CreateCoreWebView2EnvironmentCompletedHandler>(
        [weak = weak_from_this()](HRESULT hr, ICoreWebView2Environment* env) -> HRESULT {
          auto job = weak.lock();
          if (!job || !job->result) return S_OK;
          if (FAILED(hr) || !env) job->Finish(kUnavailable);
          else job->Create(env);
          return S_OK;
        });
    if (FAILED(CreateCoreWebView2EnvironmentWithOptions(nullptr, folder.c_str(),
                                                       nullptr, ready.Get()))) Finish(kUnavailable);
  }

  void Create(ICoreWebView2Environment* environment) {
    auto ready = Callback<ICoreWebView2CreateCoreWebView2ControllerCompletedHandler>(
        [weak = weak_from_this(), env = ComPtr<ICoreWebView2Environment>(environment)]
        (HRESULT hr, ICoreWebView2Controller* control) -> HRESULT {
          auto job = weak.lock();
          if (!job || !job->result) {
            if (control) control->Close();
            return S_OK;
          }
          try {
            job->controller = control;
            check_hresult(hr);
            if (control) job->Configure(env);
            else job->Finish(kUnavailable);
          } catch (...) { job->Finish(kUnavailable); }
          return S_OK;
        });
    if (FAILED(environment->CreateCoreWebView2Controller(window, ready.Get()))) Finish(kUnavailable);
  }

  void Configure(ComPtr<ICoreWebView2Environment> env) {
    check_hresult(controller->put_IsVisible(FALSE));
    check_hresult(controller->get_CoreWebView2(&view));
    ComPtr<ICoreWebView2Settings> settings;
    check_hresult(view->get_Settings(&settings));
    check_hresult(settings->put_AreDefaultScriptDialogsEnabled(FALSE));
    check_hresult(settings->put_AreDevToolsEnabled(FALSE));
    check_hresult(settings->put_AreHostObjectsAllowed(FALSE));
    EventRegistrationToken token{};
    check_hresult(view->AddWebResourceRequestedFilter(L"*", COREWEBVIEW2_WEB_RESOURCE_CONTEXT_ALL));
    check_hresult(view->add_WebResourceRequested(Callback<ICoreWebView2WebResourceRequestedEventHandler>(
        [env](ICoreWebView2*, ICoreWebView2WebResourceRequestedEventArgs* args) {
          ComPtr<ICoreWebView2WebResourceResponse> denied;
          HRESULT hr = env->CreateWebResourceResponse(nullptr, 403, L"Forbidden", L"", &denied);
          return FAILED(hr) ? hr : args->put_Response(denied.Get());
        }).Get(), &token));
    check_hresult(view->add_NewWindowRequested(Callback<ICoreWebView2NewWindowRequestedEventHandler>(
        [](ICoreWebView2*, ICoreWebView2NewWindowRequestedEventArgs* args) {
          return args->put_Handled(TRUE);
        }).Get(), &token));
    check_hresult(view->add_NavigationStarting(Callback<ICoreWebView2NavigationStartingEventHandler>(
        [first = true](ICoreWebView2*, ICoreWebView2NavigationStartingEventArgs* args) mutable {
          return args->put_Cancel(!std::exchange(first, false));
        }).Get(), &token));
    check_hresult(view->add_FrameNavigationStarting(Callback<ICoreWebView2NavigationStartingEventHandler>(
        [](ICoreWebView2*, ICoreWebView2NavigationStartingEventArgs* args) {
          return args->put_Cancel(TRUE);
        }).Get(), &token));
    check_hresult(view->add_ProcessFailed(Callback<ICoreWebView2ProcessFailedEventHandler>(
        [weak = weak_from_this()](ICoreWebView2*, ICoreWebView2ProcessFailedEventArgs*) -> HRESULT {
          if (auto job = weak.lock()) job->Finish("组件运行进程已退出");
          return S_OK;
        }).Get(), &token));
    check_hresult(view->add_WebMessageReceived(Callback<ICoreWebView2WebMessageReceivedEventHandler>(
        [weak = weak_from_this()](ICoreWebView2*, ICoreWebView2WebMessageReceivedEventArgs* args) -> HRESULT {
          auto job = weak.lock();
          if (job && job->result) job->Receive(args);
          return S_OK;
        }).Get(), &token));
    check_hresult(view->add_NavigationCompleted(Callback<ICoreWebView2NavigationCompletedEventHandler>(
        [weak = weak_from_this()](ICoreWebView2*, ICoreWebView2NavigationCompletedEventArgs* args) -> HRESULT {
          auto job = weak.lock();
          if (!job || !job->result || job->script.empty()) return S_OK;
          BOOL ok = FALSE;
          if (FAILED(args->get_IsSuccess(&ok)) || !ok) job->Finish(kUnavailable);
          else job->Execute(std::exchange(job->script, {}));
          return S_OK;
        }).Get(), &token));
    check_hresult(view->NavigateToString(
        LR"(<meta http-equiv="Content-Security-Policy" content="default-src 'none'; script-src 'unsafe-eval'; form-action 'none'; base-uri 'none'">)"));
  }

  void Execute(std::wstring code) {
    auto done = Callback<ICoreWebView2ExecuteScriptCompletedHandler>(
        [weak = weak_from_this()](HRESULT hr, LPCWSTR value) -> HRESULT {
          if (FAILED(hr) || !value || wcscmp(value, L"true")) {
            if (auto job = weak.lock()) job->Finish("组件脚本执行失败");
          }
          return S_OK;
        });
    if (FAILED(view->ExecuteScript(code.c_str(), done.Get()))) Finish("组件脚本执行失败");
  }

  void Receive(ICoreWebView2WebMessageReceivedEventArgs* args) {
    try {
      PWSTR raw = nullptr;
      check_hresult(args->TryGetWebMessageAsString(&raw));
      std::unique_ptr<wchar_t, decltype(&CoTaskMemFree)> buffer(raw, CoTaskMemFree);
      auto message = JsonObject::Parse(raw);
      double id = message.GetNamedNumber(L"id");
      auto payload = winrt::to_string(message.GetNamedString(L"payload"));
      if (payload.size() > kLimit || id < 0 || id > INT_MAX || id != static_cast<int>(id) ||
          (id != 0 && ++requests > 41)) return Finish("组件超过请求或数据限制");
      if (id == 0) return Finish(nullptr, payload);
      auto reply = [weak = weak_from_this(), key = std::to_wstring(static_cast<int>(id))]
                   (bool ok, const std::string& text) {
        auto job = weak.lock();
        if (!job || !job->result) return;
        if (text.size() > kReplyLimit) return job->Finish("组件数据超过限制");
        try {
          job->Execute(L"window.coveReply(" + key + (ok ? L",true," : L",false,") +
                       Quote(text) + L");true");
        } catch (...) { job->Finish("组件响应无效"); }
      };
      channel.InvokeMethod("request", std::make_unique<Value>(payload),
          std::make_unique<flutter::MethodResultFunctions<Value>>(
              [reply](const Value* value) {
                auto text = std::get_if<std::string>(value);
                reply(text != nullptr, text ? *text : "组件响应无效");
              },
              [reply](const std::string&, const std::string& error, const Value*) {
                reply(false, error);
              }, [reply]() { reply(false, "接口不可用"); }));
    } catch (...) { Finish("组件消息无效"); }
  }
};

ForwardRuntime::ForwardRuntime(flutter::BinaryMessenger* messenger, const char* name)
    : channel_(messenger, name, &flutter::StandardMethodCodec::GetInstance()) {
  channel_.SetMethodCallHandler([this](const flutter::MethodCall<Value>& call,
                                      std::unique_ptr<Result> result) {
    if (call.method_name() != "run") return result->NotImplemented();
    if (current_ && current_->result) return result->Error("busy", "组件正在执行");
    auto input = std::get_if<std::string>(call.arguments());
    if (!input) return result->Error("widget", "组件输入无效");
    current_ = std::make_shared<Job>(channel_, std::move(result));
    try { current_->Start(*input); }
    catch (...) { current_->Finish("无法初始化组件运行环境"); }
  });
}

ForwardRuntime::~ForwardRuntime() {
  channel_.SetMethodCallHandler(nullptr);
  if (current_) current_->Finish("组件运行已中断");
}
