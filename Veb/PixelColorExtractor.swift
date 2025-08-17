//
//  PixelColorExtractor.swift
//  Veb
//
//  Created by Владислав Калиниченко on 13.08.2025.
//

import SwiftUI
import AppKit
import Combine

class PixelColorExtractor: ObservableObject {
    @Published var dominantColor: Color = .clear
    
    func extractColorFromView(_ view: NSView) {
        // Use direct view capture approach instead of layer contents
        extractColorFromViewDirectly(view)
    }
    
    private func extractColorFromViewDirectly(_ view: NSView) {
        let rect = NSRect(x: 0, y: view.bounds.height - 3, width: view.bounds.width, height: 3)
        
        guard let bitmap = view.bitmapImageRepForCachingDisplay(in: rect) else {
            return
        }
        
        view.cacheDisplay(in: rect, to: bitmap)
        
        var redSum: Int = 0
        var greenSum: Int = 0
        var blueSum: Int = 0
        var pixelCount: Int = 0
        
        let width = Int(bitmap.size.width)
        let height = Int(bitmap.size.height)
        
        // Sample every 10th pixel for speed
        for y in 0..<height {
            for x in stride(from: 0, to: width, by: 10) {
                if let color = bitmap.colorAt(x: x, y: y) {
                    let red = Int(color.redComponent * 255)
                    let green = Int(color.greenComponent * 255)
                    let blue = Int(color.blueComponent * 255)
                    
                    if !isNearWhiteOrBlack(red: red, green: green, blue: blue) {
                        redSum += red
                        greenSum += green
                        blueSum += blue
                        pixelCount += 1
                    }
                }
            }
        }
        
        guard pixelCount > 0 else {
            dominantColor = .gray.opacity(0.3)
            return
        }
        
        let avgRed = Double(redSum) / Double(pixelCount) / 255.0
        let avgGreen = Double(greenSum) / Double(pixelCount) / 255.0
        let avgBlue = Double(blueSum) / Double(pixelCount) / 255.0
        
        DispatchQueue.main.async {
            withAnimation(.easeInOut(duration: 0.5)) {
                self.dominantColor = Color(red: avgRed, green: avgGreen, blue: avgBlue, opacity: 0.4)
            }
        }
    }
    
    private func isNearWhiteOrBlack(red: Int, green: Int, blue: Int) -> Bool {
        let brightness = (red + green + blue) / 3
        return brightness < 30 || brightness > 225 // Skip very dark or very light pixels
    }
}

extension NSBitmapImageRep {
    func colorAt(x: Int, y: Int) -> NSColor? {
        guard x >= 0, x < pixelsWide, y >= 0, y < pixelsHigh else { return nil }
        
        let pixelData = bitmapData!
        let bytesPerPixel = 4
        let bytesPerRow = self.bytesPerRow
        let pixelIndex = y * bytesPerRow + x * bytesPerPixel
        
        let red = CGFloat(pixelData[pixelIndex]) / 255.0
        let green = CGFloat(pixelData[pixelIndex + 1]) / 255.0
        let blue = CGFloat(pixelData[pixelIndex + 2]) / 255.0
        let alpha = CGFloat(pixelData[pixelIndex + 3]) / 255.0
        
        return NSColor(red: red, green: green, blue: blue, alpha: alpha)
    }
}
