import SwiftUI

struct RootView: View {
    @Environment(AppModel.self) private var m

    var body: some View {
        ZStack {
            DS.C.bg.ignoresSafeArea()
            screen
                .id(screenKey)
                .transition(.asymmetric(insertion: .opacity.combined(with: .scale(scale: 0.985)), removal: .opacity))
            if m.flashingMine { FlashView().transition(.opacity).zIndex(5) }
            FloatingSheet().zIndex(4)
            ToastView().zIndex(6)
        }
        .animation(.smooth(duration: 0.3), value: m.flashingMine)
    }

    private var screenKey: String {
        switch m.screen {
        case .welcome: "welcome"
        case .name: "name"
        case .lobby: "lobby"
        case .join: "join"
        case .home: "home"
        case .find(let id): "find-\(id)"
        }
    }

    @ViewBuilder private var screen: some View {
        switch m.screen {
        case .welcome: WelcomeView()
        case .name(let creating): NameView(creating: creating)
        case .lobby: LobbyView()
        case .join: JoinView()
        case .home: HomeView()
        case .find(let id): FindView(targetId: id)
        }
    }
}

/// Screen frame: 24 margins, header row 46 at the top.
struct ScreenFrame<Content: View>: View {
    @ViewBuilder var content: Content
    var body: some View {
        VStack(spacing: 0) { content }
            .padding(.horizontal, DS.S.margin)
            .padding(.top, 4)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }
}

struct Header<L: View, M: View, R: View>: View {
    @ViewBuilder var left: L
    @ViewBuilder var middle: M
    @ViewBuilder var right: R
    var body: some View {
        ZStack {
            HStack { left; Spacer(); right }
            middle
        }
        .frame(height: DS.S.header)
    }
}

struct BackButton: View {
    var action: () -> Void
    var body: some View {
        Button(action: { Haptic.tap(); action() }) { PuffBack() }.buttonStyle(PressScale(scale: 0.9)).accessibilityLabel("Back")
    }
}

// MARK: - Toast

struct ToastView: View {
    @Environment(AppModel.self) private var m
    var body: some View {
        VStack {
            if let t = m.toast {
                HStack(spacing: 12) {
                    Text(t.warn ? "!" : "✓").font(DS.px(16.5)).foregroundStyle(.black)
                        .frame(width: 26, height: 26)
                        .background(t.warn ? DS.C.warn : DS.C.lime, in: RoundedRectangle(cornerRadius: 7))
                    Text(t.text).font(DS.sans(14, .medium)).foregroundStyle(.black).frame(maxWidth: .infinity, alignment: .leading)
                }
                .padding(.horizontal, 16).padding(.vertical, 14)
                .background(.white, in: RoundedRectangle(cornerRadius: DS.R.md, style: .continuous))
                .shadow(color: .black.opacity(0.5), radius: 20, y: 10)
                .padding(.horizontal, 12)
                .transition(.move(edge: .top).combined(with: .opacity))
                .onTapGesture { withAnimation { m.toast = nil } }
            }
            Spacer()
        }
        .padding(.top, 6)
    }
}

// MARK: - Floating sheet (CRED: 12 margin, r40, padding 40/20/24/20, scrim + blur)

struct FloatingSheet: View {
    @Environment(AppModel.self) private var m
    var body: some View {
        ZStack(alignment: .bottom) {
            if m.sheet != nil {
                Rectangle().fill(.black.opacity(0.6)).background(.ultraThinMaterial.opacity(0.6))
                    .ignoresSafeArea()
                    .onTapGesture { if m.sheet != .permission { withAnimation(.smooth) { m.sheet = nil } } }
                    .transition(.opacity)
            }
            if let s = m.sheet {
                VStack(spacing: 0) { SheetContent(kind: s) }
                    .padding(.top, 40).padding(.horizontal, 20).padding(.bottom, 24)
                    .frame(maxWidth: .infinity)
                    .background(DS.C.card, in: RoundedRectangle(cornerRadius: DS.R.xxxl, style: .continuous))
                    .padding(.horizontal, 12).padding(.bottom, 12)
                    .transition(.move(edge: .bottom))
                    .id(s)
            }
        }
        .animation(.spring(response: 0.42, dampingFraction: 0.86), value: m.sheet)
        .ignoresSafeArea(edges: .bottom)
    }
}
