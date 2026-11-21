// Copyright 2026 Avida Buyombo
// SPDX-License-Identifier: Apache-2.0

import SwiftUI
import AppKit

/// Native macOS Design System tokens for Witness.
/// Quiet confidence, architectural clarity, and full Dark / Light mode adaptation.
public enum WitnessTheme {
    
    // MARK: - Semantic Surfaces (Adaptive to Dark & Light appearances)
    
    /// Base canvas background (Graphite / Pure Canvas)
    public static var bgDeep: Color {
        Color(nsColor: NSColor(name: nil) { appearance in
            appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
                ? NSColor(red: 0.08, green: 0.09, blue: 0.11, alpha: 1.0) // Deep Neutral Charcoal #14171C
                : NSColor(red: 0.98, green: 0.98, blue: 0.99, alpha: 1.0) // Crisp Clean Neutral Off-White
        })
    }
    
    /// Sidebar surface
    public static var bgSidebar: Color {
        Color(nsColor: NSColor(name: nil) { appearance in
            appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
                ? NSColor(red: 0.06, green: 0.07, blue: 0.08, alpha: 1.0) // Slate #0F1214
                : NSColor(red: 0.95, green: 0.95, blue: 0.96, alpha: 1.0)
        })
    }
    
    /// Card & content surface
    public static var bgSurface: Color {
        Color(nsColor: NSColor(name: nil) { appearance in
            appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
                ? NSColor(red: 0.11, green: 0.12, blue: 0.15, alpha: 1.0) // #1C1F26
                : NSColor(red: 1.0, green: 1.0, blue: 1.0, alpha: 1.0)
        })
    }
    
    /// Elevated popovers, active highlights, segmented controls
    public static var bgElevated: Color {
        Color(nsColor: NSColor(name: nil) { appearance in
            appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
                ? NSColor(red: 0.15, green: 0.17, blue: 0.21, alpha: 1.0) // #262B36
                : NSColor(red: 0.92, green: 0.93, blue: 0.95, alpha: 1.0)
        })
    }
    
    /// Input controls & textfields
    public static var bgCommand: Color {
        Color(nsColor: NSColor(name: nil) { appearance in
            appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
                ? NSColor(red: 0.09, green: 0.10, blue: 0.12, alpha: 1.0)
                : NSColor(red: 0.96, green: 0.96, blue: 0.97, alpha: 1.0)
        })
    }
    
    // MARK: - Restrained Accent & Functional Signals
    
    /// Restrained macOS Sapphire Intelligence Accent (replaces neon cyan)
    public static let cyanAccent = Color(red: 0.18, green: 0.52, blue: 0.92)   // #2E85EB - Refined Sapphire
    
    /// Warm amber warning / Presence indicator
    public static let amberAccent = Color(red: 0.88, green: 0.60, blue: 0.28)  // #E09947 - Restrained Amber
    
    /// Local operational signal
    public static let emeraldSignal = Color(red: 0.20, green: 0.72, blue: 0.48)// #33B87A - Subtle Emerald
    
    /// Restricted / Prohibited / Error alert
    public static let redAlert = Color(red: 0.88, green: 0.32, blue: 0.32)     // #E05252 - Coral Red
    
    /// Semantic memory
    public static let purpleMemory = Color(red: 0.58, green: 0.42, blue: 0.82) // #946BD1 - Muted Violet
    
    // MARK: - Typography & Hairline Separators
    
    public static var textPrimary: Color {
        Color(nsColor: .labelColor)
    }
    
    public static var textSecondary: Color {
        Color(nsColor: .secondaryLabelColor)
    }
    
    public static var textMuted: Color {
        Color(nsColor: .tertiaryLabelColor)
    }
    
    public static var borderSubtle: Color {
        Color(nsColor: .separatorColor).opacity(0.6)
    }
    
    public static let borderFocus = Color(red: 0.18, green: 0.52, blue: 0.92).opacity(0.5)
}

struct SubtleGlassCard: ViewModifier {
    var cornerRadius: CGFloat = 8
    var strokeColor: Color = WitnessTheme.borderSubtle
    
    func body(content: Content) -> some View {
        content
            .background(WitnessTheme.bgSurface)
            .cornerRadius(cornerRadius)
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius)
                    .stroke(strokeColor, lineWidth: 0.5)
            )
    }
}

extension View {
    func subtleGlass(cornerRadius: CGFloat = 8, strokeColor: Color = WitnessTheme.borderSubtle) -> some View {
        self.modifier(SubtleGlassCard(cornerRadius: cornerRadius, strokeColor: strokeColor))
    }
}
