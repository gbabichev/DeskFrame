//
//  AboutView.swift
//  DeskFrame
//

import SwiftUI

/// The app, the developer and a few links, on one scrolling page. It is a sheet over the main
/// window, opened from the app menu's About item, with a Done button below.
struct AboutView: View {
    @Environment(\.dismiss) private var dismiss

    private static let links: [(title: LocalizedStringKey, symbol: String, tint: Color, url: String)] = [
        ("Explore my apps", "square.grid.2x2.fill", .purple, "https://georgebabichev.com/#projects"),
    ]

    private var version: String {
        let info = Bundle.main.infoDictionary
        let short = info?["CFBundleShortVersionString"] as? String ?? "1.0"
        let build = info?["CFBundleVersion"] as? String ?? "1"
        return "Version \(short) (\(build))"
    }

    var body: some View {
        VStack(spacing: 0) {
            page
            Divider()
            HStack {
                Spacer()
                Button("Done") { dismiss() }
                    .keyboardShortcut(.defaultAction)
            }
            .padding(14)
        }
        .frame(width: 440, height: 640)
        .onExitCommand { dismiss() }
    }

    private var page: some View {
        ScrollView {
            VStack(spacing: 20) {
                header
                developer
                linkList
                Text(verbatim: "© \(Calendar.current.component(.year, from: Date())) George Babichev")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .padding(.top, 4)
            }
            .padding(20)
            .frame(maxWidth: 520)
            .frame(maxWidth: .infinity)
        }
        .background {
            LinearGradient(
                colors: [Color.blue.opacity(0.28), Color.purple.opacity(0.0)],
                startPoint: .top, endPoint: .center
            )
            .ignoresSafeArea()
        }
    }

    /// The icon, the name and the version.
    private var header: some View {
        VStack(spacing: 10) {
            AppIconTile(symbol: "photo.stack.fill", size: 104)
                .accessibilityHidden(true)
            Text("DeskFrame")
                .font(.system(.largeTitle, design: .rounded, weight: .heavy))
            Text("A quiet slideshow for your desk.")
                .font(.system(.callout, design: .rounded, weight: .semibold))
                .foregroundStyle(.secondary)
            Text(version)
                .font(.system(.caption, design: .rounded, weight: .bold))
                .foregroundStyle(.secondary)
                .padding(.horizontal, 12)
                .padding(.vertical, 5)
                .background(.thinMaterial, in: Capsule())
                .padding(.top, 2)
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 8)
        .accessibilityElement(children: .combine)
    }

    private var developer: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 14) {
                DeveloperPhoto()
                VStack(alignment: .leading, spacing: 2) {
                    Text("George Babichev")
                        .font(.system(.headline, design: .rounded))
                    Text("Meet the developer")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            }
            Text("I build small, focused, native apps for Mac, iPhone and iPad. DeskFrame turns your folders of photos into a calm, full-screen slideshow, with no ads and no tracking.")
                .font(.callout)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
    }

    private var linkList: some View {
        VStack(spacing: 0) {
            ForEach(Array(Self.links.enumerated()), id: \.offset) { index, link in
                if let url = URL(string: link.url) {
                    Link(destination: url) {
                        HStack(spacing: 14) {
                            Image(systemName: link.symbol)
                                .font(.system(size: 15, weight: .semibold))
                                .foregroundStyle(.white)
                                .frame(width: 32, height: 32)
                                .background(link.tint.gradient, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                                .accessibilityHidden(true)
                            Text(link.title)
                                .font(.system(.body, design: .rounded, weight: .semibold))
                                .foregroundStyle(.primary)
                            Spacer(minLength: 8)
                            Image(systemName: "arrow.up.right")
                                .font(.footnote.weight(.bold))
                                .foregroundStyle(.tertiary)
                                .accessibilityHidden(true)
                        }
                        .padding(.horizontal, 16)
                        .padding(.vertical, 12)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    if index < Self.links.count - 1 {
                        Divider().padding(.leading, 62)
                    }
                }
            }
        }
        .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
    }
}

/// The developer's photo in a circle, or a plain avatar if the picture is missing.
private struct DeveloperPhoto: View {
    var body: some View {
        Image("gbabichev")
            .resizable()
            .scaledToFill()
            .offset(y: 4)
            .frame(width: 64, height: 64)
            .clipShape(Circle())
            .overlay(Circle().stroke(Color.secondary.opacity(0.25), lineWidth: 1))
            .accessibilityHidden(true)
    }
}

/// How the app menu's About item reaches the window's sheet.
private struct AboutPresentationKey: FocusedValueKey {
    typealias Value = Binding<Bool>
}

extension FocusedValues {
    var showsAbout: Binding<Bool>? {
        get { self[AboutPresentationKey.self] }
        set { self[AboutPresentationKey.self] = newValue }
    }
}

/// Replaces the standard About window in the app menu with the About sheet.
struct AboutCommands: Commands {
    @FocusedBinding(\.showsAbout) private var showsAbout

    var body: some Commands {
        CommandGroup(replacing: .appInfo) {
            Button("About DeskFrame") { showsAbout = true }
                .disabled(showsAbout == nil)
        }
    }
}

#Preview {
    AboutView()
}

/// The app's gradient icon tile, shared by the Home and About screens.
struct AppIconTile: View {
    var symbol: String
    var size: CGFloat = 96

    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: size * 0.46, weight: .medium))
            .foregroundStyle(.white)
            .symbolRenderingMode(.hierarchical)
            .frame(width: size, height: size)
            .background(
                LinearGradient(colors: [.blue, .purple], startPoint: .topLeading, endPoint: .bottomTrailing),
                in: RoundedRectangle(cornerRadius: size * 0.23, style: .continuous))
            .shadow(color: .purple.opacity(0.5), radius: size * 0.25, y: size * 0.08)
    }
}
