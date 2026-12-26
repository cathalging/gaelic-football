"""Render the match player's pixel-art sprite sheets with Blender, without a window.

    pip install bpy        # needs the Python version that the bpy wheel was built for
    python tools/sprites/render_player.py [animation ...]

Writes, for every animation in player_poses.py:
    assets/sprites/player/<animation>.png      outline, skin, hair, shorts and boots
    assets/sprites/player/<animation>_kit.png  jersey and socks in greys, tinted in game
and scenes/match/player_ball_anchors.gd, which says where the held ball is in each frame.

The 3D figure is rendered SUPER times too large as flat data (which part, how lit, how
deep). Each block of that is then reduced to one pixel from a small fixed palette, so the
result has hard edges and no blended colours, as if drawn by hand. The sheets are real
pixel size and can be touched up in any pixel editor.

THE FRAME CONTRACT. scenes/match/player_frames.gd relies on it, so replacement art from
any tool must keep it:
    FRAME x FRAME pixels a frame; columns are frames 0-7; rows are the 8 directions,
    clockwise on screen from "facing right"; the point on the ground between the feet is
    at pixel ORIGIN of every frame.
"""
import sys
import tempfile
from math import cos, pi, radians, sin
from pathlib import Path

import bpy                        # must come first: it makes bmesh and mathutils importable
import bmesh
import numpy as np
from mathutils import Matrix, Vector

sys.path.insert(0, str(Path(__file__).parent))
import player_poses as P

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / "assets/sprites/player"
ANCHORS = ROOT / "scenes/match/player_ball_anchors.gd"

FRAME = 48
SUPER = 6                         # rendered pixels across one finished pixel
DIRECTIONS = 8
ORIGIN = (24, 37)
METRES = 2.6                      # what one frame spans
PX_PER_M = FRAME / METRES
ELEVATION = radians(30)           # matches the 0.5 ground flattening in player_visual.gd

VIEW = Vector((0, cos(ELEVATION), -sin(ELEVATION)))
UP = Vector((0, sin(ELEVATION), cos(ELEVATION)))
RIGHT = Vector((1, 0, 0))
LIGHT = Vector((-0.55, -0.55, 0.9)).normalized()

# Body parts, and their colours in shadow, mid tone and highlight.
SKIN, HAIR, JERSEY, SHORTS, SOCK, BOOT = range(6)
PALETTE = np.array([
    [(176, 110, 78), (226, 160, 118), (244, 190, 148)],
    [(52, 32, 24), (84, 52, 34), (112, 72, 46)],
    [(158, 158, 172), (222, 222, 226), (255, 255, 255)],
    [(168, 176, 196), (228, 232, 240), (255, 255, 255)],
    [(158, 158, 172), (222, 222, 226), (255, 255, 255)],
    [(30, 30, 40), (48, 48, 60), (74, 74, 88)],
], dtype=np.uint8)
KIT = (JERSEY, SOCK)
# The referee (animations named ref_*) wears dark shorts, so they don't pass for a player.
REF_SHORTS = [(24, 24, 32), (44, 44, 56), (66, 66, 80)]
OUTLINE = (22, 20, 30)
SHADOW_BELOW, HIGHLIGHT_ABOVE = 0.10, 0.72   # light on the surface, 0..1
CREASE = 0.10                     # metres of depth between a limb and what it overlaps
MIN_COVER = 0.45                  # share of a block the figure must fill to make a pixel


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


def data_material(part):
    """Emits data instead of colour: R = body part, G = light, B = depth in the frame."""
    mat = material(f"part{part}")
    nodes, links = mat.node_tree.nodes, mat.node_tree.links

    def dot(source, vector):
        node = nodes.new("ShaderNodeVectorMath")
        node.operation = "DOT_PRODUCT"
        links.new(source, node.inputs[0])
        node.inputs[1].default_value = vector
        return node.outputs["Value"]

    surface = nodes.new("ShaderNodeNewGeometry")
    offset = nodes.new("ShaderNodeVectorMath")
    offset.operation = "SUBTRACT"
    links.new(surface.outputs["Position"], offset.inputs[0])
    links.new(nodes.new("ShaderNodeObjectInfo").outputs["Location"], offset.inputs[1])
    lit = nodes.new("ShaderNodeMath")
    lit.operation = "MAXIMUM"
    links.new(dot(surface.outputs["Normal"], LIGHT), lit.inputs[0])
    lit.inputs[1].default_value = 0.0
    depth = nodes.new("ShaderNodeMath")
    links.new(dot(offset.outputs[0], VIEW), depth.inputs[0])
    depth.inputs[1].default_value = 5.0      # keep it positive

    data = nodes.new("ShaderNodeCombineXYZ")
    data.inputs[0].default_value = part + 1
    links.new(lit.outputs[0], data.inputs[1])
    links.new(depth.outputs[0], data.inputs[2])
    emit = nodes.new("ShaderNodeEmission")
    links.new(data.outputs[0], emit.inputs["Color"])
    links.new(emit.outputs[0], nodes.new("ShaderNodeOutputMaterial").inputs[0])
    return mat


def setup():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    r = scene.render
    r.engine = "CYCLES"
    r.resolution_x = FRAME * P.FRAMES * SUPER
    r.resolution_y = FRAME * DIRECTIONS * SUPER
    r.film_transparent = True
    r.image_settings.file_format = "OPEN_EXR"
    r.image_settings.color_mode = "RGBA"
    r.image_settings.color_depth = "32"
    r.filter_size = 0.01          # one sample per pixel, never blended with its neighbours
    scene.cycles.device = "CPU"
    scene.cycles.samples = 1
    scene.cycles.use_denoising = False
    scene.cycles.max_bounces = 0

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
    drop = (ORIGIN[1] - FRAME / 2) / PX_PER_M
    placed = []
    for col in range(P.FRAMES):
        mesh = build(P.ANIMATIONS[name](col))
        for m in materials:
            mesh.materials.append(m)
        for row in range(DIRECTIONS):
            ob = bpy.data.objects.new("player", mesh)
            # One render holds the whole sheet. The camera is orthographic, so pushing
            # each copy to its own depth is invisible and keeps them from overlapping.
            at = (RIGHT * (col - (P.FRAMES - 1) / 2) * METRES
                  + UP * (((DIRECTIONS - 1) / 2 - row) * METRES - drop)
                  + VIEW * 60 * (row * P.FRAMES + col))
            ob.matrix_world = Matrix.Translation(at) @ facing(row)
            scene.collection.objects.link(ob)
            placed.append(ob)
    with tempfile.TemporaryDirectory() as tmp:
        scene.render.filepath = str(Path(tmp) / "data.exr")
        bpy.ops.render.render(write_still=True)
        image = bpy.data.images.load(scene.render.filepath)
        image.colorspace_settings.name = "Non-Color"
        data = np.empty(len(image.pixels), dtype=np.float32)
        image.pixels.foreach_get(data)
        data = data.reshape(image.size[1], image.size[0], 4)[::-1]
        bpy.data.images.remove(image)
    meshes = {ob.data for ob in placed}
    for ob in placed:
        bpy.data.objects.remove(ob)
    for mesh in meshes:
        bpy.data.meshes.remove(mesh)
    palette = PALETTE.copy()
    if name.startswith("ref_"):
        palette[SHORTS] = REF_SHORTS
    body, kit = pixelate(data, palette)
    save(body, OUT / f"{name}.png")
    save(kit, OUT / f"{name}_kit.png")


# -- Pixels --------------------------------------------------------------------

def pixelate(data, palette):
    """Reduce each SUPER x SUPER block of render data to one palette pixel."""
    h, w = data.shape[0] // SUPER, data.shape[1] // SUPER
    blocks = data.reshape(h, SUPER, w, SUPER, 4).swapaxes(1, 2).reshape(h, w, -1, 4)
    part = np.where(blocks[..., 3] > 0.5, np.rint(blocks[..., 0]).astype(int) - 1, -1)
    solid = (part >= 0).mean(-1) >= MIN_COVER

    votes = np.stack([(part == p).sum(-1) for p in range(len(PALETTE))], -1)
    winner = votes.argmax(-1)
    chosen = part == winner[..., None]
    count = np.maximum(chosen.sum(-1), 1)
    light = (blocks[..., 1] * chosen).sum(-1) / count
    depth = (blocks[..., 2] * chosen).sum(-1) / count

    tone = 1 + (light > HIGHLIGHT_ABOVE).astype(int) - (light < SHADOW_BELOW)
    # Where a limb crosses in front of something, darken what is behind it. This is what
    # separates a sleeve from the jersey, or one leg from the other.
    behind = np.zeros_like(solid)
    for dy, dx in ((0, 1), (0, -1), (1, 0), (-1, 0)):
        behind |= shifted(solid, dy, dx) & (depth - shifted(depth, dy, dx) > CREASE)
    tone = np.where(behind, 0, tone)

    colour = palette[winner, tone]
    is_kit = solid & np.isin(winner, KIT)
    edge = ~solid & (shifted(solid, 0, 1) | shifted(solid, 0, -1) | shifted(solid, 1, 0) | shifted(solid, -1, 0))
    body = np.zeros((h, w, 4), dtype=np.uint8)
    body[solid & ~is_kit] = np.dstack([colour, np.full((h, w), 255, np.uint8)])[solid & ~is_kit]
    body[edge] = (*OUTLINE, 255)
    kit = np.zeros_like(body)
    kit[is_kit] = np.dstack([colour, np.full((h, w), 255, np.uint8)])[is_kit]
    return body, kit


def shifted(a, dy, dx):
    return np.roll(a, (dy, dx), (0, 1))


def save(pixels, path):
    h, w = pixels.shape[:2]
    image = bpy.data.images.new("sheet", w, h, alpha=True)
    image.alpha_mode = "STRAIGHT"
    image.pixels.foreach_set((pixels[::-1].astype(np.float32) / 255).ravel())
    image.filepath_raw = str(path)
    image.file_format = "PNG"
    image.save()
    bpy.data.images.remove(image)


# -- Ball anchors ----------------------------------------------------------------

def anchor(pose, direction):
    """Ball centre in frame pixels from ORIGIN, and 1 if it is in front of the body."""
    turn = facing(direction)
    ball = turn @ Vector(pose.ball)
    body = turn @ (Vector(pose.pelvis) + Matrix.Rotation(pose.lean, 3, "Y") @ Vector((0, 0, 0.3)))
    front = (ball - body).dot(Vector((0, -1, 0))) > -0.05
    return round(ball.dot(RIGHT) * PX_PER_M), round(-ball.dot(UP) * PX_PER_M), int(front)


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
    materials = [data_material(part) for part in range(len(PALETTE))]
    for name in names:
        render(scene, materials, name)


if __name__ == "__main__":
    main()
