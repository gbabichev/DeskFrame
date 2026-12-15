//
//  ContentView.swift
//  DeskFrame
//

import SwiftUI

struct ContentView: View {
    @Bindable var model: SlideshowModel
    @State private var controlsVisible = true
    @State private var pointerLocation: CGPoint?
    @State private var hideTask: Task<Void, Never>?
    @State private var showingAbout = false
    @State private var isDropTargeted = false

    /// Home is shown on request, or whenever there is nothing to play.
    private var showingHome: Bool {
        model.showHome || (!model.isScanning && model.imageCount == 0)
    }

    var body: some View {
        ZStack {
            if showingHome {
                HomeView(model: model)
                    .transition(.opacity)
            } else {
                slideshow
                    .transition(.opacity)
            }
        }
        .animation(.easeInOut(duration: 0.3), value: showingHome)
        .sheet(isPresented: $showingAbout) { AboutView() }
        .dropDestination(for: URL.self) { urls, _ in model.add(urls) } isTargeted: { isDropTargeted = $0 }
        .overlay { if isDropTargeted { DropOverlay() } }
        .animation(.easeOut(duration: 0.15), value: isDropTargeted)
        .focusedSceneValue(\.showsAbout, $showingAbout)
        .background(Color.black.ignoresSafeArea())
        .frame(minWidth: 600, minHeight: 360)
        .onContinuousHover { phase in
            // Only real movement counts: hover events can also fire when the view updates under a
            // resting pointer, which would keep the controls up indefinitely.
            guard case .active(let location) = phase, location != pointerLocation else { return }
            pointerLocation = location
            revealControls()
        }
        .onChange(of: model.settings) { old, _ in model.settingsChanged(from: old) }
        .onChange(of: model.filesVersion) { model.libraryChanged() }
        .onChange(of: showingHome) { _, home in if !home { revealControls() } }
        .onAppear { revealControls() }
    }

    private var slideshow: some View {
        ZStack {
            if let image = model.currentImage {
                // Size the image to the window explicitly: in fill mode it is larger than the
                // window, and must not be allowed to grow the layout the controls sit in.
                GeometryReader { geo in
                    if model.settings.panEffect {
                        // Lasts the display time plus the crossfade, so it never stalls before the next image.
                        PanningImage(image: image, size: geo.size, duration: max(1, model.settings.interval) + 1)
                    } else {
                        Image(nsImage: image)
                            .resizable()
                            .aspectRatio(contentMode: model.settings.fillScreen ? .fill : .fit)
                            .frame(width: geo.size.width, height: geo.size.height)
                            .clipped()
                    }
                }
                .id(model.slideID)
                .transition(.opacity)

                VStack {
                    InfoPill(model: model).padding(.top, 36)
                    Spacer()
                    ControlBar(model: model)
                        // Clicking without moving the pointer also restarts the countdown.
                        .simultaneousGesture(TapGesture().onEnded { revealControls() })
                        .padding(.bottom, 24)
                }
                .opacity(controlsVisible ? 1 : 0)
                .allowsHitTesting(controlsVisible)
            } else {
                LoadingView(model: model)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .ignoresSafeArea()   // run under the (hidden) title bar area
    }

    /// Shows the control bar and cursor, then hides both after a few idle seconds.
    private func revealControls() {
        controlsVisible = true
        hideTask?.cancel()
        hideTask = Task {
            try? await Task.sleep(for: .seconds(2.5))
            guard !Task.isCancelled, !showingHome else { return }
            withAnimation(.easeOut(duration: 0.4)) { controlsVisible = false }
            NSCursor.setHiddenUntilMouseMoves(true)
        }
    }
}
