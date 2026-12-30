#import "CEFHostView.h"

#import <objc/runtime.h>
#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>

// CEF headers (from cef_binary distribution)
#include "cef_app.h"
#include "cef_browser.h"
#include "cef_client.h"
#include "cef_life_span_handler.h"
#include "cef_request_handler.h"
#include "cef_context_menu_handler.h"
#include "cef_menu_model.h"
#include "cef_command_ids.h"
#include "cef_request_context.h"
#include "cef_browser_process_handler.h"
#include "cef_command_line.h"
#include "cef_parser.h"
#include "cef_version.h"
#include "internal/cef_mac.h"
#include "wrapper/cef_helpers.h"
#include "wrapper/cef_library_loader.h"
#include <atomic>
#include <pthread/qos.h>
#include <dispatch/dispatch.h>

// SwiftUI uses a private NSApplication subclass that Chromium expects to respond
// to -isHandlingSendEvent. Provide a compatibility implementation.
@interface NSApplication (CEFCompat)
- (BOOL)isHandlingSendEvent;
- (void)setHandlingSendEvent:(BOOL)handling;
@end
@implementation NSApplication (CEFCompat)
- (BOOL)isHandlingSendEvent { return NO; }
- (void)setHandlingSendEvent:(BOOL)handling { (void)handling; }
@end

// On macOS, additional headers are needed
#include "cef_sandbox_mac.h"

// Implement CEF client in C++ (not Objective‑C). This allows returning CefRefPtr<...>
@class CEFContainerView;
class SimpleClient : public CefClient,
                     public CefLifeSpanHandler,
                     public CefRequestHandler,
                     public CefContextMenuHandler,
                     public CefDisplayHandler,
                     public CefLoadHandler {
public:
    explicit SimpleClient(CEFContainerView* owner) : owner_(owner) {}

    CefRefPtr<CefLifeSpanHandler> GetLifeSpanHandler() override { return this; }
    CefRefPtr<CefRequestHandler> GetRequestHandler() override { return this; }
    CefRefPtr<CefContextMenuHandler> GetContextMenuHandler() override { return this; }
    CefRefPtr<CefDisplayHandler> GetDisplayHandler() override { return this; }
    CefRefPtr<CefLoadHandler> GetLoadHandler() override { return this; }

    // CefLifeSpanHandler
    void OnAfterCreated(CefRefPtr<CefBrowser> browser) override;
    void OnBeforeClose(CefRefPtr<CefBrowser> browser) override;

    // CefRequestHandler
    bool OnBeforeBrowse(CefRefPtr<CefBrowser> browser, CefRefPtr<CefFrame> frame, CefRefPtr<CefRequest> request, bool user_gesture, bool is_redirect) override;
    bool OnBeforePopup(CefRefPtr<CefBrowser> browser,
                       CefRefPtr<CefFrame> frame,
                       int popup_id,
                       const CefString& target_url,
                       const CefString& target_frame_name,
                       CefLifeSpanHandler::WindowOpenDisposition target_disposition,
                       bool user_gesture,
                       const CefPopupFeatures& popupFeatures,
                       CefWindowInfo& windowInfo,
                       CefRefPtr<CefClient>& client,
                       CefBrowserSettings& settings,
                       CefRefPtr<CefDictionaryValue>& extra_info,
                       bool* no_javascript_access) override;

    // CefContextMenuHandler
    void OnBeforeContextMenu(CefRefPtr<CefBrowser> browser, CefRefPtr<CefFrame> frame, CefRefPtr<CefContextMenuParams> params, CefRefPtr<CefMenuModel> model) override;

    bool OnContextMenuCommand(CefRefPtr<CefBrowser> browser, CefRefPtr<CefFrame> frame, CefRefPtr<CefContextMenuParams> params, int command_id, EventFlags event_flags) override;

    // CefDisplayHandler
    void OnLoadingProgressChange(CefRefPtr<CefBrowser> browser, double progress) override;
    void OnFullscreenModeChange(CefRefPtr<CefBrowser> browser, bool fullscreen) override;
    void OnTitleChange(CefRefPtr<CefBrowser> browser, const CefString& title) override;

    // CefLoadHandler
    void OnLoadingStateChange(CefRefPtr<CefBrowser> browser, bool isLoading, bool canGoBack, bool canGoForward) override;

private:
    CEFContainerView* owner_ = nullptr; // not retained
    IMPLEMENT_REFCOUNTING(SimpleClient);
};

// Minimal client used for the DevTools window so it does not attach into our view hierarchy.
class DevToolsClient : public CefClient, public CefLifeSpanHandler {
public:
    CefRefPtr<CefLifeSpanHandler> GetLifeSpanHandler() override { return this; }

private:
    IMPLEMENT_REFCOUNTING(DevToolsClient);
};

// (Removed custom View Source logic)

// Minimal CefApp to set command-line switches before processes start
class SimpleApp : public CefApp, public CefBrowserProcessHandler {
public:
    void OnBeforeCommandLineProcessing(const CefString& process_type, CefRefPtr<CefCommandLine> command_line) override {
        // CEF sandbox is currently disabled because helper apps are copied from
        // the main executable and ad-hoc signed without Chromium sandbox setup.
        command_line->AppendSwitch("no-sandbox");

        // Performance and GPU/Metal features
        command_line->AppendSwitch("enable-gpu");
        command_line->AppendSwitch("enable-gpu-rasterization");
        command_line->AppendSwitch("enable-zero-copy");
        command_line->AppendSwitch("ignore-gpu-blocklist");
        command_line->AppendSwitch("enable-accelerated-video-decode");
        command_line->AppendSwitchWithValue("enable-features", "Metal,CanvasOopRasterization,UseSkiaRenderer");
        command_line->AppendSwitchWithValue("disk-cache-size", "268435456"); // 256 MB

        // Privacy/telemetry cuts (keep security features enabled)
        command_line->AppendSwitch("disable-sync");
        command_line->AppendSwitch("disable-translate");
        command_line->AppendSwitch("disable-print-preview");
        command_line->AppendSwitch("disable-speech-api");
        command_line->AppendSwitch("disable-gcm-driver");
        command_line->AppendSwitch("disable-domain-reliability");
        command_line->AppendSwitch("no-pings");
        command_line->AppendSwitchWithValue("disable-features", "MetricsReporting,UKM");
#ifdef DEBUG
        command_line->AppendSwitchWithValue("remote-debugging-port", "9222");
#endif

        // Keep extensions, but disable the Cast/Media Router component extension specifically
        command_line->AppendSwitchWithValue("load-media-router-component-extension", "0");

        command_line->AppendSwitch("disable-background-timer-throttling");
        command_line->AppendSwitch("disable-renderer-backgrounding");

        (void)process_type;
    }

    CefRefPtr<CefBrowserProcessHandler> GetBrowserProcessHandler() override { return this; }

    void OnBeforeChildProcessLaunch(CefRefPtr<CefCommandLine> command_line) override {
        // Provide framework/resources/locales dir hints to child processes.
        NSURL *bundleURL = [[NSBundle mainBundle] bundleURL];
        NSURL *frameworksURL = [bundleURL URLByAppendingPathComponent:@"Contents/Frameworks"];
        NSURL *cefFrameworkURL = [frameworksURL URLByAppendingPathComponent:@"Chromium Embedded Framework.framework"];
        NSURL *resourcesDir = [cefFrameworkURL URLByAppendingPathComponent:@"Resources"];
        NSURL *localesDir = [resourcesDir URLByAppendingPathComponent:@"locales"];
        command_line->AppendSwitchWithValue("framework-dir-path", cefFrameworkURL.path.UTF8String);
        command_line->AppendSwitchWithValue("resources-dir-path", resourcesDir.path.UTF8String);
        command_line->AppendSwitchWithValue("locales-dir-path", localesDir.path.UTF8String);
        // Must match main process setting while helpers are ad-hoc signed without Chromium sandbox init.
        command_line->AppendSwitch("no-sandbox");

        // Mirror key performance/privacy flags to child processes where relevant
        command_line->AppendSwitchWithValue("enable-features", "Metal,CanvasOopRasterization,UseSkiaRenderer");
        command_line->AppendSwitchWithValue("disable-features", "MetricsReporting,UKM");
    }

private:
    IMPLEMENT_REFCOUNTING(SimpleApp);
};

// Helper subprocess app implementation
class HelperApp : public CefApp {
public:
    void OnBeforeCommandLineProcessing(const CefString& process_type, CefRefPtr<CefCommandLine> command_line) override {
        // Must match main process setting while helpers are ad-hoc signed without Chromium sandbox init.
        command_line->AppendSwitch("no-sandbox");
        (void)process_type;
    }

private:
    IMPLEMENT_REFCOUNTING(HelperApp);
};

static CefRefPtr<SimpleApp> g_app;
static CefRefPtr<HelperApp> g_helper_app;
static BOOL gCEFInitialized = NO;
static std::atomic<bool> gCEFInitStarted(false);
static NSString* const kCEFInitializedNotification = @"CEFInitializedNotification";

// Run before main() in all processes.
__attribute__((constructor)) static void CEFPreMainConstructor(void) {
    @autoreleasepool {
        // Check if this is a CEF subprocess by looking for --type= argument
        NSArray<NSString *> *args = [[NSProcessInfo processInfo] arguments];
        NSString *argsString = [args componentsJoinedByString:@" "];
        
        if ([argsString containsString:@"--type="]) {
            // Load the CEF framework for helper processes
            CefScopedLibraryLoader library_loader;
            if (!library_loader.LoadInHelper()) {
                _exit(5);
            }
            
            // Create helper app instance
            if (!g_helper_app) {
                g_helper_app = new HelperApp();
            }
            
            // Manually construct CefMainArgs with proper argc/argv
            NSArray<NSString *> *arguments = [[NSProcessInfo processInfo] arguments];
            int argc = (int)[arguments count];
            char **argv = (char **)malloc(argc * sizeof(char *));
            
            for (int i = 0; i < argc; i++) {
                NSString *arg = arguments[i];
                argv[i] = strdup([arg UTF8String]);
            }
            
            CefMainArgs main_args(argc, argv);
            
            // Execute as CEF subprocess
            int exit_code = CefExecuteProcess(main_args, g_helper_app, nullptr);
            
            // Clean up allocated memory
            for (int i = 0; i < argc; i++) {
                free(argv[i]);
            }
            free(argv);
            
            // Exit with CEF-provided exit code
            if (exit_code >= 0) {
                _exit(exit_code);
            } else {
                _exit(1);
            }
        }
    }
}

extern "C" {
int CEFExecuteSubprocessIfNeeded(void) {
    // Subprocess execution now handled in constructor
    // This function is kept for compatibility but does nothing
    return -1; // Continue to normal app initialization
}

void CEFDoMessageLoopWork(void) {
    CefDoMessageLoopWork();
}

void CEFEnsureInitialized(void) {
    if (gCEFInitialized) { return; }

    // Ensure single init and require it on main thread to satisfy AppKit constraints.
    {
        bool expected = false;
        if (!gCEFInitStarted.compare_exchange_strong(expected, true)) {
            return; // Someone else is initializing
        }
    }
    if (pthread_main_np() == 0) {
        dispatch_sync(dispatch_get_main_queue(), ^{ CEFEnsureInitialized(); });
        return;
    }

    // --- Pre-flight Cleanup ---
    // On a crash, CEF helpers can leave behind "SingletonLock" files.
    // When the app restarts, new helpers see these files, assume another
    // instance is running, and refuse to start, causing a cascade of failures.
    // We will manually clean these files before initializing CEF.
    @autoreleasepool {
        NSFileManager *fm = [NSFileManager defaultManager];
        NSArray<NSURL *> *appSupportDirs = [fm URLsForDirectory:NSApplicationSupportDirectory inDomains:NSUserDomainMask];
        NSURL *base = appSupportDirs.firstObject;
        if (base) {
            // Base bundle ID for the main app
            NSString *bundleId = [[NSBundle mainBundle] bundleIdentifier] ?: @"com.vladotpad.Veb";

            // Suffixes for the various helper app bundle IDs
            NSArray<NSString *> *helperSuffixes = @[
                @".helper",
                @".helper.gpu",
                @".helper.renderer",
                @".helper.network",
                @".helper.utility",
            ];
            
            for (NSString *suffix in helperSuffixes) {
                NSString *helperBundleId = [bundleId stringByAppendingString:suffix];
                NSURL *cefProfileDir = [[base URLByAppendingPathComponent:helperBundleId] URLByAppendingPathComponent:@"CEF"];
                
                // Files to check for and remove
                NSArray<NSString *> *lockFiles = @[@"SingletonLock", @"SingletonSocket", @"SingletonCookie"];
                for (NSString *filename in lockFiles) {
                    NSURL *lockPath = [cefProfileDir URLByAppendingPathComponent:filename];
                    if ([fm fileExistsAtPath:lockPath.path]) {
                        [fm removeItemAtURL:lockPath error:nil];
                    }
                }
            }
        }
    }

    // Compute and export the framework dir so the loader doesn't guess a wrong path.
    NSURL *bundleURL_env = [[NSBundle mainBundle] bundleURL];
    NSURL *frameworksURL_env = [bundleURL_env URLByAppendingPathComponent:@"Contents/Frameworks"];
    NSURL *cefFrameworkURL_env = [frameworksURL_env URLByAppendingPathComponent:@"Chromium Embedded Framework.framework"];
    setenv("CEF_FRAMEWORK_DIR", cefFrameworkURL_env.path.UTF8String, 1);

    // Explicitly load the CEF framework binary before calling any other CEF functions.
    CefScopedLibraryLoader library_loader;
    if (!library_loader.LoadInMain()) {
        return;
    }

    CefMainArgs main_args;
    CefSettings settings;
    
    // Required while CEF helper bundles are copied from the main app and ad-hoc signed.
    settings.no_sandbox = true;

    settings.command_line_args_disabled = false;
    // Use external message pump on macOS and do NOT use multi-threaded message loop.
    settings.external_message_pump = true;
    settings.multi_threaded_message_loop = false;

    @autoreleasepool {
        NSArray<NSURL *> *appSupportDirs = [[NSFileManager defaultManager] URLsForDirectory:NSApplicationSupportDirectory inDomains:NSUserDomainMask];
        NSURL *appSupport = appSupportDirs.firstObject;
        NSString *bundleId = [NSBundle mainBundle].bundleIdentifier ?: @"app";
        NSURL *cefDir = [appSupport URLByAppendingPathComponent:[NSString stringWithFormat:@"%@/CEF", bundleId]];
        [[NSFileManager defaultManager] createDirectoryAtURL:cefDir withIntermediateDirectories:YES attributes:nil error:nil];
        CefString(&settings.cache_path) = cefDir.path.UTF8String;
        settings.persist_session_cookies = true;

        // Configure paths for CEF framework, resources, and helpers
        NSURL *bundleURL = [[NSBundle mainBundle] bundleURL];
        NSURL *frameworksURL = [bundleURL URLByAppendingPathComponent:@"Contents/Frameworks"];
        NSURL *cefFrameworkURL = [frameworksURL URLByAppendingPathComponent:@"Chromium Embedded Framework.framework"];
        CefString(&settings.framework_dir_path) = [cefFrameworkURL path].UTF8String;

        NSURL *resourcesDir = [cefFrameworkURL URLByAppendingPathComponent:@"Resources"];
        CefString(&settings.resources_dir_path) = resourcesDir.path.UTF8String;

        NSURL *localesDir = [resourcesDir URLByAppendingPathComponent:@"locales"];
        CefString(&settings.locales_dir_path) = localesDir.path.UTF8String;
        CefString(&settings.locale) = "en-US";

        // Configure helper app path
        NSString *execName = [[NSBundle mainBundle] objectForInfoDictionaryKey:@"CFBundleExecutable"] ?: @"App";
        NSString *helperName = [NSString stringWithFormat:@"%@ Helper", execName];
        NSString *bundlePath = [[NSBundle mainBundle] bundlePath];
        NSString *helperPath = [bundlePath stringByAppendingPathComponent:[NSString stringWithFormat:@"Contents/Frameworks/%@.app/Contents/MacOS/%@", helperName, helperName]];
        if ([[NSFileManager defaultManager] isExecutableFileAtPath:helperPath]) {
            CefString(&settings.browser_subprocess_path) = helperPath.UTF8String;
        }

#ifdef DEBUG
        settings.log_severity = LOGSEVERITY_VERBOSE;
#else
        settings.log_severity = LOGSEVERITY_WARNING;
#endif
        NSURL *logFile = [cefDir URLByAppendingPathComponent:@"cef.log"];
        CefString(&settings.log_file) = logFile.path.UTF8String;
    }

    // Init on main; temporarily demote QoS to DEFAULT to avoid inversion, then restore.
    qos_class_t prevClass = QOS_CLASS_UNSPECIFIED; int prevRelPri = 0;
    pthread_get_qos_class_np(pthread_self(), &prevClass, &prevRelPri);
    pthread_set_qos_class_self_np(QOS_CLASS_DEFAULT, 0);
    g_app = new SimpleApp();
    const bool success = CefInitialize(main_args, settings, g_app.get(), nullptr);
    pthread_set_qos_class_self_np(prevClass, prevRelPri);
    gCEFInitialized = success ? YES : NO;
    if (!success) {
        gCEFInitStarted.store(false);
        return;
    }

    if (success) {
        // Disable Autofill and Password Manager via preferences
        CefRefPtr<CefRequestContext> ctx = CefRequestContext::GetGlobalContext();
        if (ctx) {
            CefString err;
            auto makeBool = [](bool value) {
                CefRefPtr<CefValue> v = CefValue::Create();
                v->SetBool(value);
                return v;
            };
            ctx->SetPreference("autofill.enabled", makeBool(false), err);
            ctx->SetPreference("autofill.profile_enabled", makeBool(false), err);
            ctx->SetPreference("autofill.credit_card_enabled", makeBool(false), err);
            ctx->SetPreference("credentials_enable_service", makeBool(false), err);
            ctx->SetPreference("profile.password_manager_enabled", makeBool(false), err);
            ctx->SetPreference("translate.enabled", makeBool(false), err);
        }
    }

    // Notify UI on main thread that CEF is ready
    dispatch_async(dispatch_get_main_queue(), ^{
        [[NSNotificationCenter defaultCenter] postNotificationName:kCEFInitializedNotification object:nil];
    });
}

} // extern "C"

@interface CEFContainerView () {
    CefRefPtr<CefBrowser> _browser;
    CefRefPtr<SimpleClient> _client;
    NSString *_pendingURLString;
    ContextMenuRequestCallback _contextMenuRequestCallback;
}
- (void)onBrowserCreated:(CefRefPtr<CefBrowser>)browser;
- (void)onBrowserClosed:(CefRefPtr<CefBrowser>)browser;
- (void)_requestContextMenuAtPoint:(CGPoint)point;
@end

@implementation CEFContainerView

- (instancetype)initWithFrame:(NSRect)frameRect {
    self = [super initWithFrame:frameRect];
    if (self) {
        // Initialization is now handled in the AppDelegate.
        // CEFEnsureInitialized();
        _client = new SimpleClient(self);
        if (gCEFInitialized) {
            [self createBrowserIfNeededWithURL:@"about:blank"];
        } else {
            [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(_onCEFInitialized:) name:kCEFInitializedNotification object:nil];
        }
    }
    return self;
}

- (void)dealloc {
    if (_browser) {
        _browser->GetHost()->CloseBrowser(true);
        _browser = nullptr;
    }
    _client = nullptr;
    [[NSNotificationCenter defaultCenter] removeObserver:self name:kCEFInitializedNotification object:nil];
}

- (void)layout {
    [super layout];
    if (_browser) {
        NSView *view = (__bridge NSView *)_browser->GetHost()->GetWindowHandle();
        if (view) {
            view.frame = self.bounds;
        }
    }
}

- (void)createBrowserIfNeededWithURL:(NSString *)urlString {
    if (_browser) { return; }
    CefBrowserSettings browser_settings;
    // Theme-aware initial background to avoid white flash before first paint
    BOOL isDark = NO;
    if (@available(macOS 10.14, *)) {
        NSAppearance *appr = NSApp.effectiveAppearance;
        NSString *name = appr.name;
        if ([name containsString:@"Dark"]) { isDark = YES; }
    }
    browser_settings.background_color = CefColorSetARGB(255, isDark ? 0 : 255, isDark ? 0 : 255, isDark ? 0 : 255);

    CefWindowInfo window_info;
    CefRect bounds(0, 0, (int)NSWidth(self.bounds), (int)NSHeight(self.bounds));
    window_info.SetAsChild((__bridge CefWindowHandle)self, bounds);

    CefString cefURL = urlString.UTF8String;
    CefBrowserHost::CreateBrowser(window_info, _client.get(), cefURL, browser_settings, nullptr, nullptr);
}

- (void)setContextMenuRequestCallback:(ContextMenuRequestCallback)callback {
    _contextMenuRequestCallback = [callback copy];
}

- (void)loadURLString:(NSString *)urlString {
    if (!_browser) {
        _pendingURLString = [urlString copy];
        if (gCEFInitialized) {
            [self createBrowserIfNeededWithURL:urlString];
        }
        return;
    }
    CefString cefURL = urlString.UTF8String;
    _browser->GetMainFrame()->LoadURL(cefURL);
}

- (void)executeJavaScript:(NSString *)script {
    if (!_browser) {
        return;
    }
    CefString cefScript = script.UTF8String;
    _browser->GetMainFrame()->ExecuteJavaScript(cefScript, CefString(), 0);
}

// MARK: - Zoom Controls
- (double)zoomLevel {
    if (!_browser) { return 0.0; }
    return _browser->GetHost()->GetZoomLevel();
}

- (void)setZoomLevel:(double)level {
    if (!_browser) { return; }
    if (level > 3.0) level = 3.0;
    if (level < -3.0) level = -3.0;
    _browser->GetHost()->SetZoomLevel(level);
}

- (void)zoomIn {
    if (!_browser) { return; }
    double current = _browser->GetHost()->GetZoomLevel();
    [self setZoomLevel:(current + 0.25)];
}

- (void)zoomOut {
    if (!_browser) { return; }
    double current = _browser->GetHost()->GetZoomLevel();
    [self setZoomLevel:(current - 0.25)];
}

- (void)_onCEFInitialized:(NSNotification *)note {
    [[NSNotificationCenter defaultCenter] removeObserver:self name:kCEFInitializedNotification object:nil];
    if (!_browser) {
        NSString *url = _pendingURLString ?: @"about:blank";
        [self createBrowserIfNeededWithURL:url];
    }
}

- (void)onBrowserCreated:(CefRefPtr<CefBrowser>)browser {
    _browser = browser;
    if (_browser) {
        NSView *view = (__bridge NSView *)_browser->GetHost()->GetWindowHandle();
        if (view) {
            view.frame = self.bounds;
            if (view.superview != self) {
                [self addSubview:view];
            }
        }
    }
    if (_pendingURLString.length > 0) {
        CefString cefURL = _pendingURLString.UTF8String;
        _browser->GetMainFrame()->LoadURL(cefURL);
        _pendingURLString = nil;
    }
}

- (void)onBrowserClosed:(CefRefPtr<CefBrowser>)browser {
    if (_browser.get() == browser.get()) {
        _browser = nullptr;
        _client = nullptr;
    }
}

// MARK: - Browser Actions

- (void)goBack {
    if (_browser && _browser->CanGoBack()) {
        _browser->GoBack();
    }
}

- (void)reload {
    if (_browser) {
        _browser->Reload();
    }
}

// Stop current page loading if any
- (void)stop {
    if (_browser) {
        _browser->StopLoad();
    }
}

static NSString *EscapeHTML(NSString *input) {
    if (!input) { return @""; }
    NSMutableString *escaped = [input mutableCopy];
    [escaped replaceOccurrencesOfString:@"&" withString:@"&amp;" options:0 range:NSMakeRange(0, escaped.length)];
    [escaped replaceOccurrencesOfString:@"\"" withString:@"&quot;" options:0 range:NSMakeRange(0, escaped.length)];
    [escaped replaceOccurrencesOfString:@"'" withString:@"&#39;" options:0 range:NSMakeRange(0, escaped.length)];
    [escaped replaceOccurrencesOfString:@"<" withString:@"&lt;" options:0 range:NSMakeRange(0, escaped.length)];
    [escaped replaceOccurrencesOfString:@">" withString:@"&gt;" options:0 range:NSMakeRange(0, escaped.length)];
    return escaped;
}

- (void)savePageAs {
    if (!_browser) return;
    
    NSSavePanel *panel = [NSSavePanel savePanel];
    panel.allowedContentTypes = @[UTTypeHTML];
    panel.nameFieldStringValue = @"webpage.html";
    
    [panel beginSheetModalForWindow:self.window completionHandler:^(NSModalResponse result) {
        if (result == NSModalResponseOK && panel.URL) {
            // Save the current page HTML
            if (self->_browser) {
                CefRefPtr<CefFrame> frame = self->_browser->GetMainFrame();
                if (frame) {
                    // Get page source and save it
                    // For now, we'll save the URL to the file as a simple HTML redirect
                    NSString *url = [NSString stringWithUTF8String:frame->GetURL().ToString().c_str()];
                    NSString *escapedURL = EscapeHTML(url);
                    NSString *htmlContent = [NSString stringWithFormat:@"<!DOCTYPE html><html><head><meta http-equiv=\"refresh\" content=\"0;url=%@\"></head><body><p>Redirecting to <a href=\"%@\">%@</a></p></body></html>", escapedURL, escapedURL, escapedURL];
                    [htmlContent writeToURL:panel.URL atomically:YES encoding:NSUTF8StringEncoding error:nil];
                }
            }
        }
    }];
}

- (void)printPage {
    if (!_browser) return;
    
    // Use native macOS print dialog instead of Chromium's
    NSView *browserView = (__bridge NSView *)_browser->GetHost()->GetWindowHandle();
    if (browserView) {
        NSPrintOperation *printOp = [NSPrintOperation printOperationWithView:browserView];
        printOp.showsPrintPanel = YES;
        printOp.showsProgressPanel = YES;
        [printOp runOperationModalForWindow:self.window delegate:nil didRunSelector:nil contextInfo:nil];
    }
}

- (void)inspectElement {
    if (_browser) {
        CefWindowInfo window_info;
        CefBrowserSettings devtools_settings;
        _browser->GetHost()->ShowDevTools(window_info, new DevToolsClient(), devtools_settings, CefPoint());
    }
}

- (BOOL)canGoBack {
    return _browser ? _browser->CanGoBack() : NO;
}

- (BOOL)canGoForward {
    return _browser ? _browser->CanGoForward() : NO;
}

- (NSString *)currentURL {
    if (_browser) {
        CefRefPtr<CefFrame> frame = _browser->GetMainFrame();
        if (frame) {
            return [NSString stringWithUTF8String:frame->GetURL().ToString().c_str()];
        }
    }
    return @"";
}


// MARK: - Context Menu

- (void)rightMouseDown:(NSEvent *)event {
    NSPoint pSelf = [self convertPoint:event.locationInWindow fromView:nil];
    [self _requestContextMenuAtPoint:CGPointMake(pSelf.x, pSelf.y)];
}

- (void)_requestContextMenuAtPoint:(CGPoint)point withSelection:(BOOL)hasSelection selectedText:(NSString *)selectedText isEditable:(BOOL)isEditable isImage:(BOOL)isImage imageSourceURL:(NSString *)imageSourceURL isVideo:(BOOL)isVideo videoSourceURL:(NSString *)videoSourceURL isLink:(BOOL)isLink linkURL:(NSString *)linkURL pageURL:(NSString *)pageURL {
    if (_contextMenuRequestCallback) {
        _contextMenuRequestCallback(point, hasSelection, selectedText, isEditable, isImage, imageSourceURL, isVideo, videoSourceURL, isLink, linkURL, pageURL);
    }
}

// Keep old method for compatibility
- (void)_requestContextMenuAtPoint:(CGPoint)point {
    [self _requestContextMenuAtPoint:point withSelection:NO selectedText:@"" isEditable:NO isImage:NO imageSourceURL:@"" isVideo:NO videoSourceURL:@"" isLink:NO linkURL:@"" pageURL:@""];
}

// MARK: - Private progress/state updates (called from SimpleClient on main thread)
- (void)_updateLoadingProgress:(NSNumber *)value {
    double progress = value.doubleValue;
    NSDictionary *userInfo = @{ @"progress": @(progress) };
    [[NSNotificationCenter defaultCenter] postNotificationName:@"CEFLoadingProgressChanged" object:self userInfo:userInfo];
}

- (void)_updateIsLoading:(NSNumber *)value {
    BOOL loading = value.boolValue;
    NSDictionary *userInfo = @{ @"isLoading": @(loading) };
    [[NSNotificationCenter defaultCenter] postNotificationName:@"CEFLoadingStateChanged" object:self userInfo:userInfo];
}

// Inject JS that persists and restores scroll position per-URL using localStorage
- (void)_injectScrollPersistence {
    if (!_browser) { return; }
    CefRefPtr<CefFrame> frame = _browser->GetMainFrame();
    if (!frame) { return; }
    static const char *kScript = R"JS((function(){try{var key='veb-scroll:'+location.href;var saved=null;try{saved=localStorage.getItem(key);}catch(e){};if(saved){try{var p=JSON.parse(saved);if(p&&typeof p.x==='number'&&typeof p.y==='number'){window.scrollTo(p.x,p.y);}}catch(e){}}var scheduled=false;function save(){try{var pos={x:window.scrollX||window.pageXOffset||0,y:window.scrollY||window.pageYOffset||0,t:Date.now()};localStorage.setItem(key,JSON.stringify(pos));}catch(e){}}function onScroll(){if(scheduled)return;scheduled=true;requestAnimationFrame(function(){scheduled=false;save();});}window.addEventListener('scroll',onScroll,{passive:true});window.addEventListener('beforeunload',save);document.addEventListener('visibilitychange',function(){if(document.visibilityState==='hidden'){save();}});}catch(e){}})());)JS";
    frame->ExecuteJavaScript(std::string(kScript), frame->GetURL(), 0);
}

@end

// MARK: - SimpleClient (CEF callbacks)

void SimpleClient::OnAfterCreated(CefRefPtr<CefBrowser> browser) {
    if (owner_) {
        [owner_ onBrowserCreated:browser];
        // Inject scroll persistence JS after the browser is created
        dispatch_async(dispatch_get_main_queue(), ^{ if ([owner_ respondsToSelector:@selector(_injectScrollPersistence)]) { [owner_ performSelector:@selector(_injectScrollPersistence)]; } });
    }
}

void SimpleClient::OnBeforeClose(CefRefPtr<CefBrowser> browser) {
    if (owner_) {
        [owner_ onBrowserClosed:browser];
    }
}

bool SimpleClient::OnBeforeBrowse(CefRefPtr<CefBrowser> browser, CefRefPtr<CefFrame> frame, CefRefPtr<CefRequest> request, bool /*user_gesture*/, bool /*is_redirect*/) {
    const CefString& url = request->GetURL();
    CefURLParts parts;
    if (CefParseURL(url, parts)) {
        CefString scheme(&parts.scheme);
        if (scheme == "chrome" || scheme == "chrome-extension") {
            return true; // cancel navigation
        }
    }
    return false;
}

bool SimpleClient::OnBeforePopup(CefRefPtr<CefBrowser> browser,
                                 CefRefPtr<CefFrame> frame,
                                 int /*popup_id*/,
                                 const CefString& target_url,
                                 const CefString& /*target_frame_name*/,
                                 CefLifeSpanHandler::WindowOpenDisposition target_disposition,
                                 bool /*user_gesture*/,
                                 const CefPopupFeatures& /*popupFeatures*/,
                                 CefWindowInfo& /*windowInfo*/,
                                 CefRefPtr<CefClient>& /*client*/,
                                 CefBrowserSettings& /*settings*/,
                                 CefRefPtr<CefDictionaryValue>& /*extra_info*/,
                                 bool* /*no_javascript_access*/) {
    // Intercept popup attempts. Respect user default 'blockPopups'.
    const std::string url = target_url.ToString();
    BOOL blockPopups = [[NSUserDefaults standardUserDefaults] objectForKey:@"blockPopups"] ? [[NSUserDefaults standardUserDefaults] boolForKey:@"blockPopups"] : YES;
    if (blockPopups) {
        if (!url.empty()) {
            const bool make_active = (target_disposition != CEF_WOD_NEW_BACKGROUND_TAB);
            dispatch_async(dispatch_get_main_queue(), ^{
                NSDictionary *userInfo = @{ @"url": [NSString stringWithUTF8String:url.c_str()], @"activate": @(make_active) };
                [[NSNotificationCenter defaultCenter] postNotificationName:@"CEFNewTabRequested" object:nil userInfo:userInfo];
            });
        }
        return true; // Cancel popup creation in CEF; Swift side opens a tab
    }
    return false; // Allow CEF popup when not blocking
}

void SimpleClient::OnBeforeContextMenu(CefRefPtr<CefBrowser> browser, CefRefPtr<CefFrame> frame, CefRefPtr<CefContextMenuParams> params, CefRefPtr<CefMenuModel> model) {
    // Clear the entire context menu to disable CEF's default menu.
    // We'll handle context menu in SwiftUI instead.
    model->Clear();

    // Forward to SwiftUI menu presenter on the main thread with context information.
    if (owner_) {
        const int x = params->GetXCoord();
        const int y = params->GetYCoord();

        // Extract context information
        BOOL hasSelection = params->GetSelectionText().length() > 0;
        NSString *selectedText = hasSelection ? [NSString stringWithUTF8String:params->GetSelectionText().ToString().c_str()] : @"";
        BOOL isEditable = params->IsEditable();

        // Classify media content (image/video) using Chromium's media type when available.
        BOOL isImage = NO;
        BOOL isVideo = NO;
        cef_context_menu_media_type_t mediaType = params->GetMediaType();
        if (mediaType == CM_MEDIATYPE_IMAGE) {
            isImage = YES;
        } else if (mediaType == CM_MEDIATYPE_VIDEO) {
            isVideo = YES;
        }
        
        // Source URL (may be empty, or blob: for MSE video like YouTube)
        CefString sourceUrl = params->GetSourceUrl();
        NSString *sourceURLStr = sourceUrl.length() ? [NSString stringWithUTF8String:sourceUrl.ToString().c_str()] : @"";
        
        // Heuristic fallback when mediaType is NONE but URL suggests media
        if (!isImage && !isVideo && sourceURLStr.length > 0) {
            NSString *lower = [sourceURLStr lowercaseString];
            if ([lower hasPrefix:@"blob:"] || [lower containsString:@".mp4"] || [lower containsString:@".webm"] || [lower containsString:@".mov"] || [lower containsString:@".mkv"] || [lower containsString:@".avi"]) {
                isVideo = YES;
            } else if ([lower containsString:@".png"] || [lower containsString:@".jpg"] || [lower containsString:@".jpeg"] || [lower containsString:@".gif"] || [lower containsString:@".bmp"] || [lower containsString:@".svg"]) {
                isImage = YES;
            }
        }
        
        // As a last resort, consult type flags (MEDIA flag) if no source URL
        if (!isImage && !isVideo) {
            int typeFlags = params->GetTypeFlags();
            if (typeFlags & CM_TYPEFLAG_MEDIA) {
                // Without strong evidence, prefer image for static elements
                isImage = YES;
            }
        }

        NSString *imageSourceURL = @"";
        NSString *videoSourceURL = @"";
        if (isImage || isVideo) {
            if (sourceURLStr.length > 0) {
                // For blob: URLs we still want to expose video actions like PiP, but avoid download/save URL usage
                if (isVideo) {
                    videoSourceURL = sourceURLStr;
                } else if (isImage) {
                    imageSourceURL = sourceURLStr;
                }
            }
        }

        BOOL isLink = params->GetLinkUrl().length() > 0;
        NSString *linkURL = isLink ? [NSString stringWithUTF8String:params->GetLinkUrl().ToString().c_str()] : @"";
        NSString *pageURL = [NSString stringWithUTF8String:frame->GetURL().ToString().c_str()];

        // Forward to SwiftUI menu presenter on the main thread with context information
        dispatch_async(dispatch_get_main_queue(), ^{
            [owner_ _requestContextMenuAtPoint:CGPointMake(x, y) withSelection:hasSelection selectedText:selectedText isEditable:isEditable isImage:isImage imageSourceURL:imageSourceURL isVideo:isVideo videoSourceURL:videoSourceURL isLink:isLink linkURL:linkURL pageURL:pageURL];
        });
    }
}

bool SimpleClient::OnContextMenuCommand(CefRefPtr<CefBrowser> browser, CefRefPtr<CefFrame> frame, CefRefPtr<CefContextMenuParams> params, int command_id, EventFlags /*event_flags*/) {
    if (command_id == IDC_CONTENT_CONTEXT_INSPECTELEMENT || command_id == IDC_DEV_TOOLS_INSPECT) {
        CefWindowInfo window_info;
        CefBrowserSettings devtools_settings;
        CefPoint inspect_at(params->GetXCoord(), params->GetYCoord());
        browser->GetHost()->ShowDevTools(window_info, new DevToolsClient(), devtools_settings, inspect_at);
        return true;
    }
    // Let default handling occur for other commands
    return false;
}

// Progress updates 0..1 from Chromium
void SimpleClient::OnLoadingProgressChange(CefRefPtr<CefBrowser> /*browser*/, double progress) {
    if (!owner_) { return; }
    dispatch_async(dispatch_get_main_queue(), ^{
        // Private selector to broadcast progress to Swift layer
        if ([owner_ respondsToSelector:@selector(_updateLoadingProgress:)]) {
            [owner_ performSelector:@selector(_updateLoadingProgress:) withObject:@(progress)];
        }
    });
}

void SimpleClient::OnFullscreenModeChange(CefRefPtr<CefBrowser> /*browser*/, bool fullscreen) {
    if (!owner_) return;
    // Toggle window fullscreen on the main thread
    dispatch_async(dispatch_get_main_queue(), ^{
        NSWindow *w = owner_.window;
        if (!w) return;
        if (fullscreen) {
            if (!(w.styleMask & NSWindowStyleMaskFullScreen)) {
                [w toggleFullScreen:nil];
            }
        } else {
            if (w.styleMask & NSWindowStyleMaskFullScreen) {
                [w toggleFullScreen:nil];
            }
        }
    });
}

void SimpleClient::OnLoadingStateChange(CefRefPtr<CefBrowser> /*browser*/, bool isLoading, bool /*canGoBack*/, bool /*canGoForward*/) {
    if (!owner_) { return; }
    BOOL loading = isLoading ? YES : NO;
    dispatch_async(dispatch_get_main_queue(), ^{
        if ([owner_ respondsToSelector:@selector(_updateIsLoading:)]) {
            [owner_ performSelector:@selector(_updateIsLoading:) withObject:@(loading)];
        }
    });
}

void SimpleClient::OnTitleChange(CefRefPtr<CefBrowser> /*browser*/, const CefString& title) {
    if (!owner_) { return; }
    NSString *newTitle = [NSString stringWithUTF8String:title.ToString().c_str()];
    dispatch_async(dispatch_get_main_queue(), ^{
        NSDictionary *userInfo = @{ @"title": newTitle ?: @"" };
        [[NSNotificationCenter defaultCenter] postNotificationName:@"CEFTitleChanged" object:owner_ userInfo:userInfo];
    });
}
