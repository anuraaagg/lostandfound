import SwiftUI
import CoreImage.CIFilterBuiltins
import AVFoundation

// MARK: - Welcome

struct WelcomeView: View {
    @Environment(AppModel.self) private var m
    @State private var drift = false

    var body: some View {
        ScreenFrame {
            Spacer(minLength: 0)
            art
            Spacer(minLength: 0)
            LostLogo(size: 92)
            Eyebrow("find your people · lose yourself").padding(.top, DS.S.s16).padding(.bottom, DS.S.s32)
            VStack(spacing: -26) {
                Button { m.go(.join) } label: {
                    VStack(spacing: 6) { Eyebrow("got a code?"); Px("Join a group", 22) }
                        .frame(maxWidth: .infinity, minHeight: 104).background(CloudBG(color: DS.C.cloud))
                }
                .buttonStyle(PressScale(scale: 0.985))
                Button { m.go(.name(creating: true)) } label: {
                    VStack(spacing: 6) { Px("Create a group", 22, .black); Eyebrow("for tonight", color: Color(hex: 0x5A0F4C)) }
                        .frame(maxWidth: .infinity, minHeight: 116).background(CloudBG(color: DS.C.pink))
                }
                .buttonStyle(PressScale(scale: 0.985))
            }
            Button("Try a demo night") { m.startDemo(); m.reset(to: .home) }
                .buttonStyle(GhostBtn(color: DS.C.t3)).padding(.top, DS.S.s8)
        }
        .onAppear { drift = true }
    }

    private var art: some View {
        ZStack {
            Circle().strokeBorder(Color(hex: 0x262626), style: StrokeStyle(lineWidth: 1.5, dash: [3, 6])).frame(width: 172, height: 172).offset(x: -40, y: 20)
            Path { p in p.move(to: CGPoint(x: 205, y: 120)); p.addQuadCurve(to: CGPoint(x: 298, y: 46), control: CGPoint(x: 260, y: 70)) }
                .stroke(Color(hex: 0x444444), style: StrokeStyle(lineWidth: 2, lineCap: .round, dash: [2, 8]))
                .frame(width: 340, height: 300)
            Group {
                PuffBall(color: DS.palette[3], letter: "", size: 44).offset(x: -72, y: -10)
                PuffBall(color: DS.palette[4], letter: "", size: 40).offset(x: -10, y: -18)
                PuffBall(color: DS.palette[5], letter: "", size: 42).offset(x: -52, y: 50)
                PuffBall(color: DS.palette[0], letter: "", size: 46).offset(x: 0, y: 42)
            }
            VStack(spacing: 2) {
                Px("?", 22, DS.palette[6]).opacity(drift ? 1 : 0.3)
                PuffBall(color: DS.palette[6], letter: "", size: 34)
            }
            .offset(x: drift ? 122 : 114, y: drift ? -112 : -104)
            .animation(.easeInOut(duration: 4).repeatForever(autoreverses: true), value: drift)
        }
        .frame(width: 340, height: 300)
    }
}

// MARK: - Name

struct NameView: View {
    @Environment(AppModel.self) private var m
    let creating: Bool
    @State private var name = ""
    @FocusState private var focused: Bool

    var body: some View {
        ScreenFrame {
            Header { BackButton { m.back() } } middle: { EmptyView() } right: { EmptyView() }
            Px("Who are you\ntonight?", 33).multilineTextAlignment(.center).padding(.top, DS.S.s24)
            Button { m.nextColor(); Haptic.tap() } label: {
                PuffBall(color: m.color, letter: name.trimmingCharacters(in: .whitespaces).first.map(String.init) ?? "?", size: 120)
            }
            .buttonStyle(PressScale(scale: 0.94)).padding(.top, DS.S.s40).padding(.bottom, DS.S.s8)
            Eyebrow("tap to change colour")
            VStack(spacing: 6) {
                TextField("", text: $name, prompt: Text("NICKNAME").foregroundStyle(Color(hex: 0x6A6A6A)))
                    .font(DS.px(33)).multilineTextAlignment(.center).foregroundStyle(.white).tint(DS.C.lime)
                    .textInputAutocapitalization(.characters).autocorrectionDisabled().focused($focused)
                    .submitLabel(.go).onSubmit(done)
                    .onChange(of: name) { _, v in
                        var t = String(v.drop(while: { $0 == " " }).prefix(18)).uppercased()
                        if t != v { t = String(t.prefix(18)); name = t }
                    }
                Eyebrow("\(name.count)/18")
            }
            .frame(maxWidth: .infinity, minHeight: 112).background(CloudBG()).padding(.top, DS.S.s32)
            Spacer()
            Button("Let's go", action: done).buttonStyle(CheckerCTA())
                .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty).padding(.bottom, DS.S.s8)
        }
        .onAppear { name = m.me.name.uppercased(); DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { focused = true } }
    }

    private func done() {
        let n = name.trimmingCharacters(in: .whitespaces)
        guard !n.isEmpty else { return }
        m.setName(n.capitalized); focused = false
        if creating {
            if m.group == nil { m.createGroup() }
            m.go(.lobby)
        } else {
            m.startMesh()
            Haptic.success()
            m.sheet = .permission
        }
    }
}

// MARK: - Lobby

struct LobbyView: View {
    @Environment(AppModel.self) private var m
    @State private var groupName = ""
    static let rallyNames = ["Sound tent", "Water station", "Main bar", "Exit gate"]
    static let times = ["11 PM", "11:30 PM", "Midnight"]

    var body: some View {
        ScreenFrame {
            Header { BackButton { m.back() } } middle: { EmptyView() } right: { Eyebrow("ends \(endsText)") }
            ScrollView(showsIndicators: false) {
                VStack(spacing: 0) {
                    Eyebrow("your group").padding(.top, DS.S.s16)
                    TextField("", text: $groupName).font(DS.px(22)).multilineTextAlignment(.center).foregroundStyle(.white)
                        .textInputAutocapitalization(.characters).autocorrectionDisabled().tint(DS.C.lime).padding(.top, DS.S.s8)
                        .onSubmit { m.updateGroup { $0.name = groupName.capitalized } }
                    if let g = m.group {
                        ParticleQR(text: g.joinURL.absoluteString, size: 190).padding(.top, DS.S.s24)
                        HStack(spacing: 10) { Px("code", 16.5, Color(hex: 0x666666)); Px(GroupInfo.pretty(g.code), 16.5) }.padding(.top, DS.S.s16)
                        TicketChain {
                            HStack(spacing: 10) {
                                Button { UIPasteboard.general.url = g.joinURL; m.show("Invite link copied") } label: { Text("Copy link").ticketLabel(0) }
                                ShareLink(item: g.joinURL, message: Text("Join \(g.name) on LOST? · code \(GroupInfo.pretty(g.code))")) { Text("Share").ticketLabel(1) }
                            }
                        }
                        .buttonStyle(PressScale()).padding(.top, DS.S.s16)
                        Text("This QR is the whole group.\nScanning it works with no signal.")
                            .font(DS.sans(13)).foregroundStyle(DS.C.t2).multilineTextAlignment(.center).padding(.top, DS.S.s12)

                        RallyPicker().padding(.top, DS.S.s40)

                        Eyebrow("who's here · \(1 + m.others.count)").padding(.top, DS.S.s40)
                        HStack(spacing: DS.S.s16) {
                            member(m.me, you: true)
                            ForEach(m.sortedOthers) { member($0, you: false) }
                        }
                        .padding(.top, DS.S.s16)
                        if m.others.isEmpty {
                            Text("Friends appear here as they scan.\nPhones need to be within ~30 m.")
                                .font(DS.sans(13)).foregroundStyle(DS.C.t3).multilineTextAlignment(.center).padding(.top, DS.S.s12)
                        }
                    }
                }
                .padding(.bottom, DS.S.s40)
            }
            .mask(LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black, location: 0.04), .init(color: .black, location: 0.9), .init(color: .clear, location: 1)], startPoint: .top, endPoint: .bottom))
            Button("Start finding") {
                m.updateGroup { $0.name = groupName.isEmpty ? $0.name : groupName.capitalized }
                if m.canShare { m.startSharing(); m.reset(to: .home) } else { m.sheet = .permission }
            }
            .buttonStyle(CheckerCTA()).padding(.top, DS.S.s12).padding(.bottom, DS.S.s8)
        }
        .onAppear { groupName = (m.group?.name ?? "").uppercased(); m.loc.request() }
    }

    private var endsText: String { m.group.map { DateFormatter.localizedString(from: $0.endsAt, dateStyle: .none, timeStyle: .short) } ?? "" }

    private func member(_ p: Member, you: Bool) -> some View {
        VStack(spacing: 6) {
            PuffBall(color: m.colorOf(p), letter: p.initial, size: 48, off: !you && p.fix == nil)
            Eyebrow(you ? "you" : p.name, color: .white)
        }
        .transition(.scale.combined(with: .opacity))
    }
}

/// "If we get split, meet at …" + "at …". Pins the rally point where you're standing.
struct RallyPicker: View {
    @Environment(AppModel.self) private var m
    var body: some View {
        VStack(spacing: 0) {
            Eyebrow("if we get split, meet at")
            TicketChain {
                VStack(spacing: 10) {
                    ForEach(Array(LobbyView.rallyNames.enumerated()), id: \.offset) { i, n in
                        let on = m.group?.rally?.name == n
                        Button { m.pinRally(n); Haptic.tap() } label: {
                            Text(on ? "● \(n)" : n).ticketLabel(i, fill: on ? DS.C.lime : .white)
                        }
                    }
                }
            }
            .buttonStyle(PressScale()).padding(.top, DS.S.s16)
            Eyebrow("at").padding(.top, DS.S.s24)
            TicketChain {
                HStack(spacing: 10) {
                    ForEach(Array(LobbyView.times.enumerated()), id: \.offset) { i, t in
                        let on = m.group?.meetAt == t
                        Button { m.updateGroup { $0.meetAt = t }; Haptic.tap() } label: { Text(t).ticketLabel(i, fill: on ? DS.C.lime : .white) }
                    }
                }
            }
            .buttonStyle(PressScale()).padding(.top, DS.S.s12)
            Text(m.group?.rally == nil ? "Stand at the spot and tap its name — it pins where you are." : "Pinned where you stood. It's the plan when phones die.")
                .font(DS.sans(13)).foregroundStyle(DS.C.t2).multilineTextAlignment(.center).padding(.top, DS.S.s12)
        }
    }
}

/// A real, scannable QR: black modules on an inflated pink plate.
struct PuffyQR: View {
    let text: String
    var size: CGFloat = 190
    var plate = true

    var body: some View {
        let mods = Self.modules(text)
        let n = mods.count
        ZStack {
            if plate {
                Puff(size: CGSize(width: size, height: size), depth: 1.6) {
                    RoundedRectangle(cornerRadius: 28, style: .continuous).fill(DS.C.pink)
                }
            }
            Canvas { ctx, sz in
                guard n > 0 else { return }
                let q: CGFloat = 16, cell = (sz.width - q * 2) / CGFloat(n)
                ctx.goo(color: Color(hex: 0x14000F), blur: cell * 0.22) { g in
                    for y in 0..<n { for x in 0..<n where mods[y][x] {
                        g.fill(Path(CGRect(x: q + CGFloat(x) * cell, y: q + CGFloat(y) * cell, width: cell + 0.4, height: cell + 0.4)), with: .color(.black))
                    } }
                }
            }
            .frame(width: size, height: size)
        }
        .frame(width: size, height: size)
        .accessibilityLabel("Group QR code")
    }

    static func modules(_ text: String) -> [[Bool]] {
        let f = CIFilter.qrCodeGenerator()
        f.message = Data(text.utf8); f.correctionLevel = "M"
        guard let img = f.outputImage, let cg = CIContext().createCGImage(img, from: img.extent) else { return [] }
        let w = cg.width, h = cg.height
        var px = [UInt8](repeating: 0, count: w * h)
        guard let ctx = CGContext(data: &px, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w, space: CGColorSpaceCreateDeviceGray(), bitmapInfo: 0) else { return [] }
        ctx.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: h))
        return (0..<h).map { y in (0..<w).map { x in px[y * w + x] < 128 } }
    }
}

// MARK: - Join

struct JoinView: View {
    @Environment(AppModel.self) private var m
    @State private var code = ""
    @State private var found: GroupInfo?
    @State private var scanning = false

    var body: some View {
        ScreenFrame {
            Header { BackButton { m.back() } } middle: { EmptyView() } right: { EmptyView() }
            Px("Join your\npeople", 33).multilineTextAlignment(.center).padding(.top, DS.S.s24)
            TicketChain {
                Button { scanning = true } label: {
                    HStack(spacing: 8) { Image(systemName: "qrcode.viewfinder").font(.system(size: 18, weight: .bold)); Text("Scan their QR") }.ticketLabel(0)
                }
            }
            .buttonStyle(PressScale()).padding(.top, DS.S.s32)
            VStack(spacing: 6) {
                Eyebrow("or type the code")
                TextField("", text: $code, prompt: Text("K7Q-2MX").foregroundStyle(Color(hex: 0x555555)))
                    .font(DS.px(33)).multilineTextAlignment(.center).foregroundStyle(.white).tint(DS.C.lime)
                    .textInputAutocapitalization(.characters).autocorrectionDisabled()
                    .onChange(of: code) { _, v in
                        let raw = String(v.uppercased().filter { GroupInfo.alphabet.contains($0) }.prefix(6))
                        let pretty = raw.count > 3 ? "\(raw.prefix(3))-\(raw.dropFirst(3))" : raw
                        if pretty != v { code = pretty }
                        if raw.count == 6, found?.code != raw { found = GroupInfo.parse(raw) } else if raw.count < 6 { found = nil }
                    }
            }
            .frame(maxWidth: .infinity, minHeight: 112).background(CloudBG()).padding(.top, DS.S.s24)
            if let g = found {
                TicketChain {
                    VStack(spacing: 10) {
                        Text(g.creatorId.isEmpty ? "code \(GroupInfo.pretty(g.code))" : g.name).ticketLabel(0)
                        if let r = g.rally { Text("meet at \(r.name)\(g.meetAt.map { " · \($0)" } ?? "")").ticketLabel(1) }
                        Text("works with no signal").ticketLabel(2, fill: DS.C.lime)
                    }
                }
                .padding(.top, DS.S.s24).transition(.opacity)
            }
            Spacer()
            Button("Join") { if let g = found { m.join(g); m.go(.name(creating: false)) } }
                .buttonStyle(CheckerCTA()).disabled(found == nil).padding(.bottom, DS.S.s8)
        }
        .animation(.smooth, value: found)
        .fullScreenCover(isPresented: $scanning) {
            QRScanner { text in
                if let g = GroupInfo.parse(text) { found = g; code = GroupInfo.pretty(g.code); Haptic.success() }
                scanning = false
            } cancel: { scanning = false }
        }
    }
}

/// Camera QR reader. Works offline — it only reads the code.
struct QRScanner: View {
    var onCode: (String) -> Void
    var cancel: () -> Void
    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            CameraQR(onCode: onCode).ignoresSafeArea()
            VStack(spacing: DS.S.s24) {
                Spacer()
                RoundedRectangle(cornerRadius: 32, style: .continuous).strokeBorder(DS.C.pink, lineWidth: 3).frame(width: 250, height: 250)
                Px("point at their QR", 16.5)
                Spacer()
                Button("Cancel", action: cancel).buttonStyle(GhostBtn(color: .white)).padding(.bottom, DS.S.s24)
            }
        }
    }
}

struct CameraQR: UIViewRepresentable {
    var onCode: (String) -> Void
    func makeCoordinator() -> Coord { Coord(onCode: onCode) }
    func makeUIView(context: Context) -> PreviewView {
        let v = PreviewView()
        let s = context.coordinator.session
        guard let dev = AVCaptureDevice.default(for: .video), let input = try? AVCaptureDeviceInput(device: dev), s.canAddInput(input) else { return v }
        s.addInput(input)
        let out = AVCaptureMetadataOutput()
        if s.canAddOutput(out) { s.addOutput(out); out.setMetadataObjectsDelegate(context.coordinator, queue: .main); out.metadataObjectTypes = [.qr] }
        v.layer0.session = s; v.layer0.videoGravity = .resizeAspectFill
        DispatchQueue.global(qos: .userInitiated).async { s.startRunning() }
        return v
    }
    func updateUIView(_ uiView: PreviewView, context: Context) {}
    static func dismantleUIView(_ uiView: PreviewView, coordinator: Coord) { coordinator.session.stopRunning() }

    final class Coord: NSObject, AVCaptureMetadataOutputObjectsDelegate {
        let session = AVCaptureSession(); let onCode: (String) -> Void; var done = false
        init(onCode: @escaping (String) -> Void) { self.onCode = onCode }
        func metadataOutput(_ output: AVCaptureMetadataOutput, didOutput objs: [AVMetadataObject], from connection: AVCaptureConnection) {
            guard !done, let s = (objs.first as? AVMetadataMachineReadableCodeObject)?.stringValue else { return }
            done = true; onCode(s)
        }
    }
    final class PreviewView: UIView {
        override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }
        var layer0: AVCaptureVideoPreviewLayer { layer as! AVCaptureVideoPreviewLayer }
    }
}
