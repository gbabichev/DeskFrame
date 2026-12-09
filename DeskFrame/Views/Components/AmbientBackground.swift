//
//  AmbientBackground.swift
//  DeskFrame
//

import SwiftUI

struct AmbientBackground: View {
    var body: some View {
        ZStack {
            LinearGradient(colors: [Color(red: 0.05, green: 0.06, blue: 0.14), Color(red: 0.10, green: 0.05, blue: 0.18)],
                           startPoint: .topLeading, endPoint: .bottomTrailing)
            Circle().fill(.blue.opacity(0.28)).frame(width: 420).blur(radius: 110).offset(x: -220, y: -180)
            Circle().fill(.purple.opacity(0.28)).frame(width: 460).blur(radius: 120).offset(x: 240, y: 200)
        }
        .ignoresSafeArea()
    }
}
