import SwiftUI
import UIKit

/// "I'm here", lifted instead of tapped — a tap is too easy to hit by accident in a crowd.
/// The pill follows the thumb up; a pink glow rises from the bottom edge with the distance.
/// Let go short and it snaps home; past the line it shrinks to a dot and flies off, then `send` runs.
/// VoiceOver and Switch Control get a plain activate action.
/// Motion from INTERACTION_TASTE R5 (lift to pay): 1:1 follow, ~130 ms snap back, ~250 ms fly-off.
struct LiftToSend: View {
    let title: String
    let send: () -> Void
    @Binding var lift: CGFloat           // 0…1, shared with the glow drawn by the parent
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var dy: CGFloat = 0
    @State private var armed = false
    @State private var flying = false
    @State private var hidden = false
    @State private var hinted = false

    static let threshold: CGFloat = 120

    var body: some View {
        Text(title)
            .font(DS.px(22)).textCase(.uppercase)
            .foregroundStyle(Color(hex: 0x3D0030).opacity(1 - Double(lift) * 0.45))
            .frame(maxWidth: .infinity).frame(height: DS.S.cta)
            .background(CheckerFill())
            .overlay(RoundedRectangle(cornerRadius: DS.R.md, style: .continuous).stroke(.white.opacity(0.55), lineWidth: 8).blur(radius: 7))
            .clipShape(RoundedRectangle(cornerRadius: flying ? 28 : DS.R.md, style: .continuous))
            .shadow(color: DS.C.pinkHot.opacity(0.35 + 0.3 * Double(lift)), radius: 16, y: 8)
            .overlay(alignment: .top) { chevrons.offset(y: -20).opacity(dy == 0 && !flying ? 1 : 0) }
            .scaleEffect(flying ? 0.12 : 1)
            .offset(y: flying ? -560 : dy)
            .opacity(hidden ? 0 : 1)
            .blur(radius: hidden ? 8 : 0)
            .gesture(drag)
            .onTapGesture { nudge() }
            .sensoryFeedback(.impact(weight: .light), trigger: armed) { _, new in new }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(title)
            .accessibilityHint("Sends your spot to the group.")
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { send() }
    }

    private var chevrons: some View {
        VStack(spacing: -3) {
            ForEach(0..<2) { i in
                Image(systemName: "chevron.compact.up").font(.system(size: 15, weight: .heavy)).foregroundStyle(.white)
                    .opacity(hinted ? 1 : 0.35 + 0.25 * Double(1 - i))
            }
        }
        .accessibilityHidden(true)
    }

    private var drag: some Gesture {
        DragGesture(minimumDistance: 6)
            .onChanged { g in
                guard !flying else { return }
                var d = min(0, g.translation.height)
                if d < -Self.threshold { d = -Self.threshold + (d + Self.threshold) * 0.35 }   // rubber band past the line
                dy = d
                lift = min(1, -d / Self.threshold)
                armed = -d >= Self.threshold
            }
            .onEnded { g in
                guard !flying else { return }
                let flick = g.predictedEndTranslation.height < -Self.threshold * 1.6
                if armed || flick { fly() } else {
                    withAnimation(.spring(response: 0.22, dampingFraction: 0.85)) { dy = 0; lift = 0 }
                }
                armed = false
            }
    }

    /// A tap doesn't send — it shows how: the chevrons light and the pill hops a little.
    private func nudge() {
        Haptic.tap()
        withAnimation(.spring(response: 0.18, dampingFraction: 0.6)) { dy = -14; hinted = true }
        withAnimation(.spring(response: 0.3, dampingFraction: 0.8).delay(0.14)) { dy = 0 }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.9) { withAnimation(.easeOut(duration: 0.3)) { hinted = false } }
    }

    private func fly() {
        Haptic.thud()
        if reduceMotion {
            dy = 0; lift = 0; send(); return
        }
        withAnimation(.spring(response: 0.28, dampingFraction: 1)) { flying = true; lift = 0 }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.26) {
            send()
            var t = Transaction(); t.disablesAnimations = true
            withTransaction(t) { flying = false; dy = 0; hidden = true }
            // comes back from below, blurred in
            withAnimation(.easeOut(duration: 0.3).delay(0.9)) { hidden = false }
        }
    }
}

/// The light that rises from the bottom edge while you lift.
struct LiftGlow: View {
    let lift: CGFloat
    var body: some View {
        Ellipse()
            .fill(RadialGradient(colors: [DS.C.pinkHot.opacity(0.85), DS.C.pinkHot.opacity(0.3), .clear], center: .center, startRadius: 0, endRadius: 260))
            .frame(width: 560, height: 520)
            .blur(radius: 12)
            .scaleEffect(0.7 + 0.4 * lift)
            .opacity(Double(lift))
            .offset(y: 60)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

/// After sending: a glow runs round the screen's rim, top first, then fades. (R5)
struct RimGlow: View {
    let trigger: Int
    @State private var p: CGFloat = 0
    @State private var o: Double = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            RimSide(right: true).trim(from: 0, to: p).stroke(DS.C.pinkHot, style: StrokeStyle(lineWidth: 5, lineCap: .round))
            RimSide(right: false).trim(from: 0, to: p).stroke(DS.C.pinkHot, style: StrokeStyle(lineWidth: 5, lineCap: .round))
        }
        .shadow(color: DS.C.pinkHot, radius: 10)
        .opacity(o)
        .ignoresSafeArea()
            .allowsHitTesting(false)
            .accessibilityHidden(true)
            .onChange(of: trigger) { _, _ in
                guard !reduceMotion else { return }
                p = 0; o = 1
                withAnimation(.easeInOut(duration: 0.45)) { p = 1 }
                withAnimation(.easeOut(duration: 0.6).delay(0.5)) { o = 0 }
            }
    }
}

/// One side of the screen's rim, from the top centre down to the bottom centre.
private struct RimSide: Shape {
    let right: Bool
    func path(in r: CGRect) -> Path {
        let c: CGFloat = 54, x = right ? r.maxX - 2.5 : r.minX + 2.5, top = r.minY + 2.5, bot = r.maxY - 2.5
        var p = Path()
        p.move(to: CGPoint(x: r.midX, y: top))
        p.addArc(tangent1End: CGPoint(x: x, y: top), tangent2End: CGPoint(x: x, y: bot), radius: c)
        p.addArc(tangent1End: CGPoint(x: x, y: bot), tangent2End: CGPoint(x: r.midX, y: bot), radius: c)
        p.addLine(to: CGPoint(x: r.midX, y: bot))
        return p
    }
}
