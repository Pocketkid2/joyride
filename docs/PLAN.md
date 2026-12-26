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
less: one draw call per car or person, blocks of the city built on worker threads.

**Own netcode, based on Open Fire's.** Transport, prediction and rewinding carried
over. Snapshots, relevance and vehicles are new. See [NETCODE.md](NETCODE.md).

**A city from a number.** 1.6 km square, bent streets, six kinds of district, a canal,
a harbour. Nothing to download, nothing to license, and every server can have its own.
The price is that no corner is made by hand. Step 3 is about that.

**A flat, bright look without textures.** It is quick to draw, one person can keep it
consistent, and it does not age.

**GDScript until it hurts.** 16 players take a quarter of a tick on a fast machine. If
measurements on slow servers ask for it, `CityPlan.push_out`, `CityPlan.ray` and
`CarMotor.step` move to C++ first: they are small, and have tests.

## What works (0.2)

- The city, streaming, day and night, rain, six cars, traffic with lights, crowds
- On foot: run, jump, climb, swim, three guns and fists. In cars: drive, ride along
- Police: they need a witness, chase, get out, arrest, and shoot from level three on
- Cargo runs, the tide's cargo, shops, money and weapons that are kept
- Playing alone, hosting, joining, chat, map, three graphics presets
- Keyboard and mouse, or a controller for everything, with rumble and aim help
- Downloads for Windows, Mac and Linux that update themselves, servers too, and a
  game that gets the version of the server it joins
- Bots that play the whole game, for tests

## What comes next

Each step is a version that can be played, and is done when its last line is true.

1. **0.2 On other people's machines.** Open Fire's release pipeline is in place. Left:
   the first release, frame times on old hardware, and Low made to fit; a server on a
   rented machine; the controller in real hands. Kick, ban and a password come from
   Open Fire before any server is open to strangers.
   *Done when ten people on three systems have played an evening together.*
2. **0.3 Driving that feels right.** Weight, drift and suspension by feel, damage one
   can see, motorbikes and a lorry, boats for the canal and the harbour, engine sounds
   by car.
   *Done when people drive around for no reason.*
3. **0.4 Places.** Rooms one can go into: chandlery, clinic, station, a bar, one's own
   flat and garage. A dozen landmarks made by hand and put into the generated city.
   *Done when players say where to meet without the map.*
4. **0.5 Work.** Jobs for one to four players: hijack, escort, burglary, getaway, races.
   A job is data, not code, so that players can write their own.
   *Done when somebody else has made a good one.*
5. **0.6 Together.** Crews with a colour and a shared purse, a server list, joining
   friends without opening a port (relay or hole punching), mute and report.
   *Done when strangers can play together without an admin online.*
6. **0.7 A story.** A few hours with characters, for one player or two together, in the
   same city and on the same rules.
7. **1.0** Clothes, radio with free music, languages, accessibility, stable saves.

## What it will not be

- As big or as detailed as a game with a thousand people behind it
- One world for thousands: a server is a city of up to 32. More needs a different
  design, and first of all more people who play
- Pay to win, or pay at all

## Risks

| | What we do about it |
|---|---|
| Too much at once | every step can be played, and later ones can be dropped |
| Generated streets get dull | landmarks and rooms in step 3, and more kinds of district |
| Old graphics hardware is untested | first item of 0.2; Low draws about 100 objects a frame |
| Cheats | the server decides everything; admins and server-side checks in 0.6 |
| Too close to the original | own names and art only, checked with every contribution |
| The name is taken | "Joyride" is a common word and other games have used it: search before the first public release |
