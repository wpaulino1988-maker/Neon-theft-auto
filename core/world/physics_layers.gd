class_name PhysicsLayers
extends Object
## Centralized Jolt 3D physics layer bitmask constants matching project.godot.
##
## Layer 1 (1):   world_terrain  - Island terrain HeightMapShape3D
## Layer 2 (2):   world_static   - Roads, bridges, buildings, hero walls/floors/roofs
## Layer 3 (4):   player         - Player CharacterBody3D
## Layer 4 (8):   vehicle        - Cars, Bikes, Boats, Helicopter, Plane, Traffic
## Layer 5 (16):  npc            - Pedestrians, Police, AI characters
## Layer 6 (32):  prop           - Knockable RigidBody3D street props (excluded from camera SpringArm)
## Layer 7 (64):  water          - WaterVolume3D Area3D triggers
## Layer 8 (128): interactable   - Interactable3D Area3D triggers

const TERRAIN := 1
const STATIC := 2
const PLAYER := 4
const VEHICLE := 8
const NPC := 16
const PROP := 32
const WATER := 64
const INTERACTABLE := 128

const WORLD_SOLID := TERRAIN | STATIC
const CAMERA_MASK := TERRAIN | STATIC
const PLAYER_MASK := TERRAIN | STATIC | VEHICLE | NPC | PROP
const VEHICLE_MASK := TERRAIN | STATIC | PLAYER | VEHICLE | NPC | PROP
const NPC_MASK := TERRAIN | STATIC | PLAYER | VEHICLE | NPC
const PROP_MASK := TERRAIN | STATIC | PLAYER | VEHICLE | NPC | PROP
const HITSCAN_MASK := TERRAIN | STATIC | VEHICLE | NPC | PROP
