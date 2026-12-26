"""Render the match player's sprite sheets with Blender, without a window.

    pip install bpy        # needs the Python version that the bpy wheel was built for
    python tools/sprites/render_player.py [animation ...]

Writes, for every animation in player_poses.py:
    assets/sprites/player/<animation>.png      skin, hair, shorts and boots
    assets/sprites/player/<animation>_kit.png  jersey and socks in white, tinted in game
and scenes/match/player_ball_anchors.gd, which says where the held ball is in each frame.

THE FRAME CONTRACT. scenes/match/player_frames.gd relies on it, so replacement art from
any tool must keep it:
    FRAME x FRAME pixels a frame; columns are frames 0-7; rows are the 8 directions,
    clockwise on screen from "facing right"; the point on the ground between the feet is
    at pixel ORIGIN of every frame.
"""
import sys
from math import cos, pi, radians, sin
from pathlib import Path

import bpy                        # must come first: it makes bmesh and mathutils importable
import bmesh
from mathutils import Matrix, Vector

sys.path.insert(0, str(Path(__file__).parent))
import player_poses as P

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / "assets/sprites/player"
ANCHORS = ROOT / "scenes/match/player_ball_anchors.gd"

FRAME = 128
DIRECTIONS = 8
ORIGIN = (64, 100)
METRES = 2.6                      # what one frame spans
PX_PER_M = FRAME / METRES
ELEVATION = radians(30)           # matches the 0.5 ground flattening in player_visual.gd

VIEW = Vector((0, cos(ELEVATION), -sin(ELEVATION)))
UP = Vector((0, sin(ELEVATION), cos(ELEVATION)))
RIGHT = Vector((1, 0, 0))

SKIN, HAIR, JERSEY, SHORTS, SOCK, BOOT = range(6)
COLOURS = [(0.80, 0.50, 0.34), (0.07, 0.035, 0.02), (0.9, 0.9, 0.9),
           (0.85, 0.85, 0.88), (0.9, 0.9, 0.9), (0.025, 0.025, 0.03)]
KIT = {JERSEY, SOCK}
KIT_UNDERLAY = (0.10, 0.10, 0.12)  # base layer under the kit, so edges darken, not glow


# -- Body ----------------------------------------------------------------------

def capsule(bm, a, b, ra, rb, mat):
    """A tapered limb with rounded ends between two points."""
    a, b = Vector(a), Vector(b)
    axis = b - a
    rot = axis.to_track_quat("Z", "Y").to_matrix().to_4x4() if axis.length > 1e-6 else Matrix()
    new = []
    if axis.length > 1e-6:
        new += bmesh.ops.create_cone(bm, segments=20, radius1=ra, radius2=rb, depth=axis.length,
                                     matrix=Matrix.Translation((a + b) / 2) @ rot)["verts"]
    for c, r in ((a, ra), (b, rb)):
        new += bmesh.ops.create_uvsphere(bm, u_segments=20, v_segments=12, radius=r,
                                         matrix=Matrix.Translation(c) @ rot)["verts"]
    paint(new, mat)


def ellipsoid(bm, centre, radii, rot, mat):
    m = Matrix.Translation(centre) @ rot.to_4x4() @ Matrix.Diagonal((*radii, 1))
    paint(bmesh.ops.create_uvsphere(bm, u_segments=28, v_segments=18, radius=1, matrix=m)["verts"], mat)


def paint(verts, mat):
    for f in {f for v in verts for f in v.link_faces}:
        f.material_index = mat
        f.smooth = True


def joint(a, c, la, lb, pole):
    """Middle joint of a two-bone limb from a to c, bending toward pole; also returns
    the end point, pulled in if the target is out of reach."""
    d = c - a
    n = min(d.length, (la + lb) * 0.995)
    d = d.normalized()
    along = (la * la - lb * lb + n * n) / (2 * n)
    side = (pole - d * pole.dot(d)).normalized()
    return a + d * along + side * max(la * la - along * along, 0) ** 0.5, a + d * n


def build(pose):
    bm = bmesh.new()
    pelvis = Vector(pose.pelvis)
    torso = Matrix.Rotation(pose.lean, 3, "Y")
    turn = torso @ Matrix.Rotation(pose.twist, 3, "Z")
    spine = torso @ Vector((0, 0, 1))
    chest = pelvis + spine * P.TORSO

    # Torso and shorts.
    ellipsoid(bm, pelvis + spine * 0.34, (0.125, 0.185, 0.22), turn, JERSEY)
    ellipsoid(bm, pelvis + spine * 0.14, (0.118, 0.155, 0.17), torso, JERSEY)
    ellipsoid(bm, pelvis + Vector((0, 0, -0.01)), (0.125, 0.165, 0.115), torso, SHORTS)

    # Head: skull, hair cap and a nose, so that the facing reads at small sizes.
    gaze = torso @ Matrix.Rotation(-pose.lean * 0.7 + pose.head, 3, "Y")
    skull = chest + spine * 0.10 + gaze @ Vector((0.03, 0, 0.13))
    capsule(bm, chest, skull, 0.058, 0.06, SKIN)
    ellipsoid(bm, skull, (0.118, 0.105, 0.138), gaze, SKIN)
    ellipsoid(bm, skull + gaze @ Vector((-0.024, 0, 0.032)), (0.120, 0.114, 0.130), gaze, HAIR)
    ellipsoid(bm, skull + gaze @ Vector((0.118, 0, -0.012)), (0.024, 0.018, 0.026), gaze, SKIN)

    for side, foot, toe, hand in ((1, pose.foot_l, pose.toe_l, pose.hand_l),
                                  (-1, pose.foot_r, pose.toe_r, pose.hand_r)):
        hip = pelvis + Vector((0, side * P.HIP_HALF, -0.02))
        knee, ankle = joint(hip, Vector(foot), P.THIGH, P.SHIN, Vector((1, side * 0.12, 0.25)))
        capsule(bm, hip, knee, 0.082, 0.056, SKIN)
        capsule(bm, hip, hip.lerp(knee, 0.55), 0.098, 0.092, SHORTS)
        capsule(bm, knee, ankle, 0.054, 0.040, SKIN)
        capsule(bm, knee.lerp(ankle, 0.32), ankle, 0.060, 0.046, SOCK)
        sole = Matrix.Rotation(toe, 3, "Y")
        capsule(bm, ankle + sole @ Vector((-0.045, 0, -0.045)), ankle + sole @ Vector((0.15, 0, -0.055)),
                0.046, 0.038, BOOT)

        shoulder = chest + turn @ Vector((0, side * P.SHOULDER_HALF, -0.03))
        elbow, wrist = joint(shoulder, Vector(hand), P.UPPER_ARM, P.FOREARM, Vector((-0.6, side * 0.7, -0.7)))
        capsule(bm, shoulder, elbow, 0.054, 0.042, SKIN)
        capsule(bm, chest + turn @ Vector((0, side * 0.10, -0.03)), shoulder, 0.070, 0.066, JERSEY)
        capsule(bm, shoulder, shoulder.lerp(elbow, 0.62), 0.067, 0.062, JERSEY)
        capsule(bm, elbow, wrist, 0.042, 0.032, SKIN)
        ellipsoid(bm, wrist, (0.050, 0.044, 0.050), Matrix.Identity(3), SKIN)

    mesh = bpy.data.meshes.new("pose")
    bm.to_mesh(mesh)
    bm.free()
    return mesh


# -- Scene ---------------------------------------------------------------------

def facing(direction):
    # Screen angles run clockwise (y down), Blender's run anticlockwise.
    return Matrix.Rotation(-direction * 2 * pi / DIRECTIONS, 4, "Z")


def material(name):
    mat = bpy.data.materials.new(name)
    if mat.node_tree is None:      # node trees are always on from Blender 5
        mat.use_nodes = True
    mat.node_tree.nodes.clear()
    return mat


def shade(mat, colour):
    """Matte surface in `colour`, or a cut-out if colour is None."""
    nodes = mat.node_tree.nodes
    nodes.clear()
    out = nodes.new("ShaderNodeOutputMaterial")
    if colour is None:
        node = nodes.new("ShaderNodeHoldout")
        mat.node_tree.links.new(node.outputs[0], out.inputs[0])
        return
    node = nodes.new("ShaderNodeBsdfDiffuse")
    node.inputs["Color"].default_value = (*colour, 1)
    mat.node_tree.links.new(node.outputs[0], out.inputs[0])


def setup():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    r = scene.render
    r.engine = "CYCLES"
    r.resolution_x = FRAME * P.FRAMES
    r.resolution_y = FRAME * DIRECTIONS
    r.film_transparent = True
    r.image_settings.file_format = "PNG"
    r.image_settings.color_mode = "RGBA"
    scene.cycles.device = "CPU"
    scene.cycles.samples = 48
    scene.cycles.max_bounces = 2
    scene.view_settings.view_transform = "Standard"

    world = bpy.data.worlds.new("sky")
    scene.world = world
    if world.node_tree is None:
        world.use_nodes = True
    nodes = world.node_tree.nodes
    background = nodes.get("Background")
    if background is None:
        background = nodes.new("ShaderNodeBackground")
        out = nodes.new("ShaderNodeOutputWorld")
        world.node_tree.links.new(background.outputs[0], out.inputs[0])
    background.inputs[0].default_value = (0.75, 0.85, 1.0, 1)
    background.inputs[1].default_value = 0.55

    sun = bpy.data.objects.new("sun", bpy.data.lights.new("sun", "SUN"))
    sun.data.energy = 3.0
    sun.data.angle = radians(6)
    sun.rotation_euler = Vector((0.75, 0.55, -1.0)).to_track_quat("-Z", "Y").to_euler()
    scene.collection.objects.link(sun)

    cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
    cam.data.type = "ORTHO"
    cam.data.ortho_scale = METRES * max(P.FRAMES, DIRECTIONS)
    cam.data.clip_end = 20000
    cam.location = -VIEW * 100
    cam.rotation_euler = (pi / 2 - ELEVATION, 0, 0)
    scene.collection.objects.link(cam)
    scene.camera = cam
    return scene


def render(scene, materials, name):
    poses = [P.ANIMATIONS[name](i) for i in range(P.FRAMES)]
    placed = []
    drop = (ORIGIN[1] - FRAME / 2) / PX_PER_M
    for col, pose in enumerate(poses):
        mesh = build(pose)
        for m in materials:
            mesh.materials.append(m)
        for row in range(DIRECTIONS):
            ob = bpy.data.objects.new("player", mesh)
            # One render holds the whole sheet. The camera is orthographic, so pushing
            # each copy to its own depth is invisible and stops them shading each other.
            at = (RIGHT * (col - (P.FRAMES - 1) / 2) * METRES
                  + UP * (((DIRECTIONS - 1) / 2 - row) * METRES - drop)
                  + VIEW * 60 * (row * P.FRAMES + col))
            ob.matrix_world = Matrix.Translation(at) @ facing(row)
            scene.collection.objects.link(ob)
            placed.append(ob)
    for suffix, kit in (("", False), ("_kit", True)):
        for slot, mat in enumerate(materials):
            if slot in KIT:
                shade(mat, COLOURS[slot] if kit else KIT_UNDERLAY)
            else:
                shade(mat, None if kit else COLOURS[slot])
        scene.render.filepath = str(OUT / f"{name}{suffix}.png")
        bpy.ops.render.render(write_still=True)
    meshes = {ob.data for ob in placed}
    for ob in placed:
        bpy.data.objects.remove(ob)
    for mesh in meshes:
        bpy.data.meshes.remove(mesh)


# -- Ball anchors ----------------------------------------------------------------

def anchor(pose, direction):
    """Ball centre in frame pixels from ORIGIN, and 1 if it is in front of the body."""
    turn = facing(direction)
    ball = turn @ Vector(pose.ball)
    body = turn @ (Vector(pose.pelvis) + Matrix.Rotation(pose.lean, 3, "Y") @ Vector((0, 0, 0.3)))
    front = (ball - body).dot(Vector((0, -1, 0))) > -0.05
    return round(ball.dot(RIGHT) * PX_PER_M, 1), round(-ball.dot(UP) * PX_PER_M, 1), int(front)


def write_anchors():
    lines = ["class_name PlayerBallAnchors", "extends RefCounted",
             "## GENERATED by tools/sprites/render_player.py. Do not edit by hand.", "##",
             "## Where the held ball sits in each player frame: x and y in frame pixels from the",
             "## feet, and z = 1 when the ball is in front of the body, 0 when the body hides it.",
             "## Index = direction * 8 + frame. Animations with no ball are left out.", "",
             "const ANCHORS: Dictionary = {"]
    for name, fn in P.ANIMATIONS.items():
        poses = [fn(i) for i in range(P.FRAMES)]
        if poses[0].ball is None:
            continue
        lines.append(f'\t&"{name}": [')
        for d in range(DIRECTIONS):
            row = ", ".join("Vector3(%s, %s, %d)" % anchor(p, d) for p in poses)
            lines.append(f"\t\t{row},")
        lines.append("\t],")
    lines.append("}")
    ANCHORS.write_text("\n".join(lines) + "\n")


def main():
    names = sys.argv[1:] or list(P.ANIMATIONS)
    OUT.mkdir(parents=True, exist_ok=True)
    write_anchors()
    scene = setup()
    materials = [material(n) for n in ("skin", "hair", "jersey", "shorts", "sock", "boot")]
    for name in names:
        render(scene, materials, name)


if __name__ == "__main__":
    main()
