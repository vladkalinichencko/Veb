import SwiftUI
import AppKit
import UniformTypeIdentifiers

/// Context menu information structure matching CEF header
struct ContextMenuInfo {
    let location: CGPoint
    let hasSelection: Bool
    let selectedText: String
    let isEditable: Bool
    let isImage: Bool
    let imageSourceURL: String
    let isVideo: Bool
    let videoSourceURL: String
    let isLink: Bool
    let linkURL: String
    let pageURL: String
}

/// Handles browser context menu creation and presentation - separated from engine concerns
final class BrowserMenuController {
    weak var browserController: BrowserControlling?
    
    init(browserController: BrowserControlling?) {
        self.browserController = browserController
    }

    /// Present native macOS context menu with context information within the given view
    func presentContextMenu(with info: ContextMenuInfo, in view: NSView) {
        guard let controller = browserController else { return }

        // Convert CEF coordinates to macOS coordinates
        // CEF uses top-left (0,0), macOS NSMenu uses bottom-left (0,0)
        let menuPoint = NSPoint(x: info.location.x, y: view.frame.height - info.location.y)
        
        let menu = NSMenu(title: "Browser")
        menu.autoenablesItems = false

        // Determine context and build appropriate menu
        if info.hasSelection && !info.selectedText.isEmpty {
            // Text selection context - only text-related items
            let copyItem = NSMenuItem(title: "Copy", action: #selector(menuCopyText(_:)), keyEquivalent: "c")
            copyItem.target = self
            copyItem.representedObject = info.selectedText
            menu.addItem(copyItem)
        } else if info.isEditable {
            // Editable field context - only input-related items
            let pasteItem = NSMenuItem(title: "Paste", action: #selector(menuPasteText), keyEquivalent: "v")
            pasteItem.target = self
            // Enable paste only if there's text in clipboard
            let hasTextInClipboard = NSPasteboard.general.string(forType: .string)?.isEmpty == false
            pasteItem.isEnabled = hasTextInClipboard
            menu.addItem(pasteItem)
        } else if info.isVideo && !info.videoSourceURL.isEmpty {
            // Video context - only video-related items
            let downloadVideoItem = NSMenuItem(title: "Download Video", action: #selector(menuDownloadVideo(_:)), keyEquivalent: "")
            downloadVideoItem.target = self
            downloadVideoItem.representedObject = info.videoSourceURL
            menu.addItem(downloadVideoItem)

            let saveVideoAsItem = NSMenuItem(title: "Save Video As...", action: #selector(menuSaveVideoAs(_:)), keyEquivalent: "")
            saveVideoAsItem.target = self
            saveVideoAsItem.representedObject = info.videoSourceURL
            menu.addItem(saveVideoAsItem)

            let pictureInPictureItem = NSMenuItem(title: "Picture-in-Picture", action: #selector(menuPictureInPicture(_:)), keyEquivalent: "")
            pictureInPictureItem.target = self
            pictureInPictureItem.representedObject = info.videoSourceURL
            menu.addItem(pictureInPictureItem)

        } else if info.isImage && !info.imageSourceURL.isEmpty {
            // Image context - only image-related items
            let saveImageItem = NSMenuItem(title: "Save Image As...", action: #selector(menuSaveImageAs(_:)), keyEquivalent: "")
            saveImageItem.target = self
            saveImageItem.representedObject = info.imageSourceURL
            menu.addItem(saveImageItem)

            let saveImageToDownloadsItem = NSMenuItem(title: "Save Image to Downloads", action: #selector(menuSaveImageToDownloads(_:)), keyEquivalent: "")
            saveImageToDownloadsItem.target = self
            saveImageToDownloadsItem.representedObject = info.imageSourceURL
            menu.addItem(saveImageToDownloadsItem)

            let copyImageItem = NSMenuItem(title: "Copy Image", action: #selector(menuCopyImage(_:)), keyEquivalent: "")
            copyImageItem.target = self
            copyImageItem.representedObject = info.imageSourceURL
            menu.addItem(copyImageItem)
        } else if info.isLink && !info.linkURL.isEmpty {
            // Link context - only link-related items
            let openLinkItem = NSMenuItem(title: "Open Link", action: #selector(menuOpenLink(_:)), keyEquivalent: "")
            openLinkItem.target = self
            openLinkItem.representedObject = info.linkURL
            menu.addItem(openLinkItem)

            let openLinkInNewTabItem = NSMenuItem(title: "Open Link in New Tab", action: #selector(menuOpenLinkInNewTab(_:)), keyEquivalent: "")
            openLinkInNewTabItem.target = self
            openLinkInNewTabItem.representedObject = info.linkURL
            menu.addItem(openLinkInNewTabItem)

            let copyLinkItem = NSMenuItem(title: "Copy Link", action: #selector(menuCopyLink(_:)), keyEquivalent: "")
            copyLinkItem.target = self
            copyLinkItem.representedObject = info.linkURL
            menu.addItem(copyLinkItem)
        } else {
            // Default context (empty area) - general browser items
            // Back
            let backItem = NSMenuItem(title: "Back", action: #selector(menuGoBack), keyEquivalent: "")
            backItem.target = self
            backItem.isEnabled = controller.canGoBack
            menu.addItem(backItem)

            // Reload
            let reloadItem = NSMenuItem(title: "Reload Page", action: #selector(menuReload), keyEquivalent: "")
            reloadItem.target = self
            menu.addItem(reloadItem)

            menu.addItem(.separator())

            // Save Page As
            let saveItem = NSMenuItem(title: "Save Page As...", action: #selector(menuSavePageAs), keyEquivalent: "")
            saveItem.target = self
            menu.addItem(saveItem)

            // Print
            let printItem = NSMenuItem(title: "Print Page", action: #selector(menuPrintPage), keyEquivalent: "")
            printItem.target = self
            menu.addItem(printItem)

            menu.addItem(.separator())

            // Inspect Element
            let inspectItem = NSMenuItem(title: "Inspect Element", action: #selector(menuInspectElement), keyEquivalent: "")
            inspectItem.target = self
            menu.addItem(inspectItem)
        }

        // Present menu at the click location
        menu.popUp(positioning: nil, at: menuPoint, in: view)
    }
    
    // MARK: - Menu Actions
    
    @objc private func menuGoBack() {
        browserController?.goBack()
    }
    
    @objc private func menuReload() {
        browserController?.reload()
    }
    
    @objc private func menuSavePageAs() {
        browserController?.savePageAs()
    }
    
    @objc private func menuPrintPage() {
        browserController?.printPage()
    }
    
    @objc private func menuInspectElement() {
        browserController?.inspectElement()
    }

    // MARK: - Context-specific Menu Actions

    @objc private func menuCopyText(_ sender: NSMenuItem) {
        if let text = sender.representedObject as? String {
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(text, forType: .string)
        }
    }

    @objc private func menuPasteText() {
        if let text = NSPasteboard.general.string(forType: .string) {
            // For now, we'll use a simple approach to paste text
            // In a real implementation, you'd need to execute JavaScript to paste into the focused element
            // This is a placeholder - CEF would need additional work to support programmatic paste
            print("Paste text: \(String(describing: text))")
        }
    }

    @objc private func menuSaveImageAs(_ sender: NSMenuItem) {
        guard let imageURL = sender.representedObject as? String,
              let url = URL(string: imageURL) else { return }

        let savePanel = NSSavePanel()
        savePanel.allowedContentTypes = [.png, .jpeg, .gif, .tiff, .bmp]

        // Extract filename from URL
        let filename = url.lastPathComponent
        if !filename.isEmpty {
            savePanel.nameFieldStringValue = filename
        }

        savePanel.begin { response in
            if response == .OK, let destinationURL = savePanel.url {
                self.downloadImage(from: url, to: destinationURL)
            }
        }
    }

    @objc private func menuSaveImageToDownloads(_ sender: NSMenuItem) {
        guard let imageURL = sender.representedObject as? String,
              let url = URL(string: imageURL) else { return }

        let downloadsURL = FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first
        guard let downloadsURL = downloadsURL else { return }

        let filename = url.lastPathComponent
        let destinationURL = downloadsURL.appendingPathComponent(filename)

        downloadImage(from: url, to: destinationURL)
    }

    @objc private func menuCopyImage(_ sender: NSMenuItem) {
        guard let imageURL = sender.representedObject as? String,
              let url = URL(string: imageURL) else { return }

        downloadImage(from: url) { data in
            if let data = data {
                let pasteboard = NSPasteboard.general
                pasteboard.clearContents()
                pasteboard.setData(data, forType: .tiff) // macOS pasteboard type for images
            }
        }
    }

    // MARK: - Video Menu Actions

    @objc private func menuDownloadVideo(_ sender: NSMenuItem) {
        guard let videoURL = sender.representedObject as? String,
              let url = URL(string: videoURL) else { return }

        let downloadsURL = FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first
        guard let downloadsURL = downloadsURL else { return }

        let filename = url.lastPathComponent
        let destinationURL = downloadsURL.appendingPathComponent(filename)

        downloadVideo(from: url, to: destinationURL)
    }

    @objc private func menuSaveVideoAs(_ sender: NSMenuItem) {
        guard let videoURL = sender.representedObject as? String,
              let url = URL(string: videoURL) else { return }

        let savePanel = NSSavePanel()
        savePanel.allowedContentTypes = [.movie, .video] // Support common video formats

        // Extract filename from URL
        let filename = url.lastPathComponent
        if !filename.isEmpty {
            savePanel.nameFieldStringValue = filename
        }

        savePanel.begin { response in
            if response == .OK, let destinationURL = savePanel.url {
                self.downloadVideo(from: url, to: destinationURL)
            }
        }
    }

    @objc private func menuPictureInPicture(_ sender: NSMenuItem) {
        // Try to use native macOS Picture-in-Picture first, then fallback to web API
        if tryNativePictureInPicture() {
            print("Using native macOS Picture-in-Picture")
        } else {
            // Fallback to web API
            let pipScript = """
            (function() {
                // Find any video element on the page
                const video = document.querySelector('video');
                
                if (video && typeof video.requestPictureInPicture === 'function') {
                    video.requestPictureInPicture()
                        .then(() => console.log('Picture-in-Picture started'))
                        .catch(error => console.error('Picture-in-Picture failed:', error));
                } else {
                    console.log('Picture-in-Picture not supported or no video found');
                }
            })();
            """

            browserController?.executeJavaScript(pipScript)
            print("Using web Picture-in-Picture API")
        }
    }
    
    private func tryNativePictureInPicture() -> Bool {
        // Try to load private PIP.framework and use PIPViewController
        guard let pipFramework = Bundle(path: "/System/Library/PrivateFrameworks/PIP.framework") else {
            print("PIP.framework not found")
            return false
        }
        
        guard pipFramework.load() else {
            print("Failed to load PIP.framework")
            return false
        }
        
        // Try to get PIPViewController class
        guard let pipViewControllerClass = NSClassFromString("PIPViewController") else {
            print("PIPViewController class not found")
            return false
        }
        
        // Create PIP view controller instance
        guard let pipViewController = pipViewControllerClass.alloc() as? NSViewController else {
            print("Failed to create PIPViewController instance")
            return false
        }
        
        // Try to call init method
        let initSelector = #selector(NSObject.init)
        if pipViewController.responds(to: initSelector) {
            pipViewController.perform(initSelector)
        }
        
        // Try to present as picture-in-picture
        let presentSelector = Selector(("presentViewControllerAsPictureInPicture:"))
        if pipViewController.responds(to: presentSelector) {
            // We need a view controller to present - use the current one or create a simple one
            let contentViewController = NSViewController()
            contentViewController.view = NSView(frame: NSRect(x: 0, y: 0, width: 300, height: 200))
            contentViewController.view.wantsLayer = true
            contentViewController.view.layer?.backgroundColor = NSColor.black.cgColor
            
            pipViewController.perform(presentSelector, with: contentViewController)
            print("Successfully initiated native Picture-in-Picture")
            return true
        }
        
        print("PIPViewController doesn't respond to expected selectors")
        return false
    }

    @objc private func menuOpenLink(_ sender: NSMenuItem) {
        guard let linkURL = sender.representedObject as? String,
              let url = URL(string: linkURL) else { return }

        browserController?.loadURLString(url.absoluteString)
    }

    @objc private func menuOpenLinkInNewTab(_ sender: NSMenuItem) {
        guard let linkURL = sender.representedObject as? String else { return }

        // Post notification to create new tab with this URL
        NotificationCenter.default.post(
            name: NSNotification.Name("CEFNewTabRequested"),
            object: nil,
            userInfo: ["url": linkURL, "activate": true]
        )
    }

    @objc private func menuCopyLink(_ sender: NSMenuItem) {
        if let linkURL = sender.representedObject as? String {
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(linkURL, forType: .string)
        }
    }

    // MARK: - Helper Methods

    private func downloadImage(from sourceURL: URL, to destinationURL: URL? = nil, completion: ((Data?) -> Void)? = nil) {
        let task = URLSession.shared.dataTask(with: sourceURL) { data, response, error in
            if let error = error {
                print("Error downloading image: \(error)")
                completion?(nil)
                return
            }

            guard let data = data else {
                completion?(nil)
                return
            }

            if let destinationURL = destinationURL {
                do {
                    try data.write(to: destinationURL)
                    print("Image saved to: \(destinationURL.path)")
                } catch {
                    print("Error saving image: \(error)")
                }
            } else {
                completion?(data)
            }
        }
        task.resume()
    }

    private func downloadVideo(from sourceURL: URL, to destinationURL: URL) {
        let task = URLSession.shared.downloadTask(with: sourceURL) { tempLocalURL, response, error in
            if let error = error {
                print("Error downloading video: \(error)")
                return
            }

            guard let tempLocalURL = tempLocalURL else {
                print("No temporary URL received")
                return
            }

            do {
                // Check if destination file already exists, if so, make it unique
                var finalDestinationURL = destinationURL
                var counter = 1
                while FileManager.default.fileExists(atPath: finalDestinationURL.path) {
                    let fileExtension = destinationURL.pathExtension
                    let filenameWithoutExtension = destinationURL.deletingPathExtension().lastPathComponent
                    let newFilename = "\(filenameWithoutExtension) (\(counter)).\(fileExtension)"
                    finalDestinationURL = destinationURL.deletingLastPathComponent().appendingPathComponent(newFilename)
                    counter += 1
                }

                try FileManager.default.moveItem(at: tempLocalURL, to: finalDestinationURL)
                print("Video saved to: \(finalDestinationURL.path)")

                print("Video downloaded successfully to: \(finalDestinationURL.path)")
            } catch {
                print("Error saving video: \(error)")
            }
        }
        task.resume()
    }
}
