//
//  AppIconView.swift
//  DeskFrame
//

import SwiftUI

/// The app's real icon (from DeskFrame.icon), shared by the Home and About screens.
struct AppIconView: View {
    var size: CGFloat = 112

    var body: some View {
        Image(nsImage: NSApp.applicationIconImage)
            .resizable()
            .scaledToFit()
            .frame(width: size, height: size)
            .shadow(color: .black.opacity(0.3), radius: size * 0.1, y: size * 0.04)
    }
}
