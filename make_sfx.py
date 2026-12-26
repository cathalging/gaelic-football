import sys
import os
import pyfxr

sfx_type = sys.argv[1].lower()
output_path = sys.argv[2]
# Resolve Godot res:// paths to real filesystem paths relative to this script.
if output_path.startswith("res://"):
    output_path = os.path.join(os.path.dirname(os.path.abspath(__file__)),
                               output_path[len("res://"):])

# Map string arguments to pyfxr functions
presets = {
    'laser': pyfxr.laser,
    'explosion': pyfxr.explosion,
    'powerup': pyfxr.powerup,
    'hit': pyfxr.hurt,
    'hurt': pyfxr.hurt,
    'jump': pyfxr.jump,
    'pickup': pyfxr.pickup,
    'blip': pyfxr.pickup,
    'pluck': pyfxr.pluck,
}

if sfx_type in presets:
    sound = presets[sfx_type]().build()
    sound.save(output_path)
    print(f"Successfully generated {sfx_type} -> {output_path}")
else:
    print(f"Error: Unknown sound preset '{sfx_type}'")
