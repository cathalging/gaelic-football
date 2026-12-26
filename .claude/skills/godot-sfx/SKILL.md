---
name: godot-sfx
description: Use this skill whenever the user wants to add, generate, or hook up 8-bit sound effects (SFX) inside their Godot game engine project.
dependencies: python>=3.0, pyfxr
---

## Overview
This skill allows you to programmatically generate retro game sound effects using the `make_sfx.py` utility script present in the project root and attach them to Godot scenes and scripts.

## Core Capabilities
Whenever the user asks to "add sfx", "make sounds", or put sound design into a script:
1. Determine what events require sounds (e.g., jumps, laser fires, deaths, explosions, coin pickups).
2. Run the underlying python tool to generate the raw `.wav` asset.
3. Automatically update the corresponding Godot GDScript or Scene files to implement an `AudioStreamPlayer2D` or play the sound via code.

## Execution Syntax
To generate an asset, execute this specific shell command format:
`python make_sfx.py [preset] res://assets/audio/[filename].wav`

Available presets:
- `jump` (for moving up, leaping)
- `laser` (for projectles, firing guns)
- `explosion` (for destruction, dying enemies)
- `hit` (for taking damage, colliding)
- `pickup` (for collecting coins, items)
- `powerup` (for leveling up, acquiring buffs)
- `blip` (for menu UI interactions)

## Workflow Expectations
- If an asset directory like `res://assets/audio/` does not exist, create it first before running the python script.
- After creating the audio file, locate the relevant GDScript file mentioned or implied by the user, look for the state machine or conditional logic where the event happens, and inject the audio playing code.
