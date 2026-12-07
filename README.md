# LOST?

A concert friend-finder for iPhone. Venues jam the signal, so friends find each other over an offline Multipeer mesh: positions hop phone to phone, no internet needed.

<p align="center"><img src="media/lost-demo.gif" width="280" alt="LOST? demo: the join QR forms from particles, the friend strip swipes with motion blur, I'm here is lifted to send, a buzz pill grows into a live panel, and a dithered wave tells everyone you're at the rally point"></p>

<p align="center"><a href="media/lost-demo.mp4">Watch the 30-second demo (mp4)</a></p>

## What's in the app

- **Join:** the group QR forms out of your colour, snaps into the grid, and falls away when a friend scans it ("Ira's in"). Drag through it and the dots push aside, then settle back.
- **Map:** Apple Maps with a 2D/3D switch. Friends stand on it as 3D tokens. A 3D strip at the bottom picks a friend: swipe it and the picked one sits big in the middle, while the others smear with motion blur.
- **I'm here:** lifted, not tapped, so a crowd can't send it by accident. A pink glow rises as you lift; past the line the pill flies off and a light runs round the screen's rim.
- **Find:** a 3D arrow on a compass ring points to the friend, with close-range and gone-quiet modes.
- **Buzz:** the pill grows into a live panel. Each buzz spikes the wave, a timer runs, and the stop button buds off like a droplet. It stops by itself after 8.
- **Rally point:** "Tell everyone" sends a dithered wave up over the card. The card changes underneath it to who's heading there.

Everything has VoiceOver labels and actions. Reduce Motion skips the flourishes, and Dynamic Type works up to the first accessibility size.

## Run it

Open `Lost.xcodeproj` in Xcode 26 and run on an iPhone simulator (iOS 26). Two real phones near each other form the mesh. The simulator gets the demo.

Launch arguments (Edit Scheme → Run → Arguments):

| Argument | What it does |
| --- | --- |
| `-demo` | Fake friends moving around a venue |
| `-screen map` / `lobby` / `join` / `name` / `welcome` | Open on that screen |
| `-find <id>` | Open Find for one friend (`riya`, `kabir`, `meher`, `dev`, `zoya`, `rally`) |
| `-demoJoin <name>` | In the lobby, a friend joins 4.5 s in |
| `-atRally` | With `-demo`: put you at the rally point |
| `-radioOff` | With `-demo`: no one in range |
| `-host <name>` / `-guest <name> <link>` | Two-simulator mesh test |

Apple Maps needs tiles. At a jammed venue only cached tiles show, so open the map before the gates. The strip, the arrow and the mesh all work without internet.

## Layout

- `Lost/Services`: the mesh (Multipeer gossip, newest record wins), location and the app model.
- `Lost/Screens`: Onboarding, Home (list and map), Find, sheets.
- `Lost/Design`: tokens, the puffy materials, SceneKit objects (`Objects3D.swift`), and the motion pieces (`LiftToSend.swift`, `Moments.swift`).
- `prototypes/`: the HTML idea boards the app came from. Fonts are inlined, so each file opens on its own. `marked-ideas.html` has the six interaction studies, with credits to the references they started from.

## Licence

Code: MIT, see `LICENSE`. Fonts: Departure Mono and Geist, SIL OFL, see `Lost/Fonts/LICENSE-OFL.txt`.
