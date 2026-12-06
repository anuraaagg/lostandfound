import Foundation
import MultipeerConnectivity
import CryptoKit

/// What phones say to each other. Everything is sealed with the group key.
struct Envelope: Codable {
    enum Kind: String, Codable { case table, flash, flashing, ping, hello }   // flash = "please flash", flashing = "I am flashing"
    var kind: Kind
    var id: String = UUID().uuidString.prefix(8).lowercased()
    var from: String                 // member id of the sender (this hop)
    var origin: String               // member id who started it
    var ttl: Int = Rules.maxHops
    var members: [Member]? = nil     // .table: everything the sender knows, incl. itself
    var group: GroupInfo? = nil      // newest group info (name, rally, meet time)
    var target: String? = nil        // .flash / .ping: who it's for
}

/// Phone-to-phone mesh over Bluetooth + peer-to-peer Wi-Fi. No internet, no server.
/// Only phones advertising the same group tag connect; payloads are ChaCha20-Poly1305 sealed.
final class MeshService: NSObject {
    static let serviceType = "lost-mesh"

    var onEnvelope: ((Envelope) -> Void)?
    var onPeers: ((Int) -> Void)?

    private var me: MCPeerID?
    private var session: MCSession?
    private var advertiser: MCNearbyServiceAdvertiser?
    private var browser: MCNearbyServiceBrowser?
    private var key: SymmetricKey?
    private var tag = ""
    private var seen = Set<String>()
    private let encoder: JSONEncoder = { let e = JSONEncoder(); e.dateEncodingStrategy = .secondsSince1970; return e }()
    private let decoder: JSONDecoder = { let d = JSONDecoder(); d.dateDecodingStrategy = .secondsSince1970; return d }()

    var running: Bool { session != nil }

    func start(memberId: String, group: GroupInfo) {
        stop()
        key = group.key; tag = group.tag
        let peer = MCPeerID(displayName: memberId)
        me = peer
        let s = MCSession(peer: peer, securityIdentity: nil, encryptionPreference: .required)
        s.delegate = self
        session = s
        let adv = MCNearbyServiceAdvertiser(peer: peer, discoveryInfo: ["g": tag], serviceType: Self.serviceType)
        adv.delegate = self; adv.startAdvertisingPeer(); advertiser = adv
        let br = MCNearbyServiceBrowser(peer: peer, serviceType: Self.serviceType)
        br.delegate = self; br.startBrowsingForPeers(); browser = br
    }

    func stop() {
        advertiser?.stopAdvertisingPeer(); browser?.stopBrowsingForPeers(); session?.disconnect()
        advertiser = nil; browser = nil; session = nil
        DispatchQueue.main.async { self.onPeers?(0) }
    }

    var connected: Int { session?.connectedPeers.count ?? 0 }

    func send(_ env: Envelope, reliable: Bool = false) {
        guard let s = session, !s.connectedPeers.isEmpty, let key, let json = try? encoder.encode(env),
              let box = try? ChaChaPoly.seal(json, using: key) else { return }
        seen.insert(env.id)
        try? s.send(box.combined, toPeers: s.connectedPeers, with: reliable ? .reliable : .unreliable)
    }

    private func receive(_ data: Data) {
        guard let key, let box = try? ChaChaPoly.SealedBox(combined: data),
              let json = try? ChaChaPoly.open(box, using: key),
              let env = try? decoder.decode(Envelope.self, from: json) else { return }   // other group / garbage
        guard !seen.contains(env.id) else { return }
        seen.insert(env.id)
        if seen.count > 4000 { seen.removeAll() }
        DispatchQueue.main.async { self.onEnvelope?(env) }
    }
}

extension MeshService: MCSessionDelegate {
    func session(_ session: MCSession, peer peerID: MCPeerID, didChange state: MCSessionState) {
        let n = session.connectedPeers.count
        DispatchQueue.main.async { self.onPeers?(n) }
    }
    func session(_ session: MCSession, didReceive data: Data, fromPeer peerID: MCPeerID) { receive(data) }
    func session(_ session: MCSession, didReceive stream: InputStream, withName streamName: String, fromPeer peerID: MCPeerID) {}
    func session(_ session: MCSession, didStartReceivingResourceWithName resourceName: String, fromPeer peerID: MCPeerID, with progress: Progress) {}
    func session(_ session: MCSession, didFinishReceivingResourceWithName resourceName: String, fromPeer peerID: MCPeerID, at localURL: URL?, withError error: Error?) {}
}

extension MeshService: MCNearbyServiceAdvertiserDelegate {
    func advertiser(_ advertiser: MCNearbyServiceAdvertiser, didReceiveInvitationFromPeer peerID: MCPeerID,
                    withContext context: Data?, invitationHandler: @escaping (Bool, MCSession?) -> Void) {
        // only accept invitations that carry our group tag
        let ok = context.flatMap { String(data: $0, encoding: .utf8) } == tag
        invitationHandler(ok && session != nil, session)
    }
}

extension MeshService: MCNearbyServiceBrowserDelegate {
    func browser(_ browser: MCNearbyServiceBrowser, foundPeer peerID: MCPeerID, withDiscoveryInfo info: [String: String]?) {
        guard let me, let session, info?["g"] == tag, !session.connectedPeers.contains(peerID) else { return }
        // one side invites, so two phones don't invite each other at once
        guard me.displayName < peerID.displayName else { return }
        browser.invitePeer(peerID, to: session, withContext: tag.data(using: .utf8), timeout: 15)
    }
    func browser(_ browser: MCNearbyServiceBrowser, lostPeer peerID: MCPeerID) {}
}
