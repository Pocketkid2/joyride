# Netcode

The foundation is Open Fire's: Godot's ENet, a server that decides everything, 60
ticks a second, prediction and replay on the client, and rewinding for shots. What
is new is how a big city full of cars and people gets through the wire.

## Why Open Fire's snapshots were not enough

Open Fire sends every player whole, 30 times a second. That is right for 32 people
on one map. With 16 players there are about 900 cars and people in this city at
once; at 16 to 19 bytes each that would be some 450 KB a second for every player. It is 12.

| | Open Fire | Joyride |
|---|---|---|
| Who is told about what | everybody about everybody | only what is within 130 m (people) or 230 m (cars) |
| What is in a snapshot | everything | what has changed since the last one *this* client confirmed |
| Snapshots | 30 a second | 20 a second, never over 1150 bytes |
| The map | shipped | made from one number on both sides, compared by a fingerprint |
| Vehicles | none | an own car model that can be predicted and replayed |

## A tick

1. The client reads the keys, moves its own person or car at once, and sends the
   command with the two before it.
2. The server runs one command per player and tick. Whoever sends more gains nothing.
3. Every third tick traffic, crowds and officers move, everything is packed once, and
   every player gets a snapshot.
4. The client compares what it had predicted with the server's answer. If they
   differ, it starts from the answer and runs all later commands again.

Both sides run `shared/sim/` and nothing else, and every number is rounded to 32 bits
after each step, so an answer that comes back over the wire leads to exactly the same
place (`test_replay_is_exact`). That is also why cars are not Godot's rigid bodies:
those cannot be run again from an earlier state.

## Snapshots

Everything that exists has a `version` that goes up only when its packed bytes
change. For each client the server keeps which version it is known to have. A
snapshot takes what is newer, the nearest first, until it is full. The client
confirms the snapshots it got, and only then does the server count them as known.

So nothing is ever sent again for its own sake: whatever got lost or did not fit is
still different, and goes into the next one. Parked cars cost nothing. Up to 80 m
things are in every snapshot, up to 150 m in every second, beyond that in every fourth.

Traffic lights, the time of day and the rain are worked out from the tick, never sent.

## What is seen and what is hit

Others are drawn 100 ms in the past, between two snapshots. A shot says which moment
its shooter was looking at, and the server puts everybody back to where they were
then, up to half a second.

Cars are the exception: one runs into them, and 100 ms at 80 km/h is two metres. For
a driver, cars close by are therefore shown and collided with where they will be when
the server gets the command. In the test that led to this, corrections went from
0.87 m on average to about 0.02 m.

## Versions

A client predicts with its own copy of the rules, so both copies have to be the same.
The first thing a client says is which build it has: the version number and a
fingerprint of every script and shader (`shared/build_info.gd`). A server turns any
other away and says which one it has; a downloaded copy then gets that one and joins
again (`boot/starter.gd`, `shared/updates.gd`).

## Trust

The client says which keys are down and where it looks; nothing else is believed.
Rubbish in packets does no harm (`test_rubbish_does_no_harm`). What is not covered
yet: aim bots, and programs that show what is behind walls within those 130 m.

Aim help for controllers only turns the camera, on the client. The server does not know
of it and gives nothing extra.

## Measured

On an Apple M4, server and all bots on the same machine, version 0.1:

| Players | Cars and people | Server tick, average / worst | To each player |
|---|---|---|---|
| 1 | about 100 | 1.2 ms / 4 ms | 9 KB/s |
| 8 | about 600 | 2.3 ms / 7 ms | 11 KB/s |
| 16, with police | about 900 | 4.1 ms / 12 ms | 12 KB/s |

A tick may take 16.7 ms. In nine minutes with eight bots the server stayed at 176 MB,
and corrections averaged 2 cm, half a metre at worst.

| Aimed shots at people walking by, about 120 ms round trip | |
|---|---|
| with rewinding | 97 of 99 hit |
| without (`--no-lagcomp`) | 19 of 108 |

Not measured yet: more than 16 players, real internet lines, slower servers.

    MODE=shoot tools/test_netcode.sh 3 60 60
    MODE=shoot SERVER="--no-lagcomp" tools/test_netcode.sh 3 60 60
