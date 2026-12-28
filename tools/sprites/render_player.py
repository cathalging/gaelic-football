"""Render the match player's pixel-art sprite sheets with Blender, without a window.

    pip install bpy        # needs the Python version that the bpy wheel was built for
    python tools/sprites/render_player.py [animation ...]

Writes, for every animation in player_poses.py:
    assets/sprites/player/<animation>.png       outline, skin, hands, shorts and boots
    assets/sprites/player/<animation>_kit.png   jersey and socks, as data (see pixelate)
    assets/sprites/player/<animation>_hair.png  every hair style and the beard
and scenes/match/player_ball_anchors.gd and player_body_anchors.gd, which say where the
held ball, the head and the shirt number are in each frame.

player_figure.gdshader gives each player their own colours. It finds a colour's part and
tone by its red value alone, so the red values in PALETTE must all differ, and must match
PlayerFigure's constants.

The 3D figure is rendered SUPER times too large as flat data (which part, how lit, how
deep). Each block of that is then reduced to one pixel from a small fixed palette, so the
result has hard edges and no blended colours, as if drawn by hand. The sheets are real
pixel size and can be touched up in any pixel editor.

THE FRAME CONTRACT. scenes/match/player_frames.gd relies on it, so replacement art from
any tool must keep it:
    FRAME x FRAME pixels a frame; columns are frames 0-7; rows are the 8 directions,
    clockwise on screen from "facing right"; the point on the ground between the feet is
    at pixel ORIGIN of every frame. The body and kit sheets repeat those 8 rows for each of
    BUILDS (the referee has only the standard build). The hair sheets have HEAD x HEAD
    pixel frames centred on the head, and 8 rows for each of HAIR_STYLES.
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
BODY_ANCHORS = ROOT / "scenes/match/player_body_anchors.gd"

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
SKIN, HAIR, JERSEY, SHORTS, SOCK, BOOT, HAND, SLEEVE = range(8)
PALETTE = np.array([
    [(176, 110, 78), (226, 160, 118), (244, 190, 148)],
    [(52, 32, 24), (84, 52, 34), (112, 72, 46)],
    [(0, 0, 0)] * 3,                                # jersey: data, not colour
    [(168, 176, 196), (228, 232, 240), (255, 255, 255)],
    [(0, 0, 0)] * 3,                                # socks
    [(30, 30, 40), (48, 48, 60), (74, 74, 88)],
    [(177, 110, 78), (227, 160, 118), (245, 190, 148)],
    [(0, 0, 0)] * 3,                                # sleeves
], dtype=np.uint8)
KIT = (JERSEY, SLEEVE, SOCK)      # in the order the shader numbers them
OUTLINE = (22, 20, 30)
SHADOW_BELOW, HIGHLIGHT_ABOVE = 0.10, 0.72   # light on the surface, 0..1
CREASE = 0.10                     # metres of depth between a limb and what it overlaps
MIN_COVER = 0.45                  # share of a block the figure must fill to make a pixel
CLOTH_STEPS = 64


# How wide the torso and limbs are, by build: lean, standard, stocky.
BUILDS = ((0.84, 0.195), (1.0, P.SHOULDER_HALF), (1.18, 0.23))
STANDARD = 1

HEAD = 24                         # size of a hair frame
# Hair shapes, as ellipsoids on the skull: centre, then radii. The last is the beard, which
# is drawn together with a style. PlayerFigure numbers them from 1 (0 is bald).
HAIR_STYLES = (
    [((-0.016, 0, 0.022), (0.121, 0.111, 0.133))],                                  # cropped
    [((-0.024, 0, 0.032), (0.122, 0.116, 0.132))],                                  # short
    [((-0.03, 0, 0.055), (0.135, 0.135, 0.13))]                                     # curly
    + [((-0.03 + 0.125 * cos(a), 0.125 * sin(a), 0.075), (0.05, 0.05, 0.05))
       for a in (k * pi / 4 for k in range(8))]
    + [((-0.05, 0.05, 0.17), (0.05, 0.05, 0.05)), ((0.03, -0.04, 0.17), (0.05, 0.05, 0.05))],
    [((-0.028, 0, 0.034), (0.124, 0.122, 0.134)),                                   # long
     ((-0.085, 0, -0.07), (0.06, 0.115, 0.15))],
    [((-0.024, 0, 0.030), (0.120, 0.112, 0.128)),                                   # quiff
     ((0.045, 0, 0.135), (0.075, 0.075, 0.055))],
    [((-0.022, 0, 0.030), (0.121, 0.113, 0.131)),                                   # bun
     ((-0.13, 0, 0.115), (0.058, 0.058, 0.058))],
    [((0.036, 0, -0.062), (0.098, 0.094, 0.092))],                                  # beard
)


# -- Body ----------------------------------------------------------------------

class Shapes:
    """Collects simple solids into one mesh. Each is a copy of a ready-made solid, because
    asking bmesh for a new one gets slower with everything already in the mesh."""
    _solids: dict = {}

    def __init__(self):
        self.points, self.faces, self.parts, self.cloth = [], [], [], []
        self.count = 0

    def add(self, points, faces, part, cloth=None):
        self.points.append(points)
        self.faces += [[i + self.count for i in face] for face in faces]
        self.parts += [part] * len(faces)
        self.cloth.append(np.zeros((len(points), 3)) if cloth is None else cloth(points))
        self.count += len(points)

    def mesh(self):
        mesh = bpy.data.meshes.new("pose")
        mesh.from_pydata(np.concatenate(self.points).tolist(), [], self.faces)
        mesh.polygons.foreach_set("material_index", self.parts)
        mesh.polygons.foreach_set("use_smooth", [True] * len(self.parts))
        where = mesh.attributes.new("cloth", "FLOAT_VECTOR", "POINT")
        where.data.foreach_set("vector", np.concatenate(self.cloth).astype(np.float32).ravel())
        mesh.update()
        return mesh

    @classmethod
    def solid(cls, op, **shape):
        """The points and faces of a bmesh primitive, made once."""
        key = (op, *shape.values())
        if key not in cls._solids:
            bm = bmesh.new()
            getattr(bmesh.ops, op)(bm, **shape)
            bm.verts.index_update()
            cls._solids[key] = (np.array([v.co[:] for v in bm.verts]),
                                [[v.index for v in f.verts] for f in bm.faces])
            bm.free()
        return cls._solids[key]


def capsule(shapes, a, b, ra, rb, part, cloth=None):
    """A tapered limb with rounded ends between two points."""
    a, b = Vector(a), Vector(b)
    axis = b - a
    rot = np.array(axis.to_track_quat("Z", "Y").to_matrix() if axis.length > 1e-6 else Matrix.Identity(3))
    if axis.length > 1e-6:
        points, faces = Shapes.solid("create_cone", segments=20, radius1=1, radius2=1, depth=2)
        width = np.where(points[:, 2:] < 0, ra, rb)
        shaped = points * np.hstack([width, width, np.full_like(width, axis.length / 2)])
        shapes.add(shaped @ rot.T + np.array((a + b) / 2), faces, part, cloth)
    points, faces = Shapes.solid("create_uvsphere", u_segments=20, v_segments=12, radius=1)
    for c, r in ((a, ra), (b, rb)):
        shapes.add(points * r @ rot.T + np.array(c), faces, part, cloth)


def ellipsoid(shapes, centre, radii, rot, part, cloth=None):
    points, faces = Shapes.solid("create_uvsphere", u_segments=28, v_segments=18, radius=1)
    shapes.add(points * np.array(radii) @ np.array(rot).T + np.array(centre), faces, part, cloth)


# These say where on the garment points are, for the kit patterns: across and up, 0..1.

def on_limb(a, b, side):
    """How far up a limb from a to b; across is 0 on the player's right, 1 on their left."""
    a, axis = np.array(a), np.array(Vector(b) - Vector(a))

    def cloth(points):
        up = (points - a) @ axis / (axis @ axis)
        return np.column_stack([np.full_like(up, (side + 1) / 2), up, np.zeros_like(up)]).clip(0, 1)
    return cloth


def on_torso(pelvis, turn):
    def cloth(points):
        at = (points - np.array(pelvis)) @ np.array(turn)
        return np.column_stack([at[:, 1] / 0.56 + 0.5, (at[:, 2] + 0.03) / 0.60, 0 * at[:, 0]]).clip(0, 1)
    return cloth


def joint(a, c, la, lb, pole):
    """Middle joint of a two-bone limb from a to c, bending toward pole; also returns
    the end point, pulled in if the target is out of reach."""
    d = c - a
    n = min(d.length, (la + lb) * 0.995)
    d = d.normalized()
    along = (la * la - lb * lb + n * n) / (2 * n)
    side = (pole - d * pole.dot(d)).normalized()
    return a + d * along + side * max(la * la - along * along, 0) ** 0.5, a + d * n


def tipped(pose):
    """What the whole figure is turned by, for a pose with a roll."""
    hips = Vector((0, 0, P.STAND_HIP))
    return (Matrix.Translation(hips - Vector((0, 0, pose.drop))) @ Matrix.Rotation(-pose.roll, 4, "X")
            @ Matrix.Translation(-hips))


def frame_of(pose):
    """The torso's position and axes: pelvis, spine, chest, and the turned shoulders."""
    pelvis = Vector(pose.pelvis)
    torso = Matrix.Rotation(pose.lean, 3, "Y")
    spine = torso @ Vector((0, 0, 1))
    return pelvis, torso, spine, pelvis + spine * P.TORSO, torso @ Matrix.Rotation(pose.twist, 3, "Z")


def head_of(pose):
    _pelvis, torso, spine, chest, _turn = frame_of(pose)
    gaze = torso @ Matrix.Rotation(-pose.lean * 0.7 + pose.head, 3, "Y")
    return chest + spine * 0.10 + gaze @ Vector((0.03, 0, 0.13)), gaze


def build(pose, body, hair=()):
    width, shoulder_half = body
    shapes = Shapes()
    pelvis, torso, spine, chest, turn = frame_of(pose)
    limb = 1 + (width - 1) * 0.8
    jersey = on_torso(pelvis, turn)

    # Torso and shorts.
    ellipsoid(shapes, pelvis + spine * 0.34, (0.125 * width, 0.185 * width, 0.22), turn, JERSEY, jersey)
    ellipsoid(shapes, pelvis + spine * 0.14, (0.118 * width, 0.155 * width, 0.17), torso, JERSEY, jersey)
    ellipsoid(shapes, pelvis + Vector((0, 0, -0.01)), (0.125 * width, 0.165 * width, 0.115), torso, SHORTS)

    # Head: skull, hair and a nose, so that the facing reads at small sizes.
    skull, gaze = head_of(pose)
    capsule(shapes, chest, skull, 0.058, 0.06, SKIN)
    ellipsoid(shapes, skull, (0.118, 0.105, 0.138), gaze, SKIN)
    ellipsoid(shapes, skull + gaze @ Vector((0.118, 0, -0.012)), (0.024, 0.018, 0.026), gaze, SKIN)
    for centre, radii in hair:
        ellipsoid(shapes, skull + gaze @ Vector(centre), radii, gaze, HAIR)

    for side, foot, toe, hand in ((1, pose.foot_l, pose.toe_l, pose.hand_l),
                                  (-1, pose.foot_r, pose.toe_r, pose.hand_r)):
        hip = pelvis + Vector((0, side * P.HIP_HALF, -0.02))
        knee, ankle = joint(hip, Vector(foot), P.THIGH, P.SHIN, Vector((1, side * 0.12, 0.25)))
        capsule(shapes, hip, knee, 0.082 * limb, 0.056 * limb, SKIN)
        capsule(shapes, hip, hip.lerp(knee, 0.55), 0.098 * limb, 0.092 * limb, SHORTS)
        capsule(shapes, knee, ankle, 0.054 * limb, 0.040 * limb, SKIN)
        sock_top = knee.lerp(ankle, 0.32)
        capsule(shapes, sock_top, ankle, 0.060 * limb, 0.046 * limb, SOCK, on_limb(ankle, sock_top, side))
        sole = Matrix.Rotation(toe, 3, "Y")
        capsule(shapes, ankle + sole @ Vector((-0.045, 0, -0.045)), ankle + sole @ Vector((0.15, 0, -0.055)),
                0.046, 0.038, BOOT)

        shoulder = chest + turn @ Vector((0, side * shoulder_half, -0.03))
        elbow, wrist = joint(shoulder, Vector(hand), P.UPPER_ARM, P.FOREARM, Vector((-0.6, side * 0.7, -0.7)))
        capsule(shapes, shoulder, elbow, 0.054 * limb, 0.042 * limb, SKIN)
        capsule(shapes, chest + turn @ Vector((0, side * 0.10, -0.03)), shoulder,
                0.070 * limb, 0.066 * limb, JERSEY, jersey)
        cuff = shoulder.lerp(elbow, 0.62)
        capsule(shapes, shoulder, cuff, 0.067 * limb, 0.062 * limb, SLEEVE, on_limb(cuff, shoulder, side))
        capsule(shapes, elbow, wrist, 0.042 * limb, 0.032 * limb, SKIN)
        ellipsoid(shapes, wrist, (0.050, 0.044, 0.050), Matrix.Identity(3), HAND)

    mesh = shapes.mesh()
    mesh.transform(tipped(pose))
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
    """Emits data instead of colour: R = body part, plus where across the garment as a
    fraction; G = light, plus 2 for every 1/CLOTH_STEPS up the garment; B = depth."""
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

    def maths(operation, a, b, c=0.0):
        node = nodes.new("ShaderNodeMath")
        node.operation = operation
        links.new(a, node.inputs[0])
        node.inputs[1].default_value = b
        if isinstance(c, float):
            node.inputs[2].default_value = c
        else:
            links.new(c, node.inputs[2])
        return node.outputs[0]

    cloth = nodes.new("ShaderNodeAttribute")
    cloth.attribute_name = "cloth"
    where = nodes.new("ShaderNodeSeparateXYZ")
    links.new(cloth.outputs["Vector"], where.inputs[0])
    up = maths("MULTIPLY_ADD", where.outputs[1], CLOTH_STEPS - 1.0, 0.5)

    data = nodes.new("ShaderNodeCombineXYZ")
    links.new(maths("MULTIPLY_ADD", where.outputs[0], 0.9, part + 1.05), data.inputs[0])
    links.new(maths("MULTIPLY_ADD", maths("FLOOR", up, 0.0), 2.0, lit.outputs[0]), data.inputs[1])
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
    bodies, kits = [], []
    for body in BUILDS[STANDARD:STANDARD + 1] if name.startswith("ref_") else BUILDS:
        look = pixelate(figure_data(scene, materials, name, body))
        bodies.append(look["body"])
        kits.append(look["kit"])
        if body is BUILDS[STANDARD]:
            bald = look
    save(np.vstack(bodies), OUT / f"{name}.png")
    save(np.vstack(kits), OUT / f"{name}_kit.png")
    styles = [pixelate(figure_data(scene, materials, name, BUILDS[STANDARD], hair)) for hair in HAIR_STYLES]
    save(np.vstack([hair_layer(name, bald, style) for style in styles]), OUT / f"{name}_hair.png")


def figure_data(scene, materials, name, body, hair=()):
    """Render every frame of one animation, as data."""
    drop = (ORIGIN[1] - FRAME / 2) / PX_PER_M
    placed = []
    for col in range(P.FRAMES):
        mesh = build(P.ANIMATIONS[name](col), body, hair)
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
    return data


# -- Pixels --------------------------------------------------------------------

def pixelate(data):
    """Reduce each SUPER x SUPER block of render data to one pixel.

    The body is in PALETTE's colours. The kit is data for the shader: R = 80 * garment (its
    place in KIT) + 20 * tone + 10, G = how far up the garment and B = how far across, both 0 to
    248 in steps of 8, which keeps the files small."""
    h, w = data.shape[0] // SUPER, data.shape[1] // SUPER
    blocks = data.reshape(h, SUPER, w, SUPER, 4).swapaxes(1, 2).reshape(h, w, -1, 4)
    part = np.where(blocks[..., 3] > 0.5, np.floor(blocks[..., 0]).astype(int) - 1, -1)
    solid = (part >= 0).mean(-1) >= MIN_COVER

    votes = np.stack([(part == p).sum(-1) for p in range(len(PALETTE))], -1)
    winner = votes.argmax(-1)
    chosen = part == winner[..., None]
    count = np.maximum(chosen.sum(-1), 1)

    def mean(values):
        return (values * chosen).sum(-1) / count

    step = np.floor(blocks[..., 1] / 2)
    light = mean(blocks[..., 1] - step * 2)
    depth = mean(blocks[..., 2])
    up = mean(step) / (CLOTH_STEPS - 1)
    across = (mean(blocks[..., 0] % 1.0) - 0.05) / 0.9

    tone = 1 + (light > HIGHLIGHT_ABOVE).astype(int) - (light < SHADOW_BELOW)
    # Where a limb crosses in front of something, darken what is behind it. This is what
    # separates a sleeve from the jersey, or one leg from the other.
    behind = np.zeros_like(solid)
    for dy, dx in ((0, 1), (0, -1), (1, 0), (-1, 0)):
        behind |= shifted(solid, dy, dx) & (depth - shifted(depth, dy, dx) > CREASE)
    tone = np.where(behind, 0, tone)

    colour = PALETTE[winner, tone]
    is_kit = solid & np.isin(winner, KIT)
    edge = ~solid & (shifted(solid, 0, 1) | shifted(solid, 0, -1) | shifted(solid, 1, 0) | shifted(solid, -1, 0))
    body = np.zeros((h, w, 4), dtype=np.uint8)
    body[solid & ~is_kit] = np.dstack([colour, np.full((h, w), 255, np.uint8)])[solid & ~is_kit]
    body[edge] = (*OUTLINE, 255)
    kit = np.zeros_like(body)
    garment = np.zeros_like(winner)
    for index, p in enumerate(KIT):
        garment[winner == p] = index
    cloth = np.dstack([garment * 80 + tone * 20 + 10, np.rint(up * 31) * 8, np.rint(across * 31) * 8,
                       np.full((h, w), 255)]).clip(0, 255).astype(np.uint8)
    kit[is_kit] = cloth[is_kit]
    return {"body": body, "kit": kit, "hair": solid & (winner == HAIR), "edge": edge, "solid": solid}


def hair_layer(name, bald, look):
    """What a hair style adds to the bald figure, cut out around the head of each frame."""
    layer = np.zeros_like(look["body"])
    added = look["hair"] | (look["edge"] & ~bald["solid"] & ~bald["edge"])
    layer[added] = look["body"][added]
    out = np.zeros((HEAD * DIRECTIONS, HEAD * P.FRAMES, 4), dtype=np.uint8)
    kept = 0
    for col in range(P.FRAMES):
        for row in range(DIRECTIONS):
            x, y = head_anchor(P.ANIMATIONS[name](col), row)
            left, top = ORIGIN[0] + x - HEAD // 2, ORIGIN[1] + y - HEAD // 2
            frame = np.pad(layer[row * FRAME:(row + 1) * FRAME, col * FRAME:(col + 1) * FRAME],
                           ((HEAD, HEAD), (HEAD, HEAD), (0, 0)))
            cut = frame[top + HEAD:top + 2 * HEAD, left + HEAD:left + 2 * HEAD]
            out[row * HEAD:(row + 1) * HEAD, col * HEAD:(col + 1) * HEAD] = cut
            kept += (cut[..., 3] > 0).sum()
    if kept != added.sum():
        print(f"WARNING: {name}: {added.sum() - kept} hair pixels fall outside the {HEAD} px head frame")
    return out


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


# -- Anchors ----------------------------------------------------------------

def anchor(pose, direction):
    """Ball centre in frame pixels from ORIGIN, and 1 if it is in front of the body."""
    turn = facing(direction) @ tipped(pose)
    ball = turn @ Vector(pose.ball)
    body = turn @ (Vector(pose.pelvis) + Matrix.Rotation(pose.lean, 3, "Y") @ Vector((0, 0, 0.3)))
    front = (ball - body).dot(Vector((0, -1, 0))) > -0.05
    return round(ball.dot(RIGHT) * PX_PER_M), round(-ball.dot(UP) * PX_PER_M), int(front)


def head_anchor(pose, direction):
    """Middle of the head in frame pixels from ORIGIN."""
    skull = facing(direction) @ tipped(pose) @ head_of(pose)[0]
    return round(skull.dot(RIGHT) * PX_PER_M), round(-skull.dot(UP) * PX_PER_M)


def number_anchor(pose, direction):
    """Middle of the shirt number in frame pixels from ORIGIN, and 1 if the back is on show."""
    pelvis, _torso, spine, _chest, turned = frame_of(pose)
    placed = facing(direction) @ tipped(pose)
    turn = placed.to_3x3()
    outward = turn @ turned @ Vector((-1, 0, 0))
    # Not quite out at the back, so that at an angle it stays clear of the body's edge.
    at = placed @ (pelvis + spine * 0.33 + turned @ Vector((-0.05, 0, 0)))
    on_show = outward.dot(-VIEW) > 0.5 and (turn @ spine).dot(UP) > 0.75
    return round(at.dot(RIGHT) * PX_PER_M), round(-at.dot(UP) * PX_PER_M), int(on_show)


def table(title, comments, tables):
    """GDScript source for tables of points, one per animation, frame and direction."""
    lines = [f"class_name {title}", "extends RefCounted",
             "## GENERATED by tools/sprites/render_player.py. Do not edit by hand.", "##",
             *(f"## {line}" for line in comments),
             "## Index = direction * 8 + frame."]
    for const, kind, entries in tables:
        lines += ["", f"const {const}: Dictionary = {{"]
        for name, point in entries:
            lines.append(f'\t&"{name}": [')
            for d in range(DIRECTIONS):
                row = ", ".join(kind + str(point(P.ANIMATIONS[name](i), d)) for i in range(P.FRAMES))
                lines.append(f"\t\t{row},")
            lines.append("\t],")
        lines.append("}")
    return "\n".join(lines) + "\n"


def write_anchors():
    ANCHORS.write_text(table("PlayerBallAnchors", [
        "Where the held ball sits in each player frame: x and y in frame pixels from the",
        "feet, and z = 1 when the ball is in front of the body, 0 when the body hides it.",
        "Animations with no ball are left out."],
        [("ANCHORS", "Vector3", [(n, anchor) for n, fn in P.ANIMATIONS.items() if fn(0).ball is not None])]))
    BODY_ANCHORS.write_text(table("PlayerBodyAnchors", [
        "Where the middle of the head and of the shirt number are in each frame, in frame",
        "pixels from the feet. For the number, z = 1 when the player's back is on show."],
        [("HEAD", "Vector2i", [(n, head_anchor) for n in P.ANIMATIONS]),
         ("NUMBER", "Vector3i", [(n, number_anchor) for n in P.ANIMATIONS])]))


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
