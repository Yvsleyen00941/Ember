import AppKit
import ServiceManagement
import SwiftUI

enum Login {
    static func set(_ on: Bool) {
        do { try on ? SMAppService.mainApp.register() : SMAppService.mainApp.unregister() }
        catch { NSSound.beep(); if on { SMAppService.openSystemSettingsLoginItems() } }
    }
}

/// The first opening. Ember is silent most of the day, so this is where you see what it does: on this very window.
final class WelcomeWindow: NSObject, NSWindowDelegate {
    private static var shared: WelcomeWindow?
    static let size = CGSize(width: 480, height: 548)
    let window: NSWindow
    private var fire: Fire?

    static func show() {
        if shared == nil { shared = WelcomeWindow() }
        NSApp.activate(); shared!.window.makeKeyAndOrderFront(nil)
    }
    override init() {
        window = NSWindow(contentRect: CGRect(origin: .zero, size: Self.size), styleMask: [.titled, .closable, .fullSizeContentView], backing: .buffered, defer: false)
        super.init()
        window.titlebarAppearsTransparent = true; window.titleVisibility = .hidden; window.title = "Welcome to Ember"
        window.isMovableByWindowBackground = true; window.isReleasedWhenClosed = false; window.delegate = self
        let host = NSHostingView(rootView: WelcomeView(show: { [weak self] in self?.play(memory: $0) }, done: { [weak self] in self?.window.close() }))
        host.sizingOptions = []; host.safeAreaRegions = []   // the view fills the whole window, also under the title bar
        window.contentView = host; window.setFrame(CGRect(origin: .zero, size: Self.size), display: false)
        window.center()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.9) { [weak self] in self?.play(memory: false) }
    }
    private func play(memory: Bool) {
        guard window.isVisible, !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else { return }
        fire?.onDead = nil; fire?.die()
        let f = Fire(level: 0.8, forMemory: memory, cooling: false)
        f.place(Geometry.flip(window.frame)); f.panel.order(.above, relativeTo: window.windowNumber)
        f.onDead = { [weak self] in self?.fire = nil }; fire = f
    }
    func windowDidMove(_ n: Notification) { fire?.place(Geometry.flip(window.frame)) }
    func windowWillClose(_ n: Notification) { fire?.onDead = nil; fire?.die(); fire = nil; Self.shared = nil }
}

struct WelcomeView: View {
    var show: (Bool) -> Void = { _ in }, done: () -> Void = {}
    @State private var login = SMAppService.mainApp.status == .enabled
    @Environment(\.colorScheme) private var scheme
    private var dark: Bool { scheme == .dark }
    private var ink: Color { dark ? Color(red: 0.97, green: 0.95, blue: 0.93) : Color(red: 0.11, green: 0.11, blue: 0.12) }

    var body: some View {
        VStack(spacing: 0) {
            Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 104, height: 104).accessibilityHidden(true)
            Text("Ember").font(.system(size: 38, weight: .medium)).tracking(-1).padding(.top, 6)
            Text("Shows which app is giving your Mac a hard time.").font(.system(size: 15)).opacity(0.65).padding(.top, 4)
            HStack(spacing: 12) {
                tile("Heat", "An app works your processor hard, and your Mac gets warm.", false)
                tile("Memory", "Your Mac runs short of memory, and one app holds the most.", true)
            }.padding(.top, 26)
            Text("Click one to see it on this window. The rest of the day Ember is quiet: it waits until you stop typing, shows up for a few seconds, and leaves.")
                .font(.system(size: 13)).lineSpacing(3).multilineTextAlignment(.center).opacity(0.65).padding(.top, 20).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            HStack {
                Toggle("Open at login", isOn: $login).toggleStyle(.switch).controlSize(.small).font(.system(size: 13))
                    .onChange(of: login) { _, on in Login.set(on); login = SMAppService.mainApp.status == .enabled }
                Spacer()
                Button(action: done) {
                    Text("Got it").font(.system(size: 14, weight: .medium)).foregroundStyle(dark ? .black : .white)
                        .padding(.horizontal, 24).frame(height: 38).background(Capsule().fill(ink)).contentShape(Capsule())
                }.buttonStyle(.plain).keyboardShortcut(.defaultAction)
            }
        }
        .foregroundStyle(ink)
        .padding(EdgeInsets(top: 44, leading: 34, bottom: 28, trailing: 34))
        .frame(width: WelcomeWindow.size.width, height: WelcomeWindow.size.height)
        .background(sky).ignoresSafeArea()
    }
    private var sky: some View {
        let light = [Color(red: 0.99, green: 0.92, blue: 0.87), Color(red: 0.95, green: 0.94, blue: 0.97), Color(red: 0.86, green: 0.90, blue: 0.99)]
        let night = [Color(red: 0.20, green: 0.14, blue: 0.15), Color(red: 0.11, green: 0.11, blue: 0.15), Color(red: 0.10, green: 0.12, blue: 0.20)]
        return LinearGradient(colors: dark ? night : light, startPoint: .topLeading, endPoint: .bottomTrailing)
    }
    private func tile(_ title: String, _ text: String, _ memory: Bool) -> some View {
        Button { show(memory) } label: {
            VStack(alignment: .leading, spacing: 6) {
                Capsule().fill(LinearGradient(colors: memory ? [Color(red: 0.45, green: 0.31, blue: 0.80), Color(red: 0.80, green: 0.69, blue: 1)] : [Color(red: 0.88, green: 0.31, blue: 0.28), Color(red: 1, green: 0.74, blue: 0.52)], startPoint: .leading, endPoint: .trailing))
                    .frame(width: 54, height: 12).padding(.bottom, 4)
                Text(title).font(.system(size: 15, weight: .semibold))
                Text(text).font(.system(size: 12.5)).lineSpacing(2).opacity(0.65).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
            }
            .padding(16).frame(maxWidth: .infinity, minHeight: 132, alignment: .topLeading)
            .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(dark ? Color.white.opacity(0.07) : Color.white.opacity(0.75)))
            .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(.white.opacity(dark ? 0.1 : 0.9)))
            .shadow(color: .black.opacity(dark ? 0 : 0.06), radius: 10, y: 4).contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityHint("Shows it on this window")
    }
}
