# LOST? — offline plan

Design for **no internet** as the normal case. Jammers and overloaded towers are standard at concerts. Internet is a bonus that syncs when it shows up.

## What still works when the network is gone

| Thing | Radio it uses | Survives a cellular jammer? |
|---|---|---|
| Your own location (GPS) | Satellite receive only | Usually yes. A wide-band jammer can hit it too |
| Compass / motion | None | Always |
| Bluetooth + peer-to-peer Wi-Fi between phones | 2.4 / 5 GHz | Yes, unless the jammer also blocks Wi-Fi bands |
| UWB precise finding (iPhone 11+, not SE) | 6.5–8 GHz | Almost always |
| Mobile data | Cellular | No, that's what gets jammed or overloaded |
| SMS | Cellular control channel | Sometimes, when data is dead |

So the app needs a version that works with **zero radio at all**. Each layer below adds to the one under it.

## The layers

**0 · Zero radio: the plan.** Settled in the lobby while everyone still has signal and is standing together.
- Rally point, plus a "meet at the rally point at 11:30 if lost" time.
- The venue map is stored on the phone.
- Everyone's last known spot, battery and time are cached.
- Your own GPS + compass point you to the rally point or someone's last spot. No network needed, so the arrow screen already works offline.

**1 · Phone-to-phone mesh (no internet).** Multipeer Connectivity, which uses Bluetooth and peer-to-peer Wi-Fi.
- Every phone in the group announces itself and connects to group members it can reach (a session holds up to 8 phones, which is enough for a friend group).
- Each phone keeps a table: `userId → {lat, lon, accuracy, heading, battery, time, hops}`.
- Every 5 s, or when you move 10 m, a phone sends its whole table. The receiver keeps the newest entry per person.
- That's gossip: Riya's spot reaches you through Kabir even if Riya is out of your range. Cap it at 3 hops, and drop anything older than 15 min.
- Packets are tiny (~60 bytes per person) and encrypted with the group key (CryptoKit).
- Range in a crowd is about 10–50 m per hop. It doesn't cover the whole field, but it does cover "they're nearby, which way?", which is the hard part.

**2 · Close range: UWB + flash.** Nearby Interaction, which gets its setup token over the mesh.
- Exact distance and direction within ~10 m, even in a crowd.
- The screen flash with your colour and blink pattern is the fallback for older phones.

**3 · Cell crumbs: SMS.** "I'm at Sound tent" in one tap. iOS opens Messages with the text filled in, and you press Send.

**4 · Internet: sync when it appears.** Queued updates are sent the moment any signal shows up. Any simple realtime store works (Supabase or Firebase). This is the **only** part that needs a backend, and it can come last.

## Joining with no internet
The lobby QR code carries everything: `groupId + 256-bit key + group name + rally point + meet time`. Scanning it is joining. Phones find each other over the mesh. No server, no account.

## What iOS limits (be honest in the UI)
- The mesh and UWB run **while LOST? is open**. iOS pauses them in the background. Copy: *"Keep LOST? open while you look."*
- Stretch goal: background Bluetooth LE with tiny location beacons. iOS allows this between our own app's phones, but it's slow (updates every tens of seconds). Good for "last known", not for live tracking.
- A **web** version can't do any of this on iPhone (no Web Bluetooth), so offline means the native SwiftUI app.

## UI changes this needs
- Replace "No signal" with where each spot came from:
  - `LIVE · NEARBY` — direct over the mesh
  - `VIA KABIR · 40S` — relayed
  - `LAST SEEN 6 MIN` — cached
  - `SYNCED` — server
- In the header: `MESH · 3 PHONES NEARBY` instead of the plain bars.
- Lobby step: set the rally point **and** a fallback time.
- Keep the existing freshness rules; just add the source to the label.

## Build order (each step can be tested on two phones)
1. **SwiftUI shell**: port the current HTML screens (lost/index.html).
2. **Real GPS + compass**: the arrow to the rally point works fully offline. Quick win.
3. **Multipeer gossip**: two or three phones swapping locations.
4. **Offline QR join**: the group key comes from the QR.
5. **UWB close finding** + flash fallback.
6. **Internet sync** (optional, small).
7. **Background BLE beacons** (stretch).

## How to test a jammer without a jammer
- **Airplane mode, then turn Bluetooth and Wi-Fi back on.** No internet, but the phones can still reach each other. That's exactly the concert case.
- Walk apart in a park to measure the real range per hop. Then try a crowded place such as a mall or market.
- Kill one phone mid-test and check that the others show it as DARK and go to the rally point.
