# LOST?

A concert friend-finder for iPhone. Venues jam the signal, so friends find each other over an offline Multipeer mesh: positions hop phone to phone, no internet needed.

## What's here

- `Lost/`: the SwiftUI app.
  - **Home:** a friend list, plus a map tab built on Apple Maps that switches between 3D and 2D.
  - **Map tab:** friends stand on the map as 3D tokens you can spin. A horizontal 3D strip at the bottom picks a friend: swipe it and the picked one sits big in the middle, while the strip smears with motion blur.
  - **Find:** a 3D arrow on a compass ring points to the friend, with close-range and gone-quiet modes.
- `prototypes/`: the HTML idea boards the app came from, including `find-3d.html` and `bump-ideas.html`. Fonts are inlined, so each file opens on its own.

## Run

Open `Lost.xcodeproj` in Xcode 26 and run on an iPhone simulator (iOS 26).

Launch arguments for demos:
- `-demo`: fake friends moving around a venue.
- `-screen map`: open on the map tab.
- `-find <id>`: open Find for one friend.

Apple Maps needs tiles. At a jammed venue only cached tiles show, so open the map before the gates. The strip, the arrow and the mesh work without internet.

Fonts: Departure Mono and Geist (SIL OFL, see `Lost/Fonts/LICENSE-OFL.txt`).
