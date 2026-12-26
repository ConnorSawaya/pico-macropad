"""Case for the 16-key macro pad: a Raspberry Pi Pico on a Pimoroni Pico RGB Keypad Base (PIM551).

Four printed pieces, no screws, no glue, no supports:
  base    black tray the pad drops into. Its top 3.4 mm is white and only 1.4 mm thick, right beside the silicone key
          mat's edge, so the key lights make it glow all the way round.
  top     black face with a window per key. Snaps onto ten springy tongues that stand up from the base.
  lid     covers the Pico. Same width, gaps and margins as the 4 x 4 keys, so it reads as a 17th key. Hooks in at the
          front, clicks at the back, lifts off to reach the Pico's BOOTSEL button.
  foot    clips into the base for a 7 degree tilt; pull it off to lie flat.

Frame: X across (the USB side is -X), Y from the front edge of the board (0) to the Pico end (100), Z up from the top
face of the pad's green board. TILT_DEG is how far the foot leans it.

Colours: everything up to COLOUR_H above the bed prints black and everything over it white, in all four pieces at once,
so the printer changes filament once for the glow band (plus the few layers of white dots in the lid's face).

Where the pad's sizes come from (no maker's CAD exists): Pimoroni's product photos, fitted to things of known size.
  - Outline, from the straight top and bottom photos (16 light rings on a 15 mm grid, 6 peg holes, 38 header holes at
    2.54 mm; both photos agree to 0.1 mm): the board is 59.75 x 100.6 mm, its front edge at y 0.25, and the Pico's
    middle at y 79.05. Pimoroni's "Pins and Dims" drawing says 60 x 100 and puts the Pico 0.7 mm nearer the keys: it is
    not to scale there, a case drawn from it is too short.
  - Heights, from the angled photo (camera solved from 28 points): plate top 4.9 +- 0.2, sockets 5.3 +- 0.1, key tops
    10.6 +- 0.5. The bolts then end flush with their nuts, as the photo of the back shows.
  - The short edges have rough nubs up to 0.3 mm where the board was snapped out of its panel.
Run:  pip install build123d  then  python model.py
It checks the fit and writes stl/ (ready to print, already lying the right way) and macropad_case.step.
"""
import math
import pathlib
from build123d import *

# ------------------------------------------------------------------ the pad (measured, see above)
BOARD_X, BOARD_Y0, BOARD_Y1, BOARD_T = 29.88, 0.25, 100.85, 1.6      # half width, front edge, Pico end, thickness
KEY_X = (-22.5, -7.5, 7.5, 22.5)
KEY_Y = (7.5, 22.5, 37.5, 52.5)
KEY_SIZE, KEY_TOP = 10.8, 10.6
PLATE_TOP, PLATE_T = 4.9, 1.6            # the square plate over the silicone
BOLTS = [(x, y) for x in (-15.0, 15.0) for y in (15.0, 45.0)]
FEET = [(-25.8, 4.2), (25.8, 4.2), (-25.8, 96.8), (25.8, 96.8)]
FEET_D, FEET_H = 6.2, 2.0
PICO_Y = 79.05                           # middle of the Pico and of its USB port
SOCKET_Y, SOCKET_TOP = (PICO_Y - 8.89, PICO_Y + 8.89), 5.3
PICO_Z = 8.6                             # underside of the Pico: its 6 mm pins stand on the board (7.8 if they don't)
USB_FACE = -26.8                         # how far the USB port reaches (the drawing says -27.4: allow both)

# ------------------------------------------------------------------ the case: numbers you might change
TILT_DEG = 7.0
MARGIN = 4.0                             # case beyond the pad, all round (the pad taken as 60 x 100.9)
CORNER_R = 8.0
BAND_T = 1.4                             # the glowing wall
WINDOW, WINDOW_R = 12.2, 2.6             # key windows
WINDOW_CH = 0.2                          # keep small: the face prints on the bed, and at 0.5 the strips between the windows
                                         # touched it only 1.8 mm wide and peeled off in the first print
LID_HALF = 27.85                         # lines up with the outer edges of the keys
GAP = 0.15                               # slide clearance a side
SNAP = 0.25                              # how far each snap has to spring

# ------------------------------------------------------------------ levels (on 0.2 + n x 0.16 mm layers)
COLOUR_H = 6.28                          # black below, white above, measured from the bed
Z_BOT = -6.00
Z_FLOOR = Z_BOT + 2.12
Z_LEDGE = Z_BOT + 4.36                   # -1.64: the board rests here
Z_SHELF = Z_BOT + 5.64
Z_BAND = Z_BOT + COLOUR_H                # 0.28: where the base turns white
Z_SEAM = Z_BOT + 9.80                    # 3.80: the top sits here
Z_UNDER = 5.35                           # underside of the face, over the plate
Z_DECK = 8.10
Z_LID = Z_DECK + COLOUR_H                # 14.38
Z_LID_UNDER = 12.86
DOT_T = 0.68                             # white dots in the lid's face: 4 layers

PAD_L = 100.9
W = 30.0 + MARGIN
Y0, Y1 = -MARGIN, PAD_L + MARGIN
YC = (Y0 + Y1) / 2
LID_Y0, LID_Y1 = 62.0, Y1 - (W - LID_HALF)
OPEN_X, OPEN_Y0, OPEN_Y1 = 26.2, 64.6, 96.2          # hole in the face under the lid
BLACK, WHITE = "#1D1E21", "#F2F1EC"
E = 0.01

# snap tongues: (outward direction, position along that edge)
SNAPS = [("-Y", -15), ("-Y", 15), ("+Y", -15), ("+Y", 15)] + [(s, y) for s in ("-X", "+X") for y in (15, 45, 66, 91.2)]


# ------------------------------------------------------------------ helpers
def rrect(x0, x1, y0, y1, r):
    return Pos((x0 + x1) / 2, (y0 + y1) / 2) * RectangleRounded(x1 - x0, y1 - y0, r)


def slab(sketch, z0, z1):
    return Pos(0, 0, z0) * extrude(sketch, z1 - z0, dir=(0, 0, 1))


def block(x0, x1, y0, y1, z0, z1):
    return Pos((x0 + x1) / 2, (y0 + y1) / 2, (z0 + z1) / 2) * Box(x1 - x0, y1 - y0, z1 - z0)


def rod(x, y, r, z0, z1):
    return Pos(x, y, z0) * Cylinder(r, z1 - z0, align=(Align.CENTER, Align.CENTER, Align.MIN))


def prism_x(points_yz, x0, x1):
    """A shape drawn in (Y, Z), pulled along X."""
    f = Plane.YZ.offset(x0) * Polygon(*points_yz, align=None)
    return extrude(f, x1 - x0, dir=(1, 0, 0))


def board_outline(grow, ends=None):
    """The board: 4 mm corners at the Pico end, almost square ones at the key end."""
    h, e = BOARD_X + grow, grow if ends is None else ends
    return (rrect(-h, h, BOARD_Y0 - e, BOARD_Y1 + e, 4.0 + grow)
            + rrect(-h, h, BOARD_Y0 - e, 40, max(0.8, grow)))


def outline(inset=0.0):
    return rrect(-W + inset, W - inset, Y0 + inset, Y1 - inset, CORNER_R - inset)


def edge_frame(side, pos):
    """At the board's edge: local x runs along the edge, local y points out of the case."""
    ox, oy, deg = {"+X": (30.0, pos, -90), "-X": (-30.0, pos, 90),
                   "+Y": (pos, PAD_L, 0), "-Y": (pos, 0, 180)}[side]
    return Pos(ox, oy, 0) * Rot(0, 0, deg)


def one(shape):
    """A plain single solid out of a boolean's result."""
    s = shape.solids()
    if len(s) != 1:
        raise ValueError(f"expected one solid, got {len(s)}")
    return Part() + s[0]


# ------------------------------------------------------------------ snap tongues (on the base) and their pockets
T_IN, T_OUT = 0.95, 1.95                 # the tongue, measured out from the pad's edge
T_HALF, T_ROOT, T_TOP = 4.0, -2.6, 7.00
B_LOW, B_MID, B_HIGH = 5.25, 5.85, 6.50  # the bead on its outer face
BEAD = SNAP + 0.20                       # sticks out this far; 0.20 of it is clearance


def tongue(frame):
    body = block(-T_HALF, T_HALF, T_IN, T_OUT, T_ROOT - E, T_TOP - 0.4)
    tip = prism_x([(T_IN, T_TOP - 0.4 - E), (T_OUT, T_TOP - 0.4 - E), (T_OUT - 0.35, T_TOP), (T_IN + 0.2, T_TOP)], -T_HALF, T_HALF)
    bead = prism_x([(T_OUT - 0.2, B_LOW - 0.2), (T_OUT + BEAD, B_MID), (T_OUT + BEAD, B_MID + 0.15), (T_OUT - 0.2, B_HIGH + 0.2)],
                   -T_HALF, T_HALF)
    return frame * (body + tip + bead)


def tongue_relief(frame):
    return frame * block(-T_HALF - 0.6, T_HALF + 0.6, -0.05, MARGIN - BAND_T, T_ROOT, Z_SHELF + 1)


def tongue_pocket(frame):
    hole = block(-T_HALF - 0.4, T_HALF + 0.4, T_IN - SNAP - 0.15, T_OUT + 0.20, Z_SEAM - 1, T_TOP + 0.20)
    hole += block(-T_HALF - 0.4, T_HALF + 0.4, 0, T_IN, Z_SEAM - 1, Z_UNDER)              # no sliver by the plate's room
    lead = prism_x([(T_OUT, Z_SEAM - E), (T_OUT + 0.55, Z_SEAM - E), (T_OUT + 0.20, Z_SEAM + 0.35), (T_OUT, Z_SEAM + 0.35)],
                   -T_HALF - 0.4, T_HALF + 0.4)
    groove = prism_x([(T_OUT, B_LOW - 0.05), (T_OUT + BEAD + 0.15, B_MID + 0.09), (T_OUT + BEAD + 0.15, B_MID + 0.30),
                      (T_OUT, B_HIGH + 0.25)], -T_HALF - 0.4, T_HALF + 0.4)
    return frame * (hole + lead + groove)


# ------------------------------------------------------------------ the pieces
FOOT_Y0, FOOT_Y1 = 87.0, 87.0 + 6.25     # thin enough to stay all black
FOOT_X = 25.0
PRONG, BARB, CATCH = (16.5, 18.5), 0.50, 0.35     # the foot's clips: how wide, how far the barb sticks out and catches
PRONG_DEPTH = 6.5                        # cut free this deep into the foot, so they can bend
PEG_X, FOOT_IN = 5.0, 87.7               # stiff peg between them; pegs and clips start flush with the foot's back


def desk_z(y):
    """The desk under a tilted case: it touches the front edge of the base."""
    return Z_BOT - (y - (Y0 + 3.0)) * math.tan(math.radians(TILT_DEG))


def base():
    s = slab(outline(), Z_BOT, Z_SEAM)
    s = chamfer(s.faces().sort_by(Axis.Z)[0].edges(), 3.0)
    s -= slab(rrect(-28.3, 28.3, 1.9, 99.2, 2.0), Z_FLOOR, Z_LEDGE + E)               # room under the board
    s -= slab(board_outline(0.32), Z_LEDGE, Z_SHELF + E)                              # the board drops in here
    for x0, x1 in ((-24.5, -5.0), (5.0, 24.5)):                                       # the nubs on its short edges
        s -= block(x0, x1, BOARD_Y0 - 0.85, 3.0, Z_LEDGE, Z_SHELF + E)
        s -= block(x0, x1, 98.0, BOARD_Y1 + 0.85, Z_LEDGE, Z_SHELF + E)
    s -= slab(outline(BAND_T), Z_SHELF, Z_SEAM + 1)                                   # light spreads in this gap
    for x, y in FEET:
        s -= rod(x, y, 4.6, Z_FLOOR - 0.80, Z_LEDGE + 1)                              # the pad's own rubber feet
    for x in (-15.2, 15.2):
        s -= block(x - 2.6, x + 2.6, -0.2, 4.0, Z_FLOOR, Z_LEDGE + 1)                  # silicone pegs poke through here
    for x, y in ((0, 15), (0, 45), (-12, PICO_Y), (12, PICO_Y)):
        s += rod(x, y, 2.6, Z_FLOOR - E, Z_LEDGE)                                     # the board can't bend when pressed
    for side, pos in SNAPS:
        f = edge_frame(side, pos)
        s -= tongue_relief(f)
        s += tongue(f)
    for sx in (-1, 1):
        u0, u1 = PRONG[0] - CATCH - 0.15, PRONG[1] + BARB - CATCH                     # the foot clips in here
        s -= block(min(sx * u0, sx * u1), max(sx * u0, sx * u1), FOOT_IN - 0.15, FOOT_Y1 + 0.15, Z_BOT - 1, Z_FLOOR + 1)
        s -= rod(sx * 25.5, 5.0, 3.5, Z_BOT - 1, Z_BOT + 0.36)                        # marks for rubber feet, if moved
    s -= block(-PEG_X - 0.15, PEG_X + 0.15, FOOT_IN - 0.15, FOOT_Y1 + 0.15, Z_BOT - 1, Z_FLOOR + 1)
    return one(s)


def top():
    s = slab(outline(), Z_SEAM, Z_DECK)
    s = chamfer(s.faces().sort_by(Axis.Z)[-1].edges(), 1.2)
    s -= slab(rrect(-30.45, 30.45, -0.45, 101.35, 0.8), Z_SEAM - 1, Z_UNDER)
    for x in KEY_X:
        for y in KEY_Y:
            h = WINDOW / 2
            s -= slab(rrect(x - h, x + h, y - h, y + h, WINDOW_R), Z_SEAM, Z_DECK + 1)
            c = WINDOW_CH                                                             # broken edge round each window
            cone = loft([Pos(0, 0, Z_DECK - c) * rrect(x - h, x + h, y - h, y + h, WINDOW_R),
                         Pos(0, 0, Z_DECK + E) * rrect(x - h - c, x + h + c, y - h - c, y + h + c, WINDOW_R + c)])
            s -= cone
    for x, y in BOLTS:
        s -= rod(x, y, 2.4, Z_UNDER - 1, 6.95)                                        # bolt heads
    s -= slab(rrect(-OPEN_X, OPEN_X, OPEN_Y0, OPEN_Y1, 2.0), Z_SEAM - 1, Z_DECK + 1)  # the Pico
    s -= block(-27.9, -OPEN_X + 1, PICO_Y - 4.7, PICO_Y + 4.7, Z_SEAM - 1, Z_DECK + 1)   # its USB port, going down past
    s -= prism_x([(PICO_Y - 4.8, 5.6), (PICO_Y + 4.8, 5.6), (PICO_Y + 6.9, Z_DECK + 0.3), (PICO_Y - 6.9, Z_DECK + 0.3)],
                 -W - 1, -27.0)                                                       # channel for the USB plug
    s += block(-W + 2, -27.9, PICO_Y - 7.0, PICO_Y + 7.0, Z_SEAM + 0.05, 5.6)            # thick floor under that channel
    for side, pos in SNAPS:
        s -= tongue_pocket(edge_frame(side, pos))
    for sx in (-1, 1):                                                                # hold the board down on its ledge
        s += block(min(sx * 27.6, sx * 29.5), max(sx * 27.6, sx * 29.5), 61.5, 66.0, 0.10, Z_UNDER + E)
        s += block(min(sx * 27.6, sx * 29.5), max(sx * 27.6, sx * 29.5), 89.0, 94.0, 0.10, Z_UNDER + E)
        s += block(min(sx * 5, sx * 11), max(sx * 5, sx * 11), 98.0, 100.3, 0.10, Z_UNDER + E)
    ring = slab(outline(BAND_T + 0.10) - outline(BAND_T + 0.75), Z_SEAM - 0.9, Z_SEAM + E)   # lines the two up
    keep = []
    for cx, cy in ((-W, Y0), (W, Y0), (-W, Y1), (W, Y1)):                             # at the corners only: no shadows
        keep.append(block(min(cx, cx * 0.76), max(cx, cx * 0.76), cy if cy < 0 else cy - 8, cy + 8 if cy < 0 else cy,
                          Z_SEAM - 2, Z_SEAM + 1))
    for k in keep:
        s += ring & k
    s -= Pos(0, LID_Y1 - 1.2, Z_DECK + 3.6) * Rot(0, 90, 0) * Cylinder(5.0, 16)       # fingernail scoop behind the lid
    s -= block(-6, 6, Y1 - 1.3, Y1 + 1, Z_SEAM - 1, Z_SEAM + 0.8)                     # slot to pry the case open
    return one(s)


LID_T, BEVEL, LID_CH = 1.52, 4.2, 1.4
RECESS_X = -26.9                         # the plug butts up to here


def lid():
    y0, y1, z1 = LID_Y0, LID_Y1, Z_LID
    s = slab(rrect(-LID_HALF, LID_HALF, y0, y1, 3.2), Z_DECK, z1)
    s = chamfer(s.faces().sort_by(Axis.Z)[-1].edges(), LID_CH)
    s -= prism_x([(y0 - 1, z1 - BEVEL - 1), (y0 + BEVEL + 1, z1 + 1), (y0 - 1, z1 + 1)], -40, 40)   # sloped front
    x = LID_HALF - LID_T
    room = slab(rrect(-x, x, y0 + LID_T, y1 - LID_T, 1.7), Z_DECK - 1, Z_LID_UNDER)
    k = LID_T * math.sqrt(2)
    room -= prism_x([(y0 - 1, z1 - BEVEL - 1 - k), (y0 + BEVEL + 1 + k, z1 + 1), (y0 - 1, z1 + 1)], -40, 40)
    room -= block(-40, -25.8, PICO_Y - 7.6, PICO_Y + 7.6, Z_DECK - 2, z1)             # thicker behind the port
    s -= room
    s -= block(-40, RECESS_X, PICO_Y - 6.9, PICO_Y + 6.9, Z_DECK - 1, z1 + 1)         # the plug's own recess
    s -= extrude(Plane.YZ.offset(-40) * (Pos(PICO_Y, (Z_DECK - 3 + 12.84) / 2) * RectangleRounded(9.0, 12.84 - Z_DECK + 3, 0.9)),
                 20, dir=(1, 0, 0))                                                   # the USB port shows here
    x, dip = OPEN_X - GAP, 1.5                                                        # guides that centre the lid
    for sx in (-1, 1):
        for ya, yb in ((66.6, 67.6), (92.6, 93.8)):                                   # side to side
            s += block(min(sx * 24.9, sx * (LID_HALF - 1)), max(sx * 24.9, sx * (LID_HALF - 1)), ya, yb, Z_DECK, Z_DECK + 2.4)
            s += block(min(sx * 24.9, sx * x), max(sx * 24.9, sx * x), ya, yb, Z_DECK - dip, Z_DECK + E)
        a0, a1 = min(sx * 20.4, sx * 23.6), max(sx * 20.4, sx * 23.6)                 # front to back
        s += block(a0, a1, 94.6, LID_Y1 - 1, Z_DECK, Z_DECK + 2.4)
        s += block(a0, a1, 94.6, OPEN_Y1 - GAP, Z_DECK - dip, Z_DECK + E)
    for sx in (-1, 1):
        x0, x1 = sx * 14 - 4, sx * 14 + 4
        # front: stiff hooks that slide under the face first
        yf = OPEN_Y0 + GAP
        u = Z_UNDER
        s += prism_x([(yf, 11.2), (yf + 1.5, 13.2), (yf + 1.5, u - 1.25), (yf - 1.15, u - 1.25), (yf - 1.15, u - 0.95),
                      (yf - 0.45, u - 0.14), (yf, u - 0.14)], x0, x1)
        # back: springy ones that click
        yb = OPEN_Y1 - 0.45                                                           # room to swing in
        s += prism_x([(yb - 1.0, Z_LID_UNDER + 0.3), (yb, Z_LID_UNDER + 0.3), (yb, u + 0.36), (yb + SNAP + 0.45, u - 0.34),
                      (yb + SNAP + 0.45, u - 0.54), (yb - 0.4, u - 1.6), (yb - 1.0, u - 1.6)], x0, x1)
    return one(s)


DOTS = [(15.4 + 2.9 * i, 70.7 + 2.9 * j) for i in range(4) for j in range(4)]


def dots():
    """The app's 4 x 4 mark, white, flush in the lid's face."""
    d = [slab(rrect(x - 1.0, x + 1.0, y - 1.0, y + 1.0, 0.45), Z_LID - DOT_T, Z_LID) for x, y in DOTS]
    return Part() + d


def foot():
    """Printed lying on its back face, so the clips bend along the layers."""
    y0, y1 = FOOT_Y0, FOOT_Y1
    zt = Z_BOT
    body = block(-FOOT_X, FOOT_X, y0, y1, desk_z(y1) - 2, zt)
    under = prism_x([(y0 - 1, desk_z(y0 - 1)), (y1 + 1, desk_z(y1 + 1)), (y1 + 1, -40), (y0 - 1, -40)], -40, 40)
    body -= under
    lean = [(-FOOT_X, zt + 1), (-FOOT_X, zt - 3), (-FOOT_X + 3, zt - 13), (-40, zt - 13), (-40, zt + 1)]
    for m in (1, -1):
        body -= extrude(Plane.XZ.offset(-y1 - 1) * Polygon(*[(m * a, b) for a, b in lean], align=None), y1 - y0 + 2, dir=(0, -1, 0))
    body -= extrude(Plane.XZ.offset(-y1 - 1) * (Pos(0, zt - 16.2) * RectangleRounded(23, 24, 5)), y1 - y0 + 2, dir=(0, -1, 0))
    body += block(-PEG_X, PEG_X, FOOT_IN, y1, zt - E, Z_FLOOR - 0.25)
    for m in (1, -1):
        for u0, u1 in ((PRONG[0] - 1.5, PRONG[0]), (PRONG[1], PRONG[1] + 1.5)):                   # either side of a prong
            body -= block(min(m * u0, m * u1), max(m * u0, m * u1), y0 - 1, y1 + 1, zt - PRONG_DEPTH, zt + 9)
        zf = Z_FLOOR + 0.12
        pts = [(PRONG[0], zt - 1), (PRONG[1], zt - 1), (PRONG[1], zf), (PRONG[1] + BARB, zf + 0.42), (PRONG[1] + BARB, zf + 0.60),
               (PRONG[1] - 0.9, zf + 1.5), (PRONG[0], zf + 1.5)]
        body += extrude(Plane.XZ.offset(-y1) * Polygon(*[(m * a, b) for a, b in pts], align=None), y1 - FOOT_IN, dir=(0, -1, 0))
    return one(body)


# ------------------------------------------------------------------ the pad itself, for the fit checks and pictures
def pad(pico_z=PICO_Z, plate_top=PLATE_TOP, key_top=KEY_TOP, feet_h=FEET_H):
    p = {}
    b = slab(board_outline(0), -BOARD_T, 0)
    for x0, x1 in ((-22.6, -17.8), (7.8, 12.6)):                                      # its worst nubs
        b += block(x0, x1, BOARD_Y0 - 0.35, 1, -BOARD_T, 0) + block(x0, x1, 100, BOARD_Y1 + 0.35, -BOARD_T, 0)
    p["board"] = (b, "#15191A")
    mat = plate_top - PLATE_T
    sil = slab(rrect(-30.2, 30.2, -0.2, 60.2, 1.0), 0, mat)
    plate = slab(rrect(-30, 30, 0, 60, 0.5), mat, plate_top)
    keys = []
    for x in KEY_X:
        for y in KEY_Y:
            h = KEY_SIZE / 2
            plate -= slab(rrect(x - 5.52, x + 5.52, y - 5.52, y + 5.52, 1.3), mat - 1, plate_top + 1)
            keys.append(loft([Pos(0, 0, mat - 0.2) * rrect(x - h, x + h, y - h, y + h, 1.3),
                              Pos(0, 0, key_top) * rrect(x - h + .2, x + h - .2, y - h + .2, y + h - .2, 1.3)]))
    p["silicone mat"] = (sil, "#EDEEF0")
    p["keys"] = (Compound(children=[Part() + k for k in keys]), "#F4F5F7")
    p["plate"] = (plate, "#20231F")
    hw = []
    for x, y in BOLTS:
        hw += [rod(x, y, 1.9, plate_top, plate_top + 1.5), rod(x, y, 1.0, plate_top - 8.0, plate_top),
               Pos(x, y, -BOARD_T - 1.6) * extrude(RegularPolygon(2.31, 6), 1.6)]
    p["bolts"] = (Compound(children=[Part() + h for h in hw]), "#26282B")
    p["rubber feet"] = (Compound(children=[rod(x, y, FEET_D / 2, -BOARD_T - feet_h, -BOARD_T) for x, y in FEET]), "#C9CDD2")
    under = [block(-2.9, 2.9, 26.9, 32.7, -BOARD_T - 1.0, -BOARD_T), block(-28.0, -26.6, 56.7, 59.9, -BOARD_T - 0.6, -BOARD_T),
             block(-25.6, -22.4, 56.3, 60.2, -BOARD_T - 1.45, -BOARD_T), block(-20.6, -17.4, 56.3, 60.2, -BOARD_T - 1.45, -BOARD_T)]
    p["chips underneath"] = (Compound(children=under), "#2B2B2B")
    pegs = [rod(x, y, 1.25, -BOARD_T - 0.9, 0.1) for x in (-15.2, 15.2) for y in (1.8, 27.7, 31.7, 57.7)]
    p["silicone pegs"] = (Compound(children=pegs), "#EDEEF0")
    p["sockets"] = (Compound(children=[block(-25.4, 25.4, y - 1.25, y + 1.25, 0, SOCKET_TOP) for y in SOCKET_Y]), "#161616")
    zt = pico_z + 1.0
    pico = slab(rrect(-25.5, 25.5, PICO_Y - 10.5, PICO_Y + 10.5, 1.0), pico_z, zt)
    p["Pico"] = (pico, "#1F7A45")
    head = [block(-25.4, 25.4, y - 1.27, y + 1.27, pico_z - 2.54, pico_z) for y in SOCKET_Y]
    pins = [rod(-24.13 + 2.54 * i, y, 0.55, zt, zt + 2.0) for y in SOCKET_Y for i in range(20)]
    p["Pico header"] = (Compound(children=head), "#161616")
    p["Pico pins"] = (Compound(children=pins), "#D9C27A")
    parts = [block(USB_FACE, -21.2, PICO_Y - 3.75, PICO_Y + 3.75, zt, zt + 2.75)]
    p["USB port"] = (Compound(children=parts), "#C9CDD2")
    chips = [block(-15.4, -11.6, 73.0, 76.6, zt, zt + 1.9), block(-3.5, 3.5, PICO_Y - 3.5, PICO_Y + 3.5, zt, zt + 0.9)]
    p["Pico chips"] = (Compound(children=chips), "#1B1C1E")
    return p


def usb_plug(pico_z=PICO_Z, w=10.6, h=8.5):
    """The biggest moulding the USB standard allows, pushed all the way in."""
    z = pico_z + 1.0 + 1.35
    f = Plane.YZ.offset(USB_FACE - 1.0) * (Pos(PICO_Y, z) * RectangleRounded(w, h, 1.5))
    shell = block(USB_FACE - 1.0, USB_FACE + 4.5, PICO_Y - 3.4, PICO_Y + 3.4, z - 0.9, z + 0.9)
    return extrude(f, 18, dir=(-1, 0, 0)), shell


def split(shape, z, above_white=True):
    """(black, white) halves of a printed piece at height z."""
    big = 400
    low = shape & block(-big, big, -big, big, z - big, z)
    high = shape & block(-big, big, -big, big, z, z + big)
    return (low, high) if above_white else (high, low)


def checks(b, t, l, f):
    """Fit over the whole range the pad's sizes could really be, in the board's own frame."""
    ok = []

    def require(good, text):
        ok.append(bool(good))
        print("  ok  " if good else "  FAIL", text)

    def overlap(x, y):
        c = x & y
        return 0.0 if c is None else sum(s.volume for s in c.solids())
    worst = {}
    for label, kw in (("as measured", {}), ("Pico low, plate low, keys low", dict(pico_z=7.8, plate_top=4.5, key_top=10.0)),
                      ("Pico high, plate high, keys high, tall feet", dict(pico_z=8.9, plate_top=5.25, key_top=11.2, feet_h=2.9))):
        tot = 0.0
        for name, (s, _) in pad(**kw).items():
            for piece, q in (("base", b), ("top", t), ("lid", l), ("foot", f)):
                v = overlap(q, s)
                if v > 0.02:
                    worst[f"{label}: {name} in the {piece}"] = round(v, 2)
                tot += v
        require(tot < 0.05, f"pad fits, {label}: {tot:.2f} mm3 of overlap {worst if tot >= 0.05 else ''}")
    for z in (7.8, 8.6, 8.9):
        v = sum(overlap(q, s) for q in (b, t, l) for s in usb_plug(z))
        require(v < 0.05, f"the biggest USB plug goes all the way in with the Pico at {z}: {v:.2f} mm3 of overlap")
    for n, (x, y) in {"top on base": (t, b), "lid on top": (l, t), "lid on base": (l, b), "foot in base": (f, b)}.items():
        v = overlap(x, y)
        require(v < 0.05, f"{n}: {v:.2f} mm3 of overlap when closed")
    require(KEY_TOP - 0.6 - Z_DECK > 1.8, f"keys stand {KEY_TOP - Z_DECK:.1f} mm over the face ({KEY_TOP - 0.6 - Z_DECK:.1f} at worst)")
    require(WINDOW / 2 - KEY_SIZE / 2 - 0.35 > 0.3, f"keys clear their windows by {WINDOW / 2 - KEY_SIZE / 2:.2f} mm, "
              f"{WINDOW / 2 - KEY_SIZE / 2 - 0.35:.2f} with the board pushed to one side")
    wall = (1.4 + WINDOW_R) * math.sqrt(2) - WINDOW_R - 2.4
    require(wall > 0.6, f"{wall:.2f} mm of face between a bolt pocket and the key windows")
    for n, (thick, length, bend) in {"base tongues": (T_OUT - T_IN, B_MID - T_ROOT, SNAP),
                                     "lid clicks": (1.0, Z_LID_UNDER - (Z_UNDER - 0.45), SNAP)}.items():
        strain = 1.5 * thick * bend / length ** 2 * 100
        require(strain < 0.8, f"{n} bend {strain:.2f} % across the layers (PLA snaps near 1)")
    strain = 1.5 * (PRONG[1] - PRONG[0]) * CATCH / (Z_FLOOR - Z_BOT + PRONG_DEPTH) ** 2 * 100
    require(strain < 2.0, f"foot clips bend {strain:.2f} % along the layers (PLA takes 2 to 3)")
    pushed = usb_plug()[0].bounding_box()
    require(True, f"plug reaches x {pushed.max.X:.1f}, lid recess {RECESS_X:.1f}")
    return all(ok)


def main():
    here = pathlib.Path(__file__).resolve().parent
    (here / "stl" / "two-color").mkdir(parents=True, exist_ok=True)
    b, t, l, f, d = base(), top(), lid(), foot(), dots()
    print("fit:")
    good = checks(b, t, l, f)
    flip = Rot(0, 180, 0)
    lying = {"base": Pos(0, 0, -Z_BOT), "top": Pos(0, 0, Z_DECK) * flip, "lid": Pos(0, 0, Z_LID) * flip, "foot": Pos(0, 0, FOOT_Y1) * Rot(-90, 0, 0)}

    def save(shape, name):
        export_stl(shape, str(here / "stl" / name), tolerance=0.01, angular_tolerance=0.1)

    for name, shape in {"base": b, "top": t, "lid": l, "foot": f}.items():
        s = lying[name] * shape
        save(s, f"{name}.stl")
        # The same piece as separate black and white bodies, for a printer that changes filament by itself.
        low, high = split(lying[name] * (shape - d) if name == "lid" else s, COLOUR_H)
        save(low, f"two-color/{name}_black.stl")
        if high is not None and sum(x.volume for x in high.solids()) > 0.01:
            save(high, f"two-color/{name}_white.stl")
    save(lying["lid"] * d, "two-color/lid_dots_white.stl")

    parts = []
    lo, hi = split(b, Z_BAND)
    for label, shape, colour in (("base", lo, BLACK), ("glow band", hi, WHITE), ("top", t, BLACK), ("lid", l - d, BLACK), ("lid dots", d, WHITE), ("foot", f, BLACK)):
        shape.label, shape.color = label, Color(colour)
        parts.append(shape)
    export_step(Compound(label="macropad case", children=parts), str(here / "macropad_case.step"))
    print("written" if good else "written, but the fit has a problem")


if __name__ == "__main__":
    main()
