"""Player animation poses: pure maths, no Blender import.

Each animation is a function of a frame index (0..FRAMES-1) returning a Pose.
Character space is in metres: +X forward, +Y the player's left, +Z up, feet at z = 0.
Hands and feet are placed directly and the elbows and knees are solved from them.
"""
from dataclasses import dataclass, field
from math import cos, pi, radians, sin

FRAMES = 8

# Skeleton lengths (metres).
HIP_HALF = 0.10
SHOULDER_HALF = 0.21
TORSO = 0.50
THIGH = 0.44
SHIN = 0.42
UPPER_ARM = 0.29
FOREARM = 0.27
ANKLE = 0.09
STAND_HIP = 0.90


@dataclass
class Pose:
    pelvis: tuple = (0.0, 0.0, STAND_HIP)
    lean: float = 0.06            # torso pitch, radians, + = forward
    twist: float = 0.0            # shoulder yaw, radians, + = to the player's left
    head: float = 0.0             # extra head pitch, + = looking down
    foot_l: tuple = (0.0, 0.13, ANKLE)
    foot_r: tuple = (0.0, -0.13, ANKLE)
    toe_l: float = 0.0            # foot pitch, radians, + = toes down
    toe_r: float = 0.0
    hand_l: tuple = (0.10, 0.34, 0.92)
    hand_r: tuple = (0.10, -0.34, 0.92)
    ball: tuple | None = None     # ball centre while carried
    roll: float = 0.0             # the whole figure tipped over sideways, radians, + = to their left,
    drop: float = 0.0             # ... about the hips, which come down by this much


def lerp(a, b, t):
    if isinstance(a, tuple):
        return tuple(x + (y - x) * t for x, y in zip(a, b))
    return a + (b - a) * t


def keyed(keys, i):
    """Interpolate a [(frame, value), ...] track with ease in and out."""
    if i <= keys[0][0]:
        return keys[0][1]
    for (fa, va), (fb, vb) in zip(keys, keys[1:]):
        if i <= fb:
            t = (i - fa) / (fb - fa)
            return lerp(va, vb, t * t * (3 - 2 * t))
    return keys[-1][1]


def run_foot(phase, stride=0.42, lift=0.42):
    """One foot over a run cycle: planted for the first 40%, then swung through."""
    phase %= 1.0
    if phase < 0.4:
        t = phase / 0.4
        x = lerp(stride, -stride, t)
        return x, ANKLE + 0.10 * max(0.0, t - 0.6), lerp(-0.25, 0.7, t)
    t = (phase - 0.4) / 0.6
    x = -stride * cos(pi * t)
    # The heel is picked up behind, then the knee drives through.
    z = ANKLE + 0.05 * (1 - t) + lift * sin(pi * t) ** 0.8 * (1.15 - 0.6 * t)
    return x, z, lerp(1.1, -0.25, t)


def run_legs(pose, i, stride=0.42, lift=0.42):
    p = i / FRAMES
    lx, lz, lt = run_foot(p, stride, lift)
    rx, rz, rt = run_foot(p + 0.5, stride, lift)
    pose.foot_l, pose.toe_l = (lx, 0.08, lz), lt
    pose.foot_r, pose.toe_r = (rx, -0.08, rz), rt
    pose.pelvis = (0.0, 0.0, 0.87 + 0.035 * cos(4 * pi * (p - 0.45)))
    pose.lean = 0.22
    return p


def hold(pose, x=0.31, z=1.13, y=0.0):
    """Ball held in both hands in front of the chest."""
    pose.ball = (x, y, z)
    pose.hand_l = (x - 0.02, y + 0.12, z - 0.01)
    pose.hand_r = (x - 0.02, y - 0.12, z - 0.01)
    return pose


def standing(b=0.0):
    return Pose(pelvis=(0, 0, 0.88 + 0.008 * b), lean=0.10,
                foot_l=(0.05, 0.16, ANKLE), foot_r=(-0.05, -0.16, ANKLE),
                hand_l=(0.16, 0.33, 0.98 + 0.015 * b), hand_r=(0.14, -0.33, 0.98 + 0.015 * b))


def idle(i):
    """On their toes, ready to go: a small dip of the knees, with the arms a little behind it. One pixel is
    5 cm, so anything less than that doesn't show."""
    b, late = cos(2 * pi * i / FRAMES), cos(2 * pi * (i - 1) / FRAMES)
    pose = standing()
    pose.pelvis = (0, 0.012 * sin(2 * pi * i / FRAMES), 0.855 + 0.030 * b)
    pose.lean = 0.16 - 0.03 * b
    pose.hand_l = (0.24 - 0.03 * late, 0.32, 1.02 + 0.045 * late)
    pose.hand_r = (0.20 - 0.03 * late, -0.32, 1.02 + 0.045 * late)
    return pose


def run(i):
    pose = Pose()
    p = run_legs(pose, i)
    s = cos(2 * pi * p)               # left foot forward at p = 0
    pose.twist = 0.22 * s
    # The hand in front comes up to the chest and in, and the one behind goes down past the hip. The view is from
    # above, so anything less and the arms look still to somebody in front of them.
    pose.hand_l = (0.10 - 0.34 * s, 0.27 + 0.07 * s, 1.10 - 0.23 * s)
    pose.hand_r = (0.10 + 0.34 * s, -0.27 + 0.07 * s, 1.10 + 0.23 * s)
    return pose


def carry(i):
    pose = standing(sin(2 * pi * i / FRAMES))
    return hold(pose, z=1.11 + 0.008 * sin(2 * pi * i / FRAMES))


def carry_run(i):
    pose = Pose()
    p = run_legs(pose, i)
    pose.twist = 0.10 * cos(2 * pi * p)
    return hold(pose, x=0.36, z=1.13 + 0.02 * cos(4 * pi * p), y=0.04 * cos(2 * pi * p))


def solo(i):
    """Toe-tap: ball dropped onto the right foot and flicked back to the hands."""
    pose = Pose()
    run_legs(pose, i)
    pose.lean = 0.16
    pose.head = 0.35
    ball = keyed([(0, (0.40, -0.04, 1.08)), (3, (0.55, -0.08, 0.50)), (6, (0.42, -0.03, 1.10))], i)
    hands = keyed([(0, 1.06), (2, 0.98), (4, 1.0), (6, 1.08)], i)
    pose.ball = ball
    spread = keyed([(0, 0.12), (3, 0.20), (6, 0.12)], i)
    pose.hand_l = (0.36, spread, hands)
    pose.hand_r = (0.36, -spread - 0.03, hands)
    pose.foot_r = keyed([(0, (-0.36, -0.08, 0.30)), (2, (0.30, -0.08, 0.28)),
                         (3, (0.46, -0.08, 0.37)), (5, (0.36, -0.08, 0.20)),
                         (7, (-0.05, -0.08, 0.10))], i)
    pose.toe_r = keyed([(0, 0.9), (2, 0.1), (3, -0.35), (5, -0.1), (7, 0.1)], i)
    return pose


def bounce(i):
    """One-handed hop of the ball off the ground at the player's right side."""
    pose = Pose()
    run_legs(pose, i)
    pose.head = 0.3
    z = keyed([(0, 1.05), (3, 0.13), (6, 1.02)], i)
    pose.ball = (0.46, -0.14, z)
    pose.hand_r = (0.42, -0.16, max(0.92, min(1.12, z + 0.12)))
    pose.hand_l = keyed([(0, (0.36, 0.08, 1.05)), (3, (0.22, 0.30, 1.05)), (7, (0.36, 0.08, 1.08))], i)
    return pose


def kick(i):
    """Punt from the hands. Frames 0-2 wind up, 3 is contact, 4-7 follow through."""
    pose = Pose()
    pose.pelvis = keyed([(0, (0, 0, 0.88)), (2, (-0.02, 0, 0.85)), (4, (0.06, 0, 0.90)), (7, (0.04, 0, 0.88))], i)
    pose.lean = keyed([(0, 0.12), (2, 0.10), (4, -0.22), (7, 0.08)], i)
    pose.twist = keyed([(0, 0.0), (2, -0.35), (4, 0.35), (7, 0.05)], i)
    pose.head = keyed([(0, 0.2), (3, 0.45), (5, 0.0)], i)
    pose.foot_l = (0.04, 0.10, ANKLE)
    pose.foot_r = keyed([(0, (-0.18, -0.12, 0.13)), (2, (-0.52, -0.14, 0.42)), (3, (0.44, -0.10, 0.30)),
                         (4, (0.72, -0.04, 0.88)), (5, (0.70, -0.02, 0.98)), (7, (0.22, -0.12, 0.16))], i)
    pose.toe_r = keyed([(0, 0.3), (2, 1.3), (3, 0.5), (4, -0.5), (5, -0.8), (7, 0.0)], i)
    pose.hand_l = keyed([(0, (0.30, 0.12, 1.12)), (2, (0.34, 0.20, 1.10)), (4, (0.42, 0.44, 1.28)), (7, (0.16, 0.34, 1.0))], i)
    pose.hand_r = keyed([(0, (0.30, -0.12, 1.12)), (2, (0.36, -0.10, 0.98)), (4, (-0.28, -0.46, 1.18)), (7, (0.10, -0.34, 1.0))], i)
    pose.ball = keyed([(0, (0.32, 0, 1.13)), (2, (0.40, -0.06, 0.98)), (3, (0.54, -0.08, 0.46))], i)
    return pose


def hand_pass(i):
    """Ball on the left palm, struck by the right fist. Frame 3 is contact."""
    pose = Pose(foot_l=(0.26, 0.12, ANKLE), foot_r=(-0.28, -0.12, 0.12), toe_r=0.4)
    pose.pelvis = (0.02, 0, 0.84)
    pose.lean = keyed([(0, 0.15), (3, 0.28), (7, 0.12)], i)
    pose.twist = keyed([(0, -0.1), (2, -0.45), (4, 0.40), (7, 0.05)], i)
    pose.hand_l = keyed([(0, (0.30, 0.10, 1.04)), (3, (0.40, 0.06, 1.02)), (5, (0.24, 0.26, 1.0)), (7, (0.18, 0.30, 1.0))], i)
    pose.hand_r = keyed([(0, (0.16, -0.24, 1.0)), (2, (-0.32, -0.34, 0.98)), (3, (0.28, -0.08, 1.08)),
                         (4, (0.56, 0.00, 1.34)), (7, (0.20, -0.30, 1.04))], i)
    pose.ball = keyed([(0, (0.32, 0.06, 1.17)), (3, (0.44, 0.02, 1.16))], i)
    return pose


def catch(i):
    """Reach for a dropping ball (0-2), take it at frame 3 and draw it to the chest."""
    pose = Pose(foot_l=(0.12, 0.17, ANKLE), foot_r=(-0.12, -0.17, ANKLE))
    lift = keyed([(0, 0.0), (2, 0.16), (3, 0.16), (5, 0.0)], i)
    pose.foot_l = (0.12, 0.15, ANKLE + lift)
    pose.foot_r = (-0.12, -0.15, ANKLE + lift * 1.2)
    pose.toe_l = pose.toe_r = lift * 4
    pose.pelvis = (0, 0, keyed([(0, 0.82), (2, 1.05), (3, 1.05), (5, 0.80), (7, 0.88)], i))
    pose.lean = keyed([(0, 0.15), (2, -0.05), (5, 0.22), (7, 0.10)], i)
    pose.head = keyed([(0, -0.3), (3, -0.5), (6, 0.1)], i)
    ball = keyed([(0, (0.34, 0, 1.45)), (3, (0.30, 0, 2.05)), (6, (0.31, 0, 1.13))], i)
    hold(pose, x=ball[0], z=ball[2])
    return pose


def pickup(i):
    """Stoop for a ball on the ground and bring it up to the chest."""
    down = keyed([(0, 0.6), (1, 1.0), (2, 1.0), (6, 0.0)], i)
    pose = Pose(foot_l=(0.20, 0.15, ANKLE), foot_r=(-0.22, -0.15, ANKLE + 0.05 * down), toe_r=0.7 * down)
    pose.pelvis = (-0.10 * down, 0, 0.88 - 0.36 * down)
    pose.lean = 0.10 + 0.95 * down
    pose.head = 0.2 * down
    hold(pose, x=lerp(0.31, 0.46, down), z=lerp(1.13, 0.16, down))
    return pose


def tackle(i):
    """Front-on lunge, slapping at the ball with the open right hand."""
    out = keyed([(0, 0.0), (1, 0.3), (3, 1.0), (4, 1.0), (7, 0.1)], i)
    pose = Pose(foot_l=(0.05 - 0.40 * out, 0.15, ANKLE + 0.04 * out), toe_l=0.6 * out,
                foot_r=(0.42 * out, -0.13, ANKLE))
    pose.pelvis = (0.04 * out, 0, 0.88 - 0.13 * out)
    pose.lean = 0.12 + 0.42 * out
    pose.twist = keyed([(0, -0.1), (1, -0.4), (3, 0.5), (7, 0.05)], i)
    pose.hand_r = keyed([(0, (0.18, -0.34, 1.0)), (1, (-0.05, -0.50, 1.15)), (3, (0.82, 0.0, 0.98)),
                         (4, (0.80, 0.16, 0.92)), (7, (0.22, -0.32, 0.98))], i)
    pose.hand_l = keyed([(0, (0.16, 0.34, 1.0)), (3, (-0.10, 0.52, 1.10)), (7, (0.16, 0.34, 0.98))], i)
    return pose


def jockey(i):
    """Low, wide containing shuffle with the arms out."""
    p = 2 * pi * i / FRAMES
    s = sin(p)
    return Pose(pelvis=(0, 0, 0.76 + 0.012 * cos(2 * p)), lean=0.34, head=-0.2,
                foot_l=(0.14 + 0.12 * s, 0.24, ANKLE + 0.07 * max(0.0, cos(p))),
                foot_r=(-0.06 - 0.12 * s, -0.24, ANKLE + 0.07 * max(0.0, -cos(p))),
                hand_l=(0.40, 0.46, 1.02 + 0.03 * s), hand_r=(0.40, -0.46, 1.02 - 0.03 * s))


def stunned(i):
    """Bent over, hands on knees, swaying."""
    s = sin(2 * pi * i / FRAMES)
    return Pose(pelvis=(-0.12, 0.025 * s, 0.78), lean=0.80, twist=0.06 * s, head=0.3 + 0.1 * s,
                foot_l=(0.05, 0.19, ANKLE), foot_r=(-0.02, -0.19, ANKLE),
                hand_l=(0.17, 0.21, 0.56), hand_r=(0.12, -0.21, 0.56))


def knocked(i, way):
    """Knocked off their feet (0-3), flat out (4), then back up (5-7). way is 1 to land
    face down along the facing, -1 to land on the back."""
    down = (0.15, 0.55, 0.92, 1.0, 1.0, 0.72, 0.42, 0.12)[i]
    rising = i > 4
    pose = Pose(lean=way * lerp(0.08, 1.52, down if not rising else down ** 0.7))
    pose.head = -0.35 * way * down
    pose.pelvis = (-0.05 * way * down, 0, lerp(0.88, 0.15, down))
    if rising:                    # up over bent legs, pushing off the ground
        pose.lean = way * (0.0, 0.0, 0.0, 0.0, 0.0, 1.15, 0.80, 0.30)[i]
        pose.pelvis = (-0.18 * down * way, 0, (0, 0, 0, 0, 0, 0.36, 0.58, 0.82)[i])
        pose.foot_l = (0.20 * way, 0.16, ANKLE)
        pose.foot_r = (-0.34 * down, -0.16, ANKLE)
        pose.toe_r = 0.8 * down
        reach = lerp(0.12, 0.62 * way, down)
        pose.hand_l = (reach, 0.32, lerp(1.0, 0.08, down))
        pose.hand_r = (reach, -0.32, lerp(1.0, 0.08, down))
        return pose
    trail = -0.84 * way * down
    kick = 0.30 * sin(pi * min(i, 3) / 3)      # the feet come up as the body goes over
    pose.foot_l = (trail, 0.15, ANKLE + kick)
    pose.foot_r = (trail * 0.92, -0.17, ANKLE + kick * 0.6)
    pose.toe_l = pose.toe_r = 1.2 * way * down
    if way > 0:
        hand = (lerp(0.35, 0.80, down), 0.30, lerp(1.25, 0.08, down))
    else:
        hand = (lerp(0.30, -0.42, down), 0.56, lerp(1.35, 0.08, down))
    pose.hand_l = hand
    pose.hand_r = (hand[0], -hand[1], hand[2])
    return pose


def knocked_forward(i):
    return knocked(i, 1)


def knocked_back(i):
    return knocked(i, -1)


def dive(i, side, high):
    """A keeper's dive to one side (1 is their left): pushing off (0), in the air at full stretch
    (2-3), down on their side with the ball held (4), and back up (5-7). `ball` is at the hands."""
    top = 1.15 if high else 1.50
    pose = Pose(roll=side * (0.30, 0.80, top, top + 0.12, 1.55, 1.05, 0.45, 0.10)[i], lean=0.10, head=-0.1)
    pose.drop = ((0.10, 0.02, -0.22, -0.16, 0.70, 0.36, 0.26, 0.08) if high
                 else (0.22, 0.34, 0.42, 0.52, 0.70, 0.36, 0.26, 0.08))[i]
    # Written as if upright: the arms go up past the head and the legs trail.
    reach = (0.45, 0.85, 1.0, 1.0, 0.92, 0.45, 0.15, 0.0)[i]
    up = lerp(1.10, 1.98, reach)
    out = lerp(0.32, 0.10, reach)
    pose.hand_l = (out + 0.02, 0.10 + 0.05 * side, up)
    pose.hand_r = (out + 0.02, -0.10 + 0.05 * side, up)
    pose.ball = (out + 0.10, 0.05 * side, up + 0.05)
    split = (0.10, 0.26, 0.30, 0.22, 0.10, 0.16, 0.10, 0.04)[i]
    bend = (0.12, 0.10, 0.14, 0.10, 0.12, 0.34, 0.26, 0.08)[i]     # the upper knee comes through
    lower = (0.02, 0.10 * side, ANKLE)
    upper = (0.05 + split * 0.6, -0.14 * side, ANKLE + bend)
    pose.foot_l, pose.foot_r = (lower, upper) if side > 0 else (upper, lower)
    pose.toe_l = pose.toe_r = 0.9 * reach
    return pose


def dive_left(i):
    return dive(i, 1, False)


def dive_right(i):
    return dive(i, -1, False)


def dive_high_left(i):
    return dive(i, 1, True)


def dive_high_right(i):
    return dive(i, -1, True)


def block(i):
    """Throwing both arms out at the boot of a kicker, off one leg."""
    out = (0.45, 0.85, 1.0, 1.0, 0.95, 0.6, 0.3, 0.05)[i]
    pose = Pose(pelvis=(0.10 * out, 0, 0.88 - 0.05 * out), lean=0.10 + 0.42 * out, head=-0.35 * out)
    pose.foot_l = (0.40 * out, 0.14, ANKLE + 0.20 * out)
    pose.toe_l = -0.3 * out
    pose.foot_r = (-0.42 * out, -0.15, ANKLE + 0.08 * out)
    pose.toe_r = 0.9 * out
    pose.hand_l = lerp((0.16, 0.33, 0.98), (0.80, 0.17, 1.45), out)
    pose.hand_r = lerp((0.14, -0.33, 0.98), (0.80, -0.17, 1.45), out)
    return pose


def stagger(i, way):
    """Rocked by a tackle and just staying up: hit (0-1), a foot thrown out to save themselves (2-3),
    a second step, low (4-5), and upright again (6-7). way is 1 for a push from behind, -1 from in front."""
    rock = (0.75, 1.0, 0.95, 0.75, 0.50, 0.30, 0.14, 0.04)[i]
    low = (0.03, 0.08, 0.16, 0.20, 0.19, 0.13, 0.06, 0.01)[i]
    pose = Pose(pelvis=(0.10 * way * rock, 0, 0.90 - low), lean=(0.95 if way > 0 else -0.62) * rock + 0.08)
    pose.head = (-0.35 if way > 0 else 0.55) * rock      # the head follows late
    pose.twist = (0.35, 0.50, 0.30, -0.10, -0.25, -0.15, -0.05, 0.0)[i]
    # First the left foot goes out the way they are thrown, then the right comes past it.
    left = keyed([(0, 0.0), (2, 0.52), (4, 0.30), (7, 0.0)], i) * way
    right = keyed([(0, -0.12), (2, -0.34), (3, -0.30), (5, 0.34), (7, 0.0)], i) * way
    pose.foot_l = (left, 0.19, ANKLE + (0.05, 0.16, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0)[i])
    pose.foot_r = (right, -0.19, ANKLE + (0.0, 0.02, 0.05, 0.14, 0.12, 0.0, 0.0, 0.0)[i])
    pose.toe_l = 0.5 * way * (0.4, 0.8, 0.0, 0.0, 0.2, 0.2, 0.0, 0.0)[i]
    pose.toe_r = 0.6 * way * (0.2, 0.6, 0.9, 0.5, 0.0, 0.0, 0.0, 0.0)[i]
    # The arms are left behind by the blow and then flung out wide for balance.
    wide = (0.55, 0.95, 1.0, 0.95, 0.75, 0.45, 0.20, 0.04)[i]
    pose.hand_l = lerp((0.12, 0.34, 0.94), ((0.05 if way > 0 else 0.42), 0.66, 1.42), wide)
    pose.hand_r = lerp((0.12, -0.34, 0.94), ((0.20 if way > 0 else 0.50), -0.64, 1.22), wide)
    return pose


def stagger_forward(i):
    return stagger(i, 1)


def stagger_back(i):
    return stagger(i, -1)


# -- After the whistle -----------------------------------------------------------

def celebrate(i):
    """Jumping on the spot with both fists in the air."""
    up = max(0.0, sin(2 * pi * i / FRAMES))
    dip = max(0.0, -sin(2 * pi * i / FRAMES))
    pose = Pose(pelvis=(0, 0, 0.88 + 0.24 * up - 0.12 * dip), lean=0.02 + 0.14 * dip, head=-0.25)
    pose.foot_l = (-0.10 * up, 0.15, ANKLE + 0.24 * up)
    pose.foot_r = (-0.22 * up, -0.15, ANKLE + 0.28 * up)
    pose.toe_l = pose.toe_r = 0.9 * up
    pose.hand_l = (0.10, 0.34, 1.74 + 0.26 * up - 0.22 * dip)
    pose.hand_r = (0.10, -0.34, 1.74 + 0.26 * up - 0.22 * dip)
    return pose


def dejected(i):
    """Standing with both hands on the head, looking at the ground."""
    s = sin(2 * pi * i / FRAMES)
    return Pose(pelvis=(-0.02, 0.02 * s, 0.87), lean=0.20 + 0.02 * s, twist=0.05 * s, head=0.45,
                foot_l=(0.06, 0.16, ANKLE), foot_r=(-0.05, -0.16, ANKLE),
                hand_l=(0.16, 0.13, 1.63), hand_r=(0.16, -0.13, 1.63))


def applaud(i):
    """Clapping above the head, to the crowd."""
    apart = 0.05 + 0.17 * (0.5 + 0.5 * cos(4 * pi * i / FRAMES))
    return Pose(pelvis=(0, 0, 0.88), lean=0.02, head=-0.1,
                foot_l=(0.05, 0.15, ANKLE), foot_r=(-0.05, -0.15, ANKLE),
                hand_l=(0.22, apart, 1.86), hand_r=(0.22, -apart, 1.86))


def lift(i):
    """Holding a cup up over the head, and shaking it. `ball` marks the cup."""
    s = sin(4 * pi * i / FRAMES)
    high = 1.98 + 0.05 * s
    pose = Pose(pelvis=(0, 0, 0.88 + 0.02 * s), lean=-0.06, head=-0.35,
                foot_l=(0.06, 0.18, ANKLE), foot_r=(-0.06, -0.18, ANKLE))
    pose.hand_l = (0.08, 0.17, high - 0.06)
    pose.hand_r = (0.08, -0.17, high - 0.06)
    pose.ball = (0.08, 0.0, high + 0.08)
    return pose


def walk(i):
    """Walking, for whoever has no reason to run."""
    pose = Pose()
    p = run_legs(pose, i, stride=0.24, lift=0.10)
    s = cos(2 * pi * p)
    pose.pelvis = (0.0, 0.0, 0.88 + 0.015 * cos(4 * pi * (p - 0.45)))
    pose.lean = 0.06
    pose.twist = 0.10 * s
    pose.hand_l = (0.06 - 0.20 * s, 0.29, 0.94 - 0.03 * s)
    pose.hand_r = (0.06 + 0.20 * s, -0.29, 0.94 + 0.03 * s)
    return pose


def march(i):
    """In a band: walking upright and playing something held in front. `ball` marks it."""
    pose = walk(i)
    pose.lean = 0.0
    pose.twist = 0.0
    return hold(pose, x=0.30, z=1.16)


# -- The referee ----------------------------------------------------------------
# Animations named ref_* are drawn in the referee's strip (see render_player.py).

def ref_idle(i):
    pose = standing(sin(2 * pi * i / FRAMES))
    pose.lean = 0.04
    pose.hand_l = (0.02, 0.27, 0.88)
    pose.hand_r = (0.02, -0.27, 0.88)
    return pose


def ref_run(i):
    return run(i)


def ref_advantage(i):
    """Running on with one arm straight up: play goes on."""
    pose = run(i)
    pose.lean = 0.10
    pose.hand_r = (0.06, -0.20, 1.98)
    return pose


def ref_free(i):
    """Whistle to the mouth (0-2), then the arm out along the way the free goes."""
    pose = Pose(lean=0.02, foot_l=(0.05, 0.16, ANKLE), foot_r=(-0.05, -0.16, ANKLE))
    pose.hand_l = keyed([(0, (0.02, 0.27, 0.90)), (2, (0.19, 0.03, 1.52)), (5, (0.19, 0.03, 1.52)),
                         (7, (0.04, 0.27, 0.90))], i)
    pose.hand_r = keyed([(0, (0.02, -0.27, 0.90)), (2, (0.30, -0.30, 1.25)), (4, (0.76, -0.22, 1.46))], i)
    return pose


def ref_card(i):
    """A card out of the pocket and held up. `ball` marks the card."""
    pose = Pose(lean=0.0, foot_l=(0.05, 0.16, ANKLE), foot_r=(-0.05, -0.16, ANKLE))
    pose.hand_l = (0.02, 0.27, 0.90)
    pose.hand_r = keyed([(0, (0.14, -0.10, 1.20)), (1, (0.16, -0.08, 1.22)), (4, (0.24, -0.26, 1.92))], i)
    pose.ball = (pose.hand_r[0], pose.hand_r[1], pose.hand_r[2] + 0.10)
    return pose


# Row order here is the order the sheets are written in; one sheet per animation.
ANIMATIONS = {f.__name__: f for f in (
    idle, run, carry, carry_run, solo, bounce, kick, hand_pass, catch, pickup, tackle, jockey, stunned,
    knocked_forward, knocked_back, celebrate, dejected, applaud, lift, walk, march,
    dive_left, dive_right, dive_high_left, dive_high_right, block,
    stagger_forward, stagger_back, ref_idle, ref_run, ref_advantage, ref_free, ref_card)}
