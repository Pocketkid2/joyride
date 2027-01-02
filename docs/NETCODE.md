# Netcode

The foundation is Open Fire's: Godot's ENet, a server that decides everything, 60
ticks a second, prediction and replay on the client, and rewinding for shots. What
is new is how an island full of cars and people gets through the wire.

## Why Open Fire's snapshots were not enough

Open Fire sends every player whole, 30 times a second. That is right for 32 people
on one map. With 16 players there are about 1,500 cars and people on this island at
once; at 16 to 21 bytes each that would be some 750 KB a second for every player. It is 12.

| | Open Fire | Joyride |
|---|---|---|
| Who is told about what | everybody about everybody | only what is within 130 m (people) or 230 m (cars) |
| What is in a snapshot | everything | what has changed since the last one *this* client confirmed |
| Snapshots | 30 a second | 20 a second, never over 1150 bytes |
| The map | shipped | shipped, and part of the fingerprint both sides compare |
| Vehicles | none | an own car model that can be predicted and replayed |

## A tick

1. The client reads the keys, moves its own person or car at once, and sends the
   command with the two before it.
2. The server runs one command per player and tick. Whoever sends more gains nothing.
3. Traffic, crowds and officers move 20 times a second, each in a tick of its own, so
   that no tick has to do it all. In every third one, what has moved is packed once and
   every player gets a snapshot.
4. The client compares what it had predicted with the server's answer. If they
   differ, it starts from the answer and runs all later commands again.

Both sides run `shared/sim/` and nothing else, and every number is rounded to 32 bits
after each step, so an answer that comes back over the wire leads to exactly the same
place (`test_replay_is_exact`). That is also why cars are not Godot's rigid bodies:
those cannot be run again from an earlier state. `CarMotor` is a small one of our own,
with four wheels on springs. It takes 25 µs a step on an M4, so running a dozen again
goes unnoticed.

## Snapshots

Everything that exists has a `version` that goes up only when its packed bytes
change. For each client the server keeps which version it is known to have. A
snapshot takes what is newer, the nearest first, until it is full. The client
confirms the snapshots it got, and only then does the server count them as known.

So nothing is ever sent again for its own sake: whatever got lost or did not fit is
still different, and goes into the next one. Parked cars cost nothing. Up to 80 m
things are in every snapshot, up to 150 m in every second, beyond that in every fourth.

A place is 8 bytes: across the island in steps of 2 mm, and in height finer near the ground
than far above it, in four steps, up to 15 km (`Protocol.put_pos`). That is
only for what one sees of others: the answer about oneself has its numbers in full.

Which windows of a car are broken is one byte of it, so whoever comes later sees them
broken too. A boat or a plane has the power of its engine in that byte, and the car with jets, which has
few windows, has in its upper two bits which of them are on. How much gas is in the
tank only those are told who sit in it: they get all of the car in full, with the answer about
themselves. The windows of buildings are part of the island. The server says once when some
break, tells newcomers which are broken, and mends them minutes later when nobody is near.

Getting in and out of a car is a moment for the server too: the seat is taken at once, and
for a second the command of that player counts as an empty one (`ActorState.busy`), which
both sides know. What one sees of it, the way round the car, the door and who is pulled
out, each client works out from who sits where.

The people in traffic are worked out from the number of their car. Only when it has left its
lane does a byte of it say which seats are still taken, and by whom alive. A player who dies
in a car stays in it, and from then on their client no longer predicts it but follows it
like any other.

Whoever aims out of a car has two bytes more: where to, as the world has it, and not the car.
Which hand that takes, through which window it goes and how far they lean out follows from
that, the seat and the weapon, by the same rules on the server and on every client
(`shared/sim/car_aim.gd`). Whoever leans out is hit like somebody on foot, at the place where
the shooter saw them.

Who dies or is knocked over is in the snapshots as a flag. Beside that goes one message with
the direction, the strength and the height of the blow, from which each client works out the
fall by itself. Nobody waits for a body to come to rest: the server knows where one stands up
again.

Who lies or sits on the sand sends nothing but one of five values in the byte for how far somebody looks up or
down, which nobody can reach by looking. Each client works out from that and their number how they lie
there. They do not change, so a hundred people on a beach are sent once and then cost nothing.

What somebody is and wears is sent once, when a client first hears of them. If a player buys
other clothes, everybody is told their new number. The number of a clerk also says what kind
of store they work in, and with that what they wear and sell. Afraid, with their hands up,
they have the flag of somebody who aims.

The color of a car is a number of 16 bits. Small ones count through the colors cars are built in,
and with the highest bit set the other 15 are red, green and blue, as somebody has mixed them in
a mod shop. That and the tint of its windows go along when a client first hears of the car, and to
everybody once more when it is painted.

How a car lies is sent in 4 bytes. One in traffic stands as the road does, so for those
the heading is enough and each client works out the rest.

Boats are sent like cars that have left the road, but from 750 m on instead of 480,
because nothing on the water hides them. Those at the docks stand still for the server;
that they rock is worked out by each client. Planes on the ground are sent from 750 m on as
well, and in the air from 2200. Their pilot's command has one byte more than that of a driver,
for rolling to the sides, and is played ahead on the client like that of a car.

Somebody who falls out of a plane or hangs under a parachute is seen from 750 m on instead of
150. Two values of the byte for how far they look up, which nobody can reach with a mouse, say
which of the two they do. The flags for aiming and loading, for which nobody has a hand free up
there, say whether they steer ahead or back, so everybody sees them lean that way. How far the parachute has opened each client works out by itself; the server
tells only the one who wears it.

Whether somebody carries a briefcase, and what it looks like, is sent when they take it or let go of
it, and with the rest of what one is told when they first come into view. While it is in a trunk
it is nowhere by itself: in the list of cargo its number is then that of the car, and a flag says whether
anybody drives it. That somebody puts it in or takes it out is told to those close by, and each
client opens the lid, moves the arm and shuts it again by itself.

What the jets of that car do is worked out by `CarMotor` on both sides like all else a car does, so what
it takes for that, how far a flip has got and whether the button was down before, belongs to the state that the
one who drives is sent in full.

Which homes are for sale, which are one's own and where one is invited is a list of their numbers, sent
when one joins and whenever anything about it changes. That a door of a home opens or shuts is
told to everybody at once and reliably, and both sides move the same box for it. Everything else about homes is in
`world/homes.bin`, which both have.

Who a player is, man or woman, which face and color of skin, comes from their own copy of the
game when they join and whenever they change it. The server does not write it down. It is the
upper part of the number of their clothes, so everybody else learns it with that.

What there is to do is sent once to whoever joins, and again when a medal or a best time
changes. The task one is on is sent whenever a word, a gate or the count of it changes, and
for a clock only the tick at which it started or ends: the client lets it run. The server
decides whether a gate was passed, by the way between two ticks and not by where one is at
one of them, or somebody fast would fly through between them.

Traffic lights, the time of day and the rain are worked out from the tick, never sent.
Cars parked far away are part of the scenery, on the client alone; within 170 m of a
player the server puts real ones in the same places.

With the list of players, once a second, comes how long the server takes for a tick. It
is in the stats bar, next to ping, jitter, loss and how often the client was corrected.

## What is seen and what is hit

Others are drawn 100 ms in the past, between two snapshots. A shot says which moment
its shooter was looking at, and the server puts everybody back to where they were
then, up to half a second.

Cars are the exception: one runs into them, and 100 ms at 50 mph is two metres. For
a driver, cars close by are therefore shown and collided with where they will be when
the server gets the command. In the test that led to this, corrections went from
0.87 m on average to about 0.02 m.

Whoever rides along is drawn in that past as well, and sees every unevenness of the one who
steers. Over the internet the commands of a player do not come one each tick but none for
two ticks and then three, and their plane stood still and jumped 9 m at 400 mph. The server
now tells others where a car, boat or plane would be if every command had come when it was
due (`Car._even_out`); what it counts with is not changed by that. And the clock by which
all is drawn is no longer set right in steps, but runs a little faster or slower until it is right
(`GameClient._keep_time`). How uneven the speed of a plane looks to its passenger, both of
them with that much delay and jitter:

| Delay, jitter | 0.27 | 0.28 |
|---|---|---|
| 20 ms, 10 ms | 1.9 % | 0.2 % |
| 40 ms, 20 ms | 4.4 % | 0.4 % |
| 40 ms, 50 ms | 17.5 % | 0.9 % |

Sending more snapshots a second would not have helped: each of them was right about where
the plane was, only the plane did not fly evenly.

## Versions

A client predicts with its own copy of the rules, so both copies have to be the same.
The first thing a client says is which build it has: the version number and a
fingerprint of every script and shader and of the island (`shared/build_info.gd`). A server turns any
other away and says which one it has; a downloaded copy then gets that one and joins
again (`boot/starter.gd`, `shared/updates.gd`).

## Trust

The client says which keys are down and where it looks; nothing else is believed.
Rubbish in packets does no harm (`test_rubbish_does_no_harm`). What is not covered
yet: aim bots, and programs that show what is behind walls within those 130 m.

Aim help for controllers only turns the camera, on the client. The server does not know
of it and gives nothing extra.

## Measured

On an Apple M4, server and all bots on the same machine, version 0.4.1:

| Players | Cars and people | Server tick, average / worst | To each player |
|---|---|---|---|
| 1 | about 150 | 2.3 ms / 13 ms | 14 KB/s |
| 8 | about 1,000 | 5.2 ms / 10 ms, once 18 ms | 15 KB/s |
| 16, with police | about 1,650 | 5.5 ms / 8 ms | 13 KB/s |

A tick may take 16.7 ms. With 16 players the worst one took 17 ms before the work was
spread over three ticks. The machine slows itself down when it has little to do, so a
tick with few players takes longer than it would have to.

With six bots driving for 50 seconds, a client of version 0.3 was corrected between 0
and 49 times, by 2 to 6 cm on average and 0.40 m at worst; with 50 ms each way, jitter
and 2 % loss up to 72 times, by 3 to 10 cm on average and 0.36 m at worst. Bots without
a window build no houses and stay at 60 frames a second, or the table would say how fast
the machine does that.

| Aimed shots at people walking by, about 120 ms round trip | |
|---|---|
| with rewinding | 48 of 55 hit |
| without (`--no-lagcomp`) | 11 of 79 |

Not measured yet: real internet lines, slower servers.

    MODE=shoot tools/test_netcode.sh 3 60 60
    MODE=shoot SERVER="--no-lagcomp" tools/test_netcode.sh 3 60 60
