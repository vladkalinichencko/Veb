#import <Cocoa/Cocoa.h>

NS_ASSUME_NONNULL_BEGIN

// C-callable API for Swift
#ifdef __cplusplus
extern "C" {
#endif
// Ensure CEF is initialized in the current process. Safe to call multiple times.
void CEFEnsureInitialized(void);

// Pump one iteration of the CEF message loop (required on macOS).
void CEFDoMessageLoopWork(void);

// Return >= 0 if this process is a CEF sub-process and should exit with the returned code.
int CEFExecuteSubprocessIfNeeded(void);
#ifdef __cplusplus
}
#endif

// Context menu request callback - UI layer handles menu creation
typedef void(^ContextMenuRequestCallback)(CGPoint location, BOOL hasSelection, NSString *selectedText, BOOL isEditable, BOOL isImage, NSString *imageSourceURL, BOOL isVideo, NSString *videoSourceURL, BOOL isLink, NSString *linkURL, NSString *pageURL);

// A lightweight NSView that hosts a CEF browser as its child view.
@interface CEFContainerView : NSView
- (void)setContextMenuRequestCallback:(ContextMenuRequestCallback)callback;
- (void)_requestContextMenuAtPoint:(CGPoint)point withSelection:(BOOL)hasSelection selectedText:(NSString *)selectedText isEditable:(BOOL)isEditable isImage:(BOOL)isImage imageSourceURL:(NSString *)imageSourceURL isVideo:(BOOL)isVideo videoSourceURL:(NSString *)videoSourceURL isLink:(BOOL)isLink linkURL:(NSString *)linkURL pageURL:(NSString *)pageURL;

// Browser actions for context menu
- (void)goBack;
- (void)reload;
 - (void)stop;
- (void)savePageAs;
- (void)printPage;
- (void)inspectElement;
- (void)loadURLString:(NSString *)urlString;
- (void)executeJavaScript:(NSString *)script;
- (void)zoomIn;
- (void)zoomOut;
- (void)setZoomLevel:(double)level;
- (double)zoomLevel;
- (BOOL)canGoBack;
- (BOOL)canGoForward;
- (NSString *)currentURL;
@end

NS_ASSUME_NONNULL_END
