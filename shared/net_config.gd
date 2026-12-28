class_name NetConfig
extends RefCounted
## Constants shared by client and server. Changing any of them changes the wire
## protocol or the simulation, so bump PROTOCOL_VERSION when you do.

const PROTOCOL_VERSION := 19

## People and the cars they drive are simulated this often.
const TICK_RATE := 60
const TICK_DT := 1.0 / TICK_RATE

## Everything else on the island (traffic, crowds, officers) moves once every this
## many ticks, right before a snapshot goes out: 3 is 20 times a second.
const SNAPSHOT_INTERVAL := 3
const SLOW_DT := SNAPSHOT_INTERVAL * TICK_DT

const DEFAULT_PORT := 27665
const MAX_PLAYERS := 16
const GIVE_UP_SECONDS := 15.0

## Each input packet repeats this many commands, so a lost packet costs nothing.
const INPUT_REDUNDANCY := 3

## How far behind the newest snapshot others are drawn, in ticks: two snapshots.
const INTERP_TICKS := 6.0
## Upper bound on lag compensation, and what is allowed on top of the measured ping.
const MAX_REWIND_TICKS := 30.0
const REWIND_SLACK := 6.0

## A snapshot never grows past this, so that it is never split on its way.
const SNAPSHOT_BYTES := 1150

## How far away things are still told to a client, in metres. HYSTERESIS more
## before they are taken away again.
const SEE_PEOPLE := 150.0
const SEE_CARS := 480.0
const SEE_CRAFT := 750.0 ## boats and planes: nothing stands in the way out there
const SEE_ALOFT := 2200.0 ## and what is in the air
const HYSTERESIS := 25.0
## Up to NEAR an entity is in every snapshot, up to MID in every second one, and
## beyond that in every fourth.
const NEAR := 80.0
const MID := 150.0
