# Plan

## What this is

The part of the big open-world action games that friends come back for: a living city,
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
them. `tools/world.sh` works all that out in eight minutes and writes it to `world/`, 6 MB.
Before 0.3 the city came from a number when the game started. That was half a megabyte
and different on every server, but too slow and too much alike at this size.

**The city is flat.** Its streets lie on one plain, so blocks meet at the same height,
and only the highway goes above them, on pillars. The hills begin behind it, and there the
streets go up and down. Until 0.3 the whole city lay on the slopes, which looked like
nobody had planned it.

**Roads are level across.** They climb and fall as they like, but lean to a side only as
the banking of a bend, and a crossing is flat to within 2 %. Tests measure it.

**The land looks like the coast of California.** Ridges with canyons between them
(`tools/world/rivers.gd` lets water find its way down), oaks where it is damp, dark brush on
the shady side, sage on the sunny one, and everywhere brown, dry grass of nearly one
colour: the green comes from what grows on it, and from lawns somebody waters. What grows by itself is worked
out where one is, square by square (`BrushKit`), and never sent or stored. Hedges stand only
round the gardens of the better neighborhoods.

**Houses are dug in.** The land is a grid of 16 m, too coarse for a garden, so every square
somebody builds in gets one of 4 m on top (`Island.fine_h`). Where the ground is gentle it
is cut level for the house, close to its lower edge. Where it is steep only
the uphill side is cut away, and the downhill side stands on a foundation. The front yard
goes evenly from the door to the street, so nobody climbs a foundation to come home. Where
that cannot be done, nobody builds (`_bed` and `_dig` in `tools/world/build.gd`).

**Freeway exits are built like real ones.** A ramp begins as one more lane beside the
others, runs along with them behind short dashes, and parts from them at a painted triangle,
the gore, with a cushion and a sign at its tip (`shared/world/gore.gd`; the measures follow
the American manual for road markings). In the city, where land is dear, one ramp of each
pair goes round in a loop to the far side of the crossing, and houses stand where the other
kind of ramp would have been.

**Nothing floats and nothing is cut off.** Every home has a way to its street, worked out
by the same code for the walls one bumps into and for what is drawn (`FrontWalk`): a path,
steps, a flight along the front, or a driveway. Railings, highway walls and hedges run along
with the road or the ground. Where a road is cut into a hillside, a wall of brick, block or
stone holds the earth back here and there. Tests walk to the doors and measure the railings.

**Rivers begin as a trickle.** Water finds its own way down the hills, round the towns and
across as few roads as it can (`tools/world/streams.gd`). Two that meet go on as one, and how wide a river is follows from how much
land sends its rain there. Its water never runs uphill, its bed is cut into the land (`beds.gd`), and a road
that crosses it is lifted so far that there is room below: a bridge over a river, a pipe below
the road for a brook. Houses and fields keep away from it. None is deeper than 0.75 m, so one can wade through all of
them, and nothing that drives or walks by itself needs to know where they are.

**The edge of the sea is a line, not a row of squares.** On the grid of 16 m a shore looked like
stairs from the air. Now it is a smooth curve first (`tools/world/shoreline.gd`), the land falls toward it evenly, and
all squares along it have the grid of 4 m that gardens have. Every place knows how far
it is from that curve (`Island.coast_at`), and wet sand, foam and shallow water follow from it.

**A public beach is a place, not decoration.** `tools/world/beaches.gd` looks for the widest sand that has a
street behind it and puts the lot, the restrooms, the towers and the nets there; `tools/world/sands.gd` lays out
towels, umbrellas and chairs in groups, as people do. All of that is in the island. The people are
not: the server brings them when a player comes near (`server/bathers.gd`). Most of them never
move, so they cost nothing once they have been sent. When something frightens them they
become part of the crowd. What lies on the sand is only drawn (`client/beach_view.gd`), and a car sends it flying.

**Water ends in a beach or at a wall.** The sea and the lakes have beaches. Where water comes
into the land between houses it has a wall of stone, 3 to 5 m high, with a walk along the
top, ladders, stairs and floating docks (`tools/world/quays.gd` draws the line of the wall,
`shores.gd` puts everything along it). Streets that come to the open sea end at a pier or
a marina, and none ends in the water any more. Where a boat can lie is part of the island
(`Island.berths`), and so is every ladder.

**Boats are cars that swim.** They use the same state, the same messages and the same seats,
and only their way of moving is another one (`BoatMotor`): the water carries them at four
points, the propeller pushes at the stern, and the keel keeps them from sliding. Their
measures, from the length to the height of the sides, are those of real boats. How they rock
at the dock is only drawn, so a boat nobody uses costs nothing.

**Planes are cars that fly.** Here too only the way of moving is another one (`AirMotor`). A
plane has lift by its angle to the air and the square of its speed, a stall, drag, thrust that
gets less with speed, and wheels on springs. What the stick asks for is not a position of the
rudders but how hard to turn, and what is left alone is held: level flight, or a turn, as far
as the speed allows. A helicopter holds its height and slows to a hover. The numbers of all
ten (`air_db.gd`) are those of real ones: span, length, speed at which they stall, distance
they need to take off. Only the top speeds of the jets are half of what they should be, or the
island would be crossed in 40 seconds. Beyond the coast the wind turns everybody round.
There is no lid on the sky: with height the air gets thinner, the engine weaker and the climb
slower, until each model hangs at the ceiling the real one has.

**The sea is one large sheet, and the land is cut off at it.** Seen from high up, a depth buffer
can no longer tell the sea from the sea floor a few feet below, and the two flicker through
each other. So no land is drawn under the water line, the sheet lies a hair further away than
it is, and the higher the camera, the further from it the picture begins. The ripples are a
picture of waves in three sizes, which blurs with distance as a picture does; waves worked out
for every dot shimmer.

**Lamplight far away is baked.** Near by, streets are lit by their lamps. Further off the
light of all lamps is a layer in the picture of the island (`island_picture.bin`), with the
same colour and strength, so a street does not go dark because one flies away from it. Freeways
have lamps in town and none in the country.

**A way for everything that moves.** Cars get the shortest way by road, planes a straight
line, and boats a way over the water (`SeaWay`): the bake leaves a list of all squares of the sea with
how much room there is (`tools/world/waters.gd`), and a search over it runs beside the game, not in it.

**The airport is made of the same squares as the city.** `tools/world/airfields.gd` levels the
land, lays runways, taxiways and aprons, joins them to the freeway and the avenue, and says
where planes stand (`Island.stands`). Nothing tall is built where planes come down.

**The mountains are always in sight.** Fog begins at 1 km on Low, 1.6 on Medium and 2.6
on High, and moves away with the height of a plane. Near by, houses have porches, gutters and window frames; further off they are
simpler and drawn by the square; at the horizon the land is a picture with the larger
buildings and the woods on it.

**What nobody sees is not drawn, and what is far away only once.** Houses that are solid
hide what stands behind them (`HouseKit` gives each a box a little smaller than itself).
This renderer draws everything a second time that a sun with shadows shines on, so what
is further off than the shadows reach has a sun of its own without them (`WorldView`).
Downtown on High that more than halved the time for a picture, elsewhere it took off a
third. Godot sorts what hides others anew whenever a square comes or goes, which has to
wait until none is being built: both at once made the game stutter.

**What stands still is left alone.** Parked cars are neither packed nor moved nor worked
out again until something happens to them, on the server as on the client.

**Headlights are not lamps of the engine.** The shaders work out the beams themselves
(`beams.gdshaderinc`), so they fall on roads, houses, cars and people alike and cost the
same however much stands there: 5, 10 or 16 beams, by the setting. Which cars get one is
decided by how much of the picture their light covers (`car_lights.gd`), not by how near
they are, so a car behind you or around the corner still lights the wall you look at. The
others get a bright patch on the ground that looks the same from afar, and going from one
to the other is a slow fade. What stands in the way of a beam is worked out beside the game
(`light_walls.gd`), so houses stop the light.

**The corners of a crossing are worked out once.** `Streets.corners_of` says where the
curbs of two roads meet, and asphalt, concrete, sidewalks, crosswalks and stop lines all
take their ends from there, so they line up. A road stays of one kind until the next
crossing (`one_kind` in `tools/world/net.gd`), so nothing changes in a bend. Barriers are
planned for the whole island at once when the map is built (`tools/world/rails.gd`): where a
ramp leaves a freeway, the two run into each other. The tests look at every barrier and at a
part of the crossings, exits and trees.

**Trees are photographed ones, made small.** The models from Poly Haven have up to millions of
triangles each. `tools/models/plants.gd` keeps the trunk and the big limbs, with 100 to 450
triangles, and puts pictures of real sprays of leaves on 50 to 170 cards where the leaves were
thickest. All pictures of all kinds are on one array of textures of 10 MB, so trees share one
material and one call for each kind. Their shadow is thrown by scraps without a picture that nobody
sees (`PlantKit.shade`): looking up the holes of every leaf for it had cost a third of everything
trees cost. Beyond 130 m a tree is two crossed cards with a picture of itself, and on the horizon
eight triangles. In all that costs what the simple trees cost that were there before. Those stay for
old graphics cards (`TreeKit`), and Low uses them.

**Cars are drawn from numbers.** `tools/models/car_list.gd` has one entry for each of the twenty:
how the nose, the roof, the sides and the glass run, where wheels, doors, lamps and seats are, all
in meters. `car_body.gd` makes one solid out of that, which for every place in space says how far
it is from the skin. `sculpt.gd` lays one net of triangles over it, so the skin has no gaps and its
normals are exact: reflections run smoothly over every edge. Then it cuts everything out of this
skin that belongs to it, the wheel arches, windows, doors, lamps and grilles, with walls where the
metal has an edge, and only then `shrink.gd` takes away the triangles nobody would miss. So nothing can be
missing, and nothing overlaps. `cars.gd` makes four of each: 14,000 to 20,000 triangles up to 22 m, 3,000 to 4,000 up to 60 m,
a hull of 250 with pictures of the car on it beyond that, and one of 100 for the cars that are
parked in the distance, of which many go into one mesh. Every car is one mesh and one call.
What shines is not looked up in a picture of the surroundings: `mirror.gdshaderinc` works out
what of the sky and the ground a place on the paint shows. The tool measures as well
where the seats, the steering wheel, the windows and the doors are (`CarShapes`), and everything
that has to know asks there (`CarShape`): who sits how, where one gets in, what a bullet goes
through. A new model needs one entry in the list, and after that `tools/lean_table.gd`.

Its `lid` says what opens at the back: the lid of a trunk, a tailgate, a door, two of them, or one that
rolls up. That is cut out of the skin like the doors, gets a back of its own and a trunk behind
it with walls that follow the skin. In the finished mesh every corner that moves with it knows the
line it turns about, and `lid.gdshaderinc` does the rest with one number for each car. Only the model for close up
has a trunk to look into, so a car whose lid is open always uses that one (`Remote._draw_car`).

**Homes are hollow houses.** Ten thousand houses are boxes. `tools/world/homes.gd` takes some hundreds
of them, divides them into rooms (`tools/world/floor_plan.gd`: living room and kitchen below, stairs, a
hall, bedrooms and a bath), puts furniture where none of it is before a window or a door, and then walks
through every one of them as a player would, from the porch to the bed, and drives a car into the
garage. What does not work is left out. `world/homes.bin` has the 360 that are left. In the game the
island gets their walls and furniture in place of the solid box (`Island._shell`), and the house is drawn
with holes for its doors and, close up, with its rooms (`HouseKit.hollow`, `HomeKit`). The ground is cut out below them
(`TileBuilder._cellars`). The doors are boxes that go a kilometre down while they are open
(`Homes.open`), on the server and on every client, so nobody is ever held up by a door one sees open.
Whose a home is, who may come in and what is for sale only the server knows (`server/estate.gd`).

**Sidewalks know their street.** `Streets.walk_of` lays out both sides of every street once:
slabs square to the curb, as long as they are wide, that come out even at the corners, lie like
a fan in bends and go round where a street ends. Where houses have gardens the half at the curb
is grass, with a gap at every driveway. `tools/world/street_trees.gd` goes over the finished map
and moves street trees out of the way of driveways, doors and lamps, and each has an opening in
the pavement with earth in it.

**Nothing comes up through a road.** Street lamps and traffic lights are placed by rule along
their own street, which knows nothing of a freeway above it. `Island.post_blocked` says whether a
post of a certain height, with its arm, would touch a road or a bridge over it or stand on
another one. Such a lamp moves along its street or is left out, a traffic light moves outward,
and a test goes over every one of them on the island. `tools/world/hangars.gd` does the same for
the hangars of the small airfields.

**Stores have parking lots.** Strip malls, big stores and motels outside the city center stand
behind asphalt with marked bays, a walk along the shop fronts and ways in from the street. None
of that is in the map file: `CarPark` works it out from the building and its street when the
island is read, and the ground, the sidewalk, the plants, the map and the parked cars all go by it.

The ground is built in cells of 4 m, and there are three ways to cut one: in one go, metre by
metre, or exactly along the kerbs of a corner. Each side of a cell has one profile that both
its neighbours go by (`TileBuilder._rim`), and where an exact cut does not fit it, the cell puts a
small wall there (`_close_sides`). Otherwise one looks through the ground at such places.

**People are one mesh each, bent by their shader.** It is told where hands and feet are to
be and finds out how elbows and knees bend for that (`person.gdshader`). Walking and
running it works out by itself from how far they have come, so a foot on the ground stays
where it is. They are two movements, not one done faster: who walks is upright and lets
the arms hang, who runs leans forward and works with bent ones, and nobody stays in between
(`Remote._walk` says which it is). For everything else (punches, jumps, the way through a car door to the seat)
`BodyMoves` names the places. A crowd costs little more than people who only slide along.

**People are put together from parts of real models.** The Microsoft Rocketbox library has a
hundred people with the same bones. `tools/models/people.gd` takes 50 of them apart: twenty kinds
of tops, five of pants, shoes, twenty faces, a beard, ten haircuts and some of the hats; the other hats are made
in `tools/models/hats.gd`. All are brought to one height
and one pose, with joints where `person.gdshader` has them, so every movement the game had before
goes on working. The colours are taken out of the pictures and put on again by the shader, so
anything can be worn in any colour, and one mesh does for everybody of the same cut. `BodyKit` puts
somebody together when first seen: pants are cut off along the hem of what is worn over them, and hair
is pressed flat under a hat. Close by that is about 5,200 triangles, further off 1,400. Those who sit in the
cars of the traffic are the same people, bent once and for all.

**Everybody has a build of their own, from MakeHuman's numbers.** Our people stay as they are, and
move by as much as MakeHuman's body does when it gets heavier, stronger or a longer nose
(`tools/models/shapes.gd`). Each corner of ours is laid on that body once, as it is measured out, and
keeps sixteen small steps: thin, heavy, slack, strong, hips, shoulders and ten for the face. What
somebody has of each is one number of fourteen times four bits (`Outfit.AXIS`), which passers-by get from
their own number and players from their sliders. `BodyKit` adds it up when it puts somebody together, so it
costs nothing when drawn. Clothes, hair and hats go along, and the hands hang further out the wider the hips are.

**A head and a neck end in the same row of corners.** All heads and all necks are cut along one slanted line
below the jaw and below the hair, and both are sewn to the same 24 corners there, with the same skin and the same
light (`tools/models/neck.gd`). So no seam is seen, whatever somebody wears.

**Dressed for where they live.** `Outfit.PEOPLE` says of each kind of people where one meets them: in the city,
in the suburbs, in the country, or where people work with their hands. `Island.folk_at` says what a place is, and
crowd, traffic and fares ask for somebody from there.

**A face stays the same whatever hair is on it.** All men of that library have the same mesh for a
face and the same place on the picture for each corner of it, and so have all women. So everybody
gets the bald head all of their sex have, with one skin for ears, scalp and neck that is the middle of
two dozen people's; a face is its own picture on top of that, sharp enough to stand in front of, with a
small map of how far each corner is from the common head; and a haircut is a third picture that says
how much of each place is hair. Where a cut comes from a man and a woman wears it, her bald head
is pushed out as far as that hair is, so there is never one surface over another. Strands and curls that
stand off are a second mesh, half transparent (`wisps.gdshader`), and only there from close by.

**They walk as real people do.** The library comes with recordings of movements. `tools/models/moves.gd`
makes nine of them for men and nine for women into one picture of 75 kB: along it goes a stride, and each line says
where a foot, a wrist or the hips are in it. The shader looks there, so knees and elbows follow as before and a crowd
still costs nearly nothing. Everybody has one of four ways to walk, longer strides come with more speed, and a
foot stays where it is on the ground. What the game must know outside of the shader is worked out in
`client/recorded.gd`, such as how somebody falls who was running.

**Whoever falls, falls by themselves.** The server only says who was hit, from where and how
hard. Each client drops the body with a small ragdoll of its own (`client/ragdoll.gd`:
points held together by rods, no engine physics), so what one sees may differ a little from
what the others see, and costs nobody any data.

**What somebody wears is one number.** Passers-by get their looks from the number they have
anyway. Who buys clothes or a haircut gets a second one that packs all of it into 51 bits, and a build is a third of 56 bits
(`shared/sim/outfit.gd`), and any number is something one can wear.

**A bright look, with pictures only where they pay.** Houses, roads and the ground are worked out
by shaders without any textures, which is quick to draw. Trees, vehicles and people are what one
looks at from close by, so they have pictures, and all of a kind share theirs.

**Whatever there is to do is an offer, and whoever takes it is on a job.** An `Offer` says
what it is called, where it begins, with what kind of vehicle and what it pays; it is all a
client needs to put it on the map and on the page. A `Job` is the thing itself, runs on the
server alone and tells each player their `JobTask`: a line of text, a clock, a count, and where
to go next. The client draws any task without knowing which job it belongs to, so a new one
is a file in `server/jobs/` and nothing else. Courses are lists of corners by hand, and the way
between them comes from the roads; `test_every_race_can_be_driven` goes along each.

**A desk is a menu the server writes.** Garages, marinas, airfields and police stations all send
the same thing: a title and rows with a price (`DeskMenu`). The client shows it without knowing
what it is for and sends back the number of the row. `Desks` finds out from the island where they
all are, on both sides, so nothing about them goes over the wire. What takes a few seconds (picking,
cutting, filling a bag) is a `Works` with a bar, which ends when one walks off.

**GDScript until it hurts.** 16 players, the most a server takes, need about a third of a
tick on a fast machine. If measurements on slow servers ask for it, `Island.push_out`,
`Island.look` and `CarMotor.step` move to C++ first: they are small, and have tests.

## What works (0.40.0)

- The island: a city, seven towns, farms, forest and mountains; 500 km of roads; 38 rivers and brooks,
  49 km of them, that one can wade and drive through
- Seven public beaches with parking, restrooms, lifeguards, volleyball, umbrellas and towels, and people who
  sunbathe, swim and play there by day
- Playgrounds and trees in the greens of the suburbs, bushes everywhere by what the land is
- Parking lots in front of 225 strip malls, big stores and motels, with cars in marked bays
- Day and night, rain, 20 models of car, traffic with headlights, crowds
- Gun stores, diners, burger bars, gas stations, clothing stores and hair salons one can go
  into, about seventy of them, most of the places to eat on the sidewalks of the city, with a
  clerk behind every counter whom one has to walk up to. Two of a kind keep their distance
  (`APART` in `tools/world/build.gd`), so the map stays readable
- Glass in their windows and in those of the cars: any bullet, a fist or a crash breaks it
- On foot: walk, run, sneak, jump, climb, swim, twelve weapons of eight kinds on a wheel, loaded by hand.
  In cars: drive, ride along in any seat, get in and out by the door one stands at, and pull
  out whoever sits there
- Shooting out of cars, through the window that is in the way: with one hand at the wheel, with
  any weapon from the other seats (`shared/sim/car_aim.gd`). How far somebody has to lean out for
  that without going through door or roof is worked out for every car by `tools/lean_table.gd`
- Moving cars knock people over or kill them, and bodies fall as they were hit
- Traffic that never drives through anything: whoever wants to cross a road claims the way across
  first and brakes for whoever is about to be in their way, and two cars that meet all the same
  become ordinary cars and crash (`server/traffic.gd`)
- Gas: 40 tanks and mileages (`shared/sim/fuel.gd`), worked out by client and server alike with
  every command of whoever drives. Pumps fill cars (`server/refuel.gd`), marinas and airfields the rest.
  The price follows from the place and the day alone, so the signs over the stations need nothing
  from the server (`client/price_signs.gd`)
- A crash hurts the people in the cars by how hard it is and from where. They stay in their
  seats until the car stands, dead or alive, or fly out through the windshield
  (`server/crash.gd`)
- Cars that are moved by their four tires: springs, weight and how high it sits by model,
  leaning, drifting, tipping over and rolling back, and tilting in the air
  (`shared/sim/car_motor.gd`; the
  numbers of each model are in `car_db.gd`)
- The way aboard a boat and off it, from the dock, a beach or the water, is a row of places for
  each boat and seat (`shared/sim/boarding.gd`): over the edge with one foot first, pulled up by
  both hands, up a ladder or stairs, through a door. The server takes from it how long one is
  busy, `client/body_moves.gd` what it looks like
- One bullet of a player to the head kills, except for soldiers in helmets (`_ray_head` in
  `server/game_server.gd`); a head is as large as it looks, and sits lower in a car
- Nobody on foot walks through what is parked: walkers, officers, soldiers and the people of a
  job all go round it (`server/way_round.gd`)
- Nine kinds of boats at docks, piers and marinas: take one, drive it with up to four
  aboard, run it on a beach, sink it
- Eight kinds of planes and four of helicopters, at an airport, on four strips in the north,
  at the marinas and at the military base: fly them with up to four aboard, land them, or do not
- Falls hurt by how fast one lands (`FootMotor.harm_of`). One can jump out of anything that
  flies, steer the fall and come down on a parachute. What nobody flies any more veers off,
  crashes, blows up and is gone (`Crash.pedals`)
- Police: they need a witness, chase, get out, arrest, and shoot from three stars of four on
- A military base in the hills, with a fence, towers, a runway, jeeps, trucks, helicopters and jets
  (`shared/world/fort.gd`, built into the island by `tools/world/base.gd`). Nineteen soldiers
  in vests and helmets guard it, and ten more come out of the barracks. What one of them sees or hears all
  of them know; they look for whoever it was, and shoot (`server/garrison.gd`)
- Things to do, on the map and on a page of the menu: ten races by car, boat, plane and
  helicopter, alone or against each other; skydives through rings onto a target; sixteen
  stunt jumps, flying under bridges, landing short, surviving four stars. Medals are kept,
  and the best on the server are shown. Crews of up to four
- A secret: whoever has done all races and challenges finds the door of a garage without a name open
  for them (`shared/world/hideout.gd`, `server/secret.gd`), and in it an electric sports car with
  jets of cold gas: for speed, for a jump, and for flips in the air (`shared/sim/jet_drive.gd`)
- Police stations with a front desk, cells, a yard for cars and cargo they took, and a power
  box (`server/custody.gd`). How fast the police come depends on how far the nearest station with
  power is
- Garages, boat slips and hangars for what one keeps (`server/fleet.gd`)
- Mod shops one drives into, for any color of paint and five tints of the windows. What one picks
  shows on the car at once and is paid for afterwards (`server/paint_jobs.gd`, `shared/sim/mods.gd`)
- Stores one can rob, with a gun at the counter (`server/holdups.gd`)
- Missions and heists for one to four, each in a file of its own in `server/jobs`: driving the
  getaway, stealing a car to order, dropping packages to boats at night, flying hurt hikers
  to a hospital; an armored truck on its round through the traffic, a cargo jet, a bank with its
  vault under the roof. `Mission` brings people, cars and things into the world and takes them
  out again, `Actor` is somebody who follows, gets in and out, or shoots, `Heist` is about
  something that is carried, dropped and lost, and `Parcels` is what falls out of planes
- Anybody on the server can be invited to a mission or a heist at any time, and is then at the
  same one: `Job.who` is one list, and what has to be done next follows from it (`Jobs._come_along`)
- Cargo and passengers together: a `Haul` is everybody who is in on it, and who of them has it
  (`server/hauls.gd`). Another one goes on with it when whoever had it dies, falls behind or
  leaves, and everybody who is there when it arrives is paid in full
- Taxis to 16 places on the map, for money (`TaxiStops`). The picture stays dark until the
  houses there stand
- Playing as police: uniform, patrol car with a siren, calls, tickets, and arrests of thieves,
  robbers and players with stars (`server/jobs/duty.gd`)
- Crew against crew over a truck full of money, broken down or on its way across the island, and
  one player hunted by all the others (`Contest`, `RivalCrews`, `Convoy`, `MostWanted`). If no
  other players take part, a `Gang` does: a car full of people who chase, ram, shoot and steal
- Cargo runs, the tide's cargo, stores, money and weapons that are kept. Cargo turns up for 10 to
  15 minutes, near whoever has the least of it around, and never more than five at once
  (`server/runs.gd`). It is a briefcase, and always in exactly one place: it stands somewhere, somebody has it in
  one hand (`ActorState.carries`), or it is in the trunk of a car (`Crate.car`), goes where that goes
  and burns with it. It is delivered only by walking in with it, within 1.6 m (`Runs.DOOR`). Up to two of the five are people who want to be taken somewhere, and pay
  only if they arrive unharmed (`server/fares.gd`)
- Homes to buy: 300 houses and 60 apartments with rooms and furniture, 135 of them for sale at a time,
  and every 30 to 60 minutes a third of the signs changes. Owners invite whom they like, rest in
  bed, and keep up to six cars in the garage, where they stand as they were left (`server/estate.gd`)
- Playing alone, hosting, joining, chat, graphics presets and single settings, a stats bar
- A map to move about in, with waypoints and directions; in the air the small one is that of
  an airplane, on the water a chart. A waypoint can also go after a player
- An autopilot for everything that moves, which presses the keys a player has and is therefore
  nothing a server needs to know of (`shared/sim/cruise.gd`)
- Man or woman, six faces and eight colors of skin, free and the same on every server
  (`client/ui/character_panel.gd`)
- Keyboard and mouse, or a controller for everything, with rumble and aim help
- Downloads for Windows, Mac and Linux that update themselves, servers too, and a
  game that gets the version of the server it joins
- Bots that play the whole game, for tests

## What comes next

Each step is a version that can be played, and is done when its last line is true.

1. **On other people's machines.** The island is there. Left: frame times on old
   hardware, and Low made to fit; a server on a rented machine; the controller in real
   hands. Kick, ban and a password come from Open Fire before any server is open to
   strangers.
   *Done when ten people on three systems have played an evening together.*
2. **Driving that feels right.** The model is there; now its numbers by feel, with
   people at the wheel. Damage one can see, tire marks, motorbikes and a lorry, recorded
   engines for the cars as well.
   *Done when people drive around for no reason.*
3. **Places.** Stores of six kinds are open. So are police stations, garages and mod shops. Homes can be bought.
   Next the hospital and a bar. A dozen landmarks made by hand.
   *Done when players say where to meet without the map.*
4. **Work.** Races, challenges, police stations, garages, missions, heists, playing as police and
   crews against each other are there. Next: what players miss once they have played them.
   *Done when a crew plans its evening around one of them.*
5. **Together.** Crews with a colour and a shared purse, a server list, joining
   friends without opening a port (relay or hole punching), mute and report.
   *Done when strangers can play together without an admin online.*
6. **A story.** A few hours with characters, for one player or two together, in the
   same place and on the same rules.
7. **1.0** Radio with free music, languages, accessibility, stable saves.

## What it will not be

- As big or as detailed as a game with a thousand people behind it
- One world for thousands: a server is an island for up to 16. More needs a different
  design, and first of all more people who play
- Pay to win, or pay at all

## Risks

| | What we do about it |
|---|---|
| Too much at once | every step can be played, and later ones can be dropped |
| Generated streets get dull | landmarks and rooms in step 3 |
| Old graphics hardware is untested | first step; Low draws about 400 objects and a million triangles a frame, in 170 MB |
| Cheats | the server decides everything; admins and server-side checks in step 5 |
| Too close to the original | own names and art only, checked with every contribution |
| The name is taken | "Joyride" is a common word and other games have used it: search before the first public release |
