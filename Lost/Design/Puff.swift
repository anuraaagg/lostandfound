import SwiftUI

// MARK: - The material
//
// Everything "inflated" is drawn the same way, on a Canvas:
//   silhouette → bright inner rim top-left + dark inner rim bottom-right (inner shadows
//   via .invertsAlpha + .sourceAtop) → a soft specular blob → a small drop shadow.
// Clouds and ticket chains add a goo pass first (blur + alpha threshold) so shapes fuse.

extension GraphicsContext {
    /// Draws whatever `content` draws, inflated. `depth` scales the light (1 ≈ a 40 pt object).
    func puff(depth d: CGFloat, shade: Color? = nil, specular: CGRect? = nil, _ content: (inout GraphicsContext) -> Void) {
        var outer = self
        outer.drawLayer { drop in
            drop.addFilter(.shadow(color: .black.opacity(0.6), radius: 3 * d, x: 0, y: 3 * d))
            drop.drawLayer { lit in
                lit.addFilter(.shadow(color: shade.map { $0.opacity(0.8) } ?? .black.opacity(0.5), radius: 5 * d, x: -3 * d, y: -4 * d,
                                      blendMode: .sourceAtop, options: [.invertsAlpha, .shadowAbove]))
                lit.addFilter(.shadow(color: .white.opacity(0.8), radius: 4 * d, x: 2.5 * d, y: 3 * d,
                                      blendMode: .sourceAtop, options: [.invertsAlpha, .shadowAbove]))
                lit.drawLayer { s in content(&s) }
                if let sp = specular {
                    lit.drawLayer { h in
                        h.blendMode = .sourceAtop
                        h.addFilter(.blur(radius: max(2, sp.width * 0.22)))
                        h.fill(Ellipse().path(in: sp), with: .color(.white.opacity(0.55)))
                    }
                }
            }
        }
    }

    /// Goo: draws `shapes` blurred and thresholded so neighbours fuse with soft fillets.
    func goo(color: Color, blur: CGFloat, _ shapes: (inout GraphicsContext) -> Void) {
        var c = self
        c.drawLayer { g in
            g.addFilter(.alphaThreshold(min: 0.5, color: color))
            g.addFilter(.blur(radius: blur))
            g.drawLayer { s in shapes(&s) }
        }
    }
}

/// Inflates any view's alpha: a symbol, a word, a shape.
struct Puff<Content: View>: View {
    var size: CGSize
    var depth: CGFloat = 1
    var specular = true
    var shade: Color? = nil
    @ViewBuilder var content: Content

    var body: some View {
        let pad = 12 * depth + 6
        Canvas { ctx, sz in
            guard let sym = ctx.resolveSymbol(id: 0) else { return }
            let c = CGPoint(x: sz.width / 2, y: sz.height / 2)
            let sp = specular ? CGRect(x: pad + size.width * 0.14, y: pad + size.height * 0.08,
                                       width: size.width * 0.42, height: size.height * 0.3) : nil
            ctx.puff(depth: depth, shade: shade, specular: sp) { $0.draw(sym, at: c) }
        } symbols: {
            content.frame(width: size.width, height: size.height).tag(0)
        }
        .frame(width: size.width + pad * 2, height: size.height + pad * 2)
        .padding(-pad)
        .allowsHitTesting(false)
    }
}

// MARK: - Pieces

/// A member: inflated ball with their initial. `ghost` = dashed outline (gone dark), `off` = no location.
struct PuffBall: View {
    var color: Color
    var letter: String
    var size: CGFloat = 40
    var ghost = false
    var off = false

    var body: some View {
        ZStack {
            if ghost {
                Circle().strokeBorder(color, style: StrokeStyle(lineWidth: max(2, size * 0.06), dash: [size * 0.1, size * 0.1]))
                    .frame(width: size - 4, height: size - 4)
            } else {
                Puff(size: CGSize(width: size, height: size), depth: size / 40, shade: off ? nil : color.deep()) {
                    Circle().fill(off ? Color(hex: 0x2A2A2A) : color).padding(2)
                }
            }
            Text(letter.uppercased())
                .font(DS.px(size * 0.5))
                .foregroundStyle(ghost ? color : off ? Color(hex: 0x777777) : .black)
                .offset(y: size * 0.02)
        }
        .frame(width: size, height: size)
    }
}

/// SF Symbol, inflated, in a colour.
struct PuffIcon: View {
    var symbol: String
    var color: Color
    var size: CGFloat = 30
    var body: some View {
        Puff(size: CGSize(width: size + 6, height: size + 6), depth: size / 34, shade: color.deep()) {
            Image(systemName: symbol).font(.system(size: size, weight: .black)).foregroundStyle(color)
        }
    }
}

/// The lime diamond back button from the reference.
struct PuffBack: View {
    var body: some View {
        ZStack {
            Puff(size: CGSize(width: 36, height: 36), depth: 0.9) {
                RoundedRectangle(cornerRadius: 7, style: .continuous).fill(DS.C.lime)
                    .frame(width: 25, height: 25).rotationEffect(.degrees(45))
            }
            Image(systemName: "arrow.left").font(.system(size: 15, weight: .black)).foregroundStyle(Color(hex: 0x0B2400))
        }
        .frame(width: 46, height: 46)
    }
}

/// The four-shape cluster (menu).
struct PuffCluster: View {
    var body: some View {
        Puff(size: CGSize(width: 36, height: 36), depth: 0.8) {
            ZStack {
                Image(systemName: "hexagon.fill").font(.system(size: 15, weight: .black)).foregroundStyle(DS.C.lime).offset(x: -9, y: -9)
                Circle().fill(Color(hex: 0xFF5BD8)).frame(width: 15, height: 15).offset(x: 9, y: -9)
                Circle().strokeBorder(Color(hex: 0xFF6A1A), lineWidth: 4.5).frame(width: 15, height: 15).offset(x: -9, y: 9)
                Circle().strokeBorder(DS.C.blue, lineWidth: 4.5).frame(width: 15, height: 15).offset(x: 9, y: 9)
            }
        }
        .frame(width: 46, height: 46)
    }
}

/// Chrome pixel wordmark.
struct LostLogo: View {
    var size: CGFloat = 30
    /// Clean chrome: white top → pink → hot pink, no grey in between.
    static let chrome = LinearGradient(stops: [
        Gradient.Stop(color: .white, location: 0),
        Gradient.Stop(color: Color(hex: 0xFFC2F0), location: 0.4),
        Gradient.Stop(color: Color(hex: 0xFF5BD8), location: 0.62),
        Gradient.Stop(color: Color(hex: 0xFF2FC0), location: 1),
    ], startPoint: .top, endPoint: .bottom)
    var body: some View {
        Text("LOST?").font(DS.px(size)).foregroundStyle(LostLogo.chrome)
            .shadow(color: Color(hex: 0xFF2FC0).opacity(0.45), radius: size * 0.25)
            .shadow(color: .black.opacity(0.6), radius: 1, y: size * 0.05)
    }
}

// MARK: - Cloud field (scalloped, gooey, inflated)

struct CloudBG: View {
    var color: Color = DS.C.cloud
    var body: some View {
        GeometryReader { geo in
            let pad: CGFloat = 26
            Canvas { ctx, _ in
                let w = geo.size.width, h = geo.size.height
                var c = ctx
                c.translateBy(x: pad, y: pad)
                let r = min(30, h * 0.3), sr = h * 0.42, inset = r + 10
                let d = min(1.6, max(1, h / 90))
                c.puff(depth: d * 1.4, specular: CGRect(x: w * 0.18, y: h * 0.08, width: w * 0.5, height: h * 0.32)) { lit in
                    lit.goo(color: color, blur: 9) { g in
                        let fill = GraphicsContext.Shading.color(.white)
                        g.fill(RoundedRectangle(cornerRadius: h * 0.3).path(in: CGRect(x: 8, y: r * 0.7, width: w - 16, height: h - r * 1.4)), with: fill)
                        g.fill(Circle().path(in: CGRect(x: 2, y: h / 2 - sr, width: sr * 2, height: sr * 2)), with: fill)
                        g.fill(Circle().path(in: CGRect(x: w - 2 - sr * 2, y: h / 2 - sr, width: sr * 2, height: sr * 2)), with: fill)
                        let n = max(2, Int(((w - 2 * inset) / (r * 1.75)).rounded()))
                        for i in 0...n {
                            let x = inset + (w - 2 * inset) * CGFloat(i) / CGFloat(n)
                            g.fill(Circle().path(in: CGRect(x: x - r, y: r * 0.95 - r, width: r * 2, height: r * 2)), with: fill)
                            g.fill(Circle().path(in: CGRect(x: x - r, y: h - r * 0.95 - r, width: r * 2, height: r * 2)), with: fill)
                        }
                    }
                }
            }
            .frame(width: geo.size.width + pad * 2, height: geo.size.height + pad * 2)
            .offset(x: -pad, y: -pad)
        }
        .allowsHitTesting(false)
    }
}

// MARK: - Buttons

/// Pink checker CTA — h56 r16. `lime` for the rally-point action.
struct CheckerCTA: ButtonStyle {
    var lime = false
    @Environment(\.isEnabled) private var enabled
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(DS.px(22)).textCase(.uppercase)
            .foregroundStyle(lime ? Color(hex: 0x0B2400) : Color(hex: 0x3D0030))
            .frame(maxWidth: .infinity).frame(height: DS.S.cta)
            .background(CheckerFill(lime: lime))
            .overlay(
                RoundedRectangle(cornerRadius: DS.R.md, style: .continuous)
                    .stroke(.white.opacity(0.55), lineWidth: 8).blur(radius: 7)
            )
            .clipShape(RoundedRectangle(cornerRadius: DS.R.md, style: .continuous))
            .shadow(color: (lime ? DS.C.lime : DS.C.pinkHot).opacity(0.35), radius: 16, y: 8)
            .saturation(enabled ? 1 : 0).opacity(enabled ? 1 : 0.45)
            .scaleEffect(configuration.isPressed ? 0.98 : 1)
            .animation(.spring(response: 0.25, dampingFraction: 0.7), value: configuration.isPressed)
    }
}

struct CheckerFill: View {
    var lime = false
    var body: some View {
        let a = lime ? Color(hex: 0x6EF21A) : DS.C.pinkHot
        let b = lime ? Color(hex: 0xB6FF7A) : DS.C.pinkSoft
        Canvas { ctx, size in
            let s: CGFloat = 11
            ctx.fill(Path(CGRect(origin: .zero, size: size)), with: .color(a))
            var y: CGFloat = -s, row = 0
            while y < size.height + s {
                var x: CGFloat = row % 2 == 0 ? -s : 0
                while x < size.width + s { ctx.fill(Path(CGRect(x: x, y: y, width: s, height: s)), with: .color(b)); x += s * 2 }
                y += s; row += 1
            }
        }
        .blur(radius: 2.2)
        .overlay(RadialGradient(colors: [.white.opacity(0.3), .clear], center: .top, startRadius: 0, endRadius: 140))
        .overlay(LinearGradient(colors: [.clear, Color(hex: 0x780050, alpha: lime ? 0.1 : 0.3)], startPoint: .center, endPoint: .bottom))
    }
}

/// Dark secondary — h56 r16.
struct SecondaryBtn: ButtonStyle {
    var danger = false
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(DS.px(16.5)).textCase(.uppercase)
            .foregroundStyle(danger ? DS.C.err : DS.C.t1)
            .frame(maxWidth: .infinity).frame(height: DS.S.cta)
            .background(DS.C.card2, in: RoundedRectangle(cornerRadius: DS.R.md, style: .continuous))
            .scaleEffect(configuration.isPressed ? 0.98 : 1)
            .animation(.spring(response: 0.25, dampingFraction: 0.7), value: configuration.isPressed)
    }
}

struct GhostBtn: ButtonStyle {
    var color: Color = DS.C.t2
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.font(DS.px(16.5)).textCase(.uppercase).foregroundStyle(color)
            .frame(maxWidth: .infinity).frame(height: 44).contentShape(Rectangle())
            .opacity(configuration.isPressed ? 0.6 : 1)
    }
}
