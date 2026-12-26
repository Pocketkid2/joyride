# Plan

## What this is

The part of the big open-world crime games that friends come back for: a living city,
any car for the taking, police that react, money to make, and other people in the
way. Free, open, on every desktop system, and meant to run on a ten-year-old laptop.

It is not a copy. Names, city, story, looks and sounds are our own, and stay so.

## Decisions

**Godot, with the Compatibility renderer.** It exports to all three systems, runs on
OpenGL 3.3 hardware, and is what Open Fire was made with. What an open world usually
asks of an engine (streaming, crowds, thousands of objects) is solved here by doing
less: one draw call per car or person, squares of the island built on worker threads,
each in three levels of detail.

**Own netcode, based on Open Fire's.** Transport, prediction and rewinding carried
over. Snapshots, relevance and vehicles are new. See [NETCODE.md](NETCODE.md).

**One island, planned by hand and filled in by rules.** 10 by 10 km. The coast, the
highway, the avenues, the hills, the districts and the towns are drawn by hand in
`tools/world/`. Streets follow a pattern for each district (grids downtown, loops and
dead ends in the suburbs, lanes along the slopes in the hills), and houses go along
them. `tools/world.sh` works all that out in a minute and writes it to `world/`, 4 MB.
Before 0.3 the city came from a number when the game started. That was half a megabyte
and different on every server, but too slow and too much alike at this size.

**Roads are level across.** They climb and fall as they like, but lean to a side only as
the banking of a bend, and a crossing is flat to within 2 %. Tests measure it.

**The mountains are always in sight.** Fog begins at 1 km on Low, 1.6 on Medium and 2.6
on High. Near by, houses have porches, gutters and window frames; further off they are
simpler and drawn by the square; at the horizon the land is a picture with the larger
buildings and the woods on it.

**A flat, bright look without textures.** It is quick to draw, one person can keep it
consistent, and it does not age.

**GDScript until it hurts.** 16 players take under half a tick on a fast machine. If
measurements on slow servers ask for it, `Island.push_out`, `Island.look` and
`CarMotor.step` move to C++ first: they are small, and have tests.

## What works (0.3)

- The island: a city, seven towns, farms, forest and mountains; 500 km of roads
- Day and night, rain, 16 models of car, traffic with lights, crowds
- On foot: run, jump, climb, swim, three guns and fists. In cars: drive, ride along
- Cars that are moved by their four tyres: springs, weight and how high it sits by model,
  leaning, drifting, tipping over and rolling back (`shared/sim/car_motor.gd`; the
  numbers of each model are in `car_db.gd`)
- Police: they need a witness, chase, get out, arrest, and shoot from level three on
- Cargo runs, the tide's cargo, shops, money and weapons that are kept
- Playing alone, hosting, joining, chat, a map that shows the way, three graphics
  presets, a stats bar
- Keyboard and mouse, or a controller for everything, with rumble and aim help
- Downloads for Windows, Mac and Linux that update themselves, servers too, and a
  game that gets the version of the server it joins
- Bots that play the whole game, for tests

## What comes next

Each step is a version that can be played, and is done when its last line is true.

1. **0.3 On other people's machines.** The island is there. Left: frame times on old
   hardware, and Low made to fit; a server on a rented machine; the controller in real
   hands. Kick, ban and a password come from Open Fire before any server is open to
   strangers.
   *Done when ten people on three systems have played an evening together.*
2. **0.4 Driving that feels right.** The model is there; now its numbers by feel, with
   people at the wheel. Damage one can see, tyre marks, motorbikes and a lorry, boats for
   the harbour and the coast, engine sounds by car.
   *Done when people drive around for no reason.*
3. **0.5 Places.** Rooms one can go into: chandlery, clinic, station, a bar, one's own
   flat and garage. A dozen landmarks made by hand.
   *Done when players say where to meet without the map.*
4. **0.6 Work.** Jobs for one to four players: hijack, escort, burglary, getaway, races.
   A job is data, not code, so that players can write their own.
   *Done when somebody else has made a good one.*
5. **0.7 Together.** Crews with a colour and a shared purse, a server list, joining
   friends without opening a port (relay or hole punching), mute and report.
   *Done when strangers can play together without an admin online.*
6. **0.8 A story.** A few hours with characters, for one player or two together, in the
   same place and on the same rules.
7. **1.0** Clothes, radio with free music, languages, accessibility, stable saves.

## What it will not be

- As big or as detailed as a game with a thousand people behind it
- One world for thousands: a server is an island for up to 32. More needs a different
  design, and first of all more people who play
- Pay to win, or pay at all

## Risks

| | What we do about it |
|---|---|
| Too much at once | every step can be played, and later ones can be dropped |
| Generated streets get dull | landmarks and rooms in step 3 |
| Old graphics hardware is untested | first step; Low draws about 400 objects and a million triangles a frame, in 170 MB |
| Cheats | the server decides everything; admins and server-side checks in 0.7 |
| Too close to the original | own names and art only, checked with every contribution |
| The name is taken | "Joyride" is a common word and other games have used it: search before the first public release |
