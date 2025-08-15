#import "CEFHostView.h"

#import <objc/runtime.h>

// CEF headers (from cef_binary distribution)
#include "cef_app.h"
#include "cef_browser.h"
#include "cef_client.h"
#include "cef_life_span_handler.h"
#include "cef_browser_process_handler.h"
#include "cef_command_line.h"
#include "cef_version.h"
#include "internal/cef_mac.h"
#include "wrapper/cef_helpers.h"
#include "wrapper/cef_library_loader.h"

// On macOS, additional headers are needed
#include "cef_sandbox_mac.h"

// Implement CEF client in C++ (not Objective‑C). This allows returning CefRefPtr<...>
@class CEFContainerView;
class SimpleClient : public CefClient, public CefLifeSpanHandler {
public:
    explicit SimpleClient(CEFContainerView* owner) : owner_(owner) {}

    CefRefPtr<CefLifeSpanHandler> GetLifeSpanHandler() override { return this; }

    // CefLifeSpanHandler
    void OnAfterCreated(CefRefPtr<CefBrowser> browser) override;
    void OnBeforeClose(CefRefPtr<CefBrowser> browser) override;

private:
    CEFContainerView* owner_ = nullptr; // not retained
    IMPLEMENT_REFCOUNTING(SimpleClient);
};

// Minimal CefApp to set command-line switches before processes start
class SimpleApp : public CefApp, public CefBrowserProcessHandler {
public:
    void OnBeforeCommandLineProcessing(const CefString& /*process_type*/, CefRefPtr<CefCommandLine> command_line) override {
        // Critical switches to prevent CEF from interfering with SwiftUI
        command_line->AppendSwitch("disable-web-security");
        command_line->AppendSwitch("disable-features=VizDisplayCompositor");
        command_line->AppendSwitch("no-sandbox");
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
        command_line->AppendSwitch("no-sandbox");
    }

private:
    IMPLEMENT_REFCOUNTING(SimpleApp);
};

// Helper subprocess app implementation
class HelperApp : public CefApp {
public:
    void OnBeforeCommandLineProcessing(const CefString& process_type, CefRefPtr<CefCommandLine> command_line) override {
        command_line->AppendSwitch("no-sandbox");
    }

private:
    IMPLEMENT_REFCOUNTING(HelperApp);
};

static CefRefPtr<SimpleApp> g_app;
static CefRefPtr<HelperApp> g_helper_app;
static BOOL gCEFInitialized = NO;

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

        settings.log_severity = LOGSEVERITY_VERBOSE;
        NSURL *logFile = [cefDir URLByAppendingPathComponent:@"cef.log"];
        CefString(&settings.log_file) = logFile.path.UTF8String;
    }

    g_app = new SimpleApp();
    const bool success = CefInitialize(main_args, settings, g_app.get(), nullptr);
    gCEFInitialized = success ? YES : NO;
}

} // extern "C"

@interface CEFContainerView () {
    CefRefPtr<CefBrowser> _browser;
    CefRefPtr<SimpleClient> _client;
    NSString *_pendingURLString;
}
- (void)onBrowserCreated:(CefRefPtr<CefBrowser>)browser;
- (void)onBrowserClosed:(CefRefPtr<CefBrowser>)browser;
@end

@implementation CEFContainerView

- (instancetype)initWithFrame:(NSRect)frameRect {
    self = [super initWithFrame:frameRect];
    if (self) {
        // Initialization is now handled in the AppDelegate.
        // CEFEnsureInitialized();
        _client = new SimpleClient(self);
        [self createBrowserIfNeededWithURL:@"about:blank"];
    }
    return self;
}

- (void)dealloc {
    if (_browser) {
        _browser->GetHost()->CloseBrowser(true);
        _browser = nullptr;
    }
    _client = nullptr;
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

    CefWindowInfo window_info;
    CefRect bounds(0, 0, (int)NSWidth(self.bounds), (int)NSHeight(self.bounds));
    window_info.SetAsChild((__bridge CefWindowHandle)self, bounds);

    CefString cefURL = urlString.UTF8String;
    CefBrowserHost::CreateBrowser(window_info, _client.get(), cefURL, browser_settings, nullptr, nullptr);
}

- (void)loadURLString:(NSString *)urlString {
    if (!_browser) {
        _pendingURLString = [urlString copy];
        [self createBrowserIfNeededWithURL:urlString];
        return;
    }
    CefString cefURL = urlString.UTF8String;
    _browser->GetMainFrame()->LoadURL(cefURL);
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

@end

// MARK: - SimpleClient (CEF callbacks)

void SimpleClient::OnAfterCreated(CefRefPtr<CefBrowser> browser) {
    if (owner_) {
        [owner_ onBrowserCreated:browser];
    }
}

void SimpleClient::OnBeforeClose(CefRefPtr<CefBrowser> browser) {
    if (owner_) {
        [owner_ onBrowserClosed:browser];
    }
}
