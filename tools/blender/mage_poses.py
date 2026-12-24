"""The mage's key poses: one for each thing she does, in three readings of her body to choose from.

mage_clips.py says what a pose is. A: hung in water and about to strike (long, uneven curves, the chest leads). B: a
marionette hung by the chest on threads of blood (limp, it jerks into its blows). C: a queen (upright and slow, all of it in
the arms and the head). keys(clips) gives them as dictionaries, made with mage_clips' own helpers.
"""


def keys(clips):
    hand, both, pair, fingers = clips.hand, clips.both, clips.pair, clips.fingers

    def body(root=(0, 0, 0), hips=(0, 0, 0), spine=(0, 0, 0), chest=(0, 0, 0), neck=(0, 0, 0), head=(0, 0, 0), shoulders=(0, 0, 0)):
        """The torso from the pelvis to the face, each on the one before."""
        return {"root": root, "hips": hips, "spine": spine, "chest": chest, "neck": neck, "head": head, **pair("shoulder", *shoulders)}

    def legs(right, left, splay=(0, 0)):
        """Each leg: thigh forward, knee bent, toes down, degrees. splay: how far each knee goes out."""
        (rt, rk, rf), (lt, lk, lf) = right, left
        return {"thigh.R": (rt, -splay[0], 0), "shin.R": (-rk, 0, 0), "foot.R": (-rf, 0, 0),
                "thigh.L": (lt, splay[1], 0), "shin.L": (-lk, 0, 0), "foot.L": (-lf, 0, 0)}

    def arm(side, wrist, elbow, point, palm, curl=0.0, tips=None, thumb=-10.0):
        """A hand as for hand(), carried by the chest; tips: how far the ends of the fingers close, if not as the rest."""
        out = hand(side, wrist, elbow, point, palm, curl, thumb, held=True)
        if tips is not None:
            m = 1 if side == ".R" else -1
            out["fingertips" + side] = (0, m * tips, 0)
        return out

    a = {}
    # Hung in water. The right shoulder high against the left hip, the face turned off the pelvis, one knee drawn up and the
    # other leg a long line behind; neither hand where the other is.
    a["hover"] = {
        **body((0.03, 0.02, 0.07), (-14, 10, -14), (2, -8, 5), (22, -12, 11), (-8, 3, 8), (-12, 12, 22), (0, 0, 0)),
        **legs((56, 102, 22), (-10, 10, 32), (-2, 4)),
        **arm(".R", (0.42, -0.02, 0.96), (0.6, -1, 0.1), (0.45, 0.45, -0.77), (-0.15, 0.75, 0.65), -14, 30),
        **arm(".L", (-0.40, 0.18, 1.35), (-0.5, -0.5, -0.75), (-0.45, 0.35, 0.82), (0.35, 0.93, -0.1), 6, 46),
    }
    # A long swept arrow: the breast first, the arms left behind it at two heights, the legs scissored.
    a["fly"] = {
        **body((0.0, 0.0, 0.03), (-8, 5, -8), (6, -5, 4), (23, -7, 10), (-8, 2, -3), (-15, 7, -8), (0, -6, -10)),
        **legs((14, 34, 42), (-30, 4, 44), (4, 8)),
        **arm(".R", (0.46, -0.12, 0.96), (0.6, -1, 0.2), (0.45, -0.35, -0.82), (0.1, -0.2, -1), 2, 28),
        **arm(".L", (-0.58, -0.10, 1.20), (-0.3, -0.8, -0.5), (-0.8, -0.45, -0.4), (0.0, 0.1, -1), -14, 16),
    }
    # To her right: she sits into the leading hip, the legs cross, the trailing arm is drawn out long behind the move.
    a["strafe"] = {
        **body((0.05, 0.0, 0.04), (-4, -13, -10), (5, 8, 4), (8, 13, 6), (-3, -6, 0), (-6, -10, -14), (0, 0, 0)),
        **legs((40, 74, 20), (-2, 14, 34), (-10, -18)),
        **arm(".R", (0.36, 0.22, 1.12), (0.7, -0.6, -0.5), (0.1, 0.7, -0.7), (-0.8, 0.2, 0.5), -6, 38),
        **arm(".L", (-0.62, -0.04, 1.45), (-0.2, -0.5, -0.85), (-0.95, -0.1, 0.3), (0.0, 0.2, -1), -16, 8),
    }
    # She has stopped and what she carries has not: the legs swing through and past, the arms after them.
    a["stop"] = {
        **body((0.0, -0.08, 0.08), (20, 7, -12), (-4, -7, 6), (-18, -8, 10), (4, 2, 3), (-6, 10, 10), (0, 0, 10)),
        **legs((60, 36, 38), (30, 70, 40), (-6, 9)),
        **arm(".R", (0.55, 0.22, 1.38), (0.6, -0.4, -0.7), (0.45, 0.75, 0.4), (-0.1, -0.5, -0.85), -12, 28),
        **arm(".L", (-0.56, 0.16, 1.12), (-0.6, -0.8, -0.2), (-0.6, 0.6, -0.55), (0.2, -0.2, 1), 0, 40),
    }
    # Going up she is one stretched line, the arms sweep down as if she pushed off the air.
    a["rise"] = {
        **body((0.0, 0.0, 0.05), (-8, 7, -11), (8, -6, 4), (21, -9, 9), (4, 2, 3), (14, 8, 13), (0, 5, -6)),
        **legs((22, 52, 40), (-10, 6, 40), (0, 2)),
        **arm(".R", (0.40, -0.20, 1.00), (0.7, -1, 0.2), (0.45, -0.35, -0.82), (0.1, -1, -0.35), -12, 14),
        **arm(".L", (-0.52, -0.06, 1.14), (-0.5, -1, 0.1), (-0.75, -0.1, -0.65), (0.5, -0.4, -0.75), -16, 6),
    }
    # Going down the air holds her arms up and folds her knees.
    a["sink"] = {
        **body((0.0, 0.0, 0.05), (-2, -6, 8), (-3, 5, -3), (-2, 7, -8), (-6, -2, -5), (-15, -8, -12), (0, -8, 4)),
        **legs((66, 112, 20), (26, 64, 32), (-6, 6)),
        **arm(".R", (0.44, 0.12, 1.63), (0.6, -0.4, -0.7), (0.35, 0.1, 0.93), (-0.5, 0.85, 0.15), -4, 42),
        **arm(".L", (-0.55, 0.10, 1.44), (-0.3, -0.5, -0.8), (-0.8, 0.3, 0.5), (0.4, 0.1, -0.9), -10, 26),
    }
    # Fire, the blow: what she had gathered at her breast is thrown out and down; the whole body is a bow bent backwards.
    a["fire"] = {
        **body((0.05, 0.05, 0.12), (-4, 14, -8), (17, -12, 3), (27, -20, 6), (-4, 6, 2), (-12, 14, 8), (0, -10, -14)),
        **legs((62, 108, 24), (-30, 24, 36), (-30, 10)),
        # Where the arms are thrown is given in the air round her, not on the arched chest: one wide, one steeply down.
        **hand(".R", (0.60, -0.04, 1.26), (0.3, -1, 0.3), (0.88, 0.10, -0.46), (-0.2, 0.8, -0.55), -20, 8),
        **hand(".L", (-0.36, -0.12, 0.86), (-0.5, -1, 0.3), (-0.45, 0.0, -0.9), (0.3, 0.75, -0.55), -20, 14),
    }
    # The beam: an archer. One arm driven out to the palm, the other drawn back past her ear, the torso wound between them
    # and pushed back by what leaves it; the legs swing out ahead.
    a["beam"] = {
        **body((0.0, -0.09, 0.07), (10, -9, 17), (9, -6, 18), (9, -7, 25), (-5, 3, -23), (-8, 8, -31), (0, 0, 0)),
        "shoulder.R": (0, -2, 12), "shoulder.L": (0, 4, 14),
        **legs((40, 30, 34), (4, 82, 36), (-4, 8)),
        **hand(".R", (0.27, 0.50, 1.47), (0.8, 0, -0.6), (-0.05, 0.42, 0.9), (0.0, 0.9, -0.42), -16, -18),
        **hand(".L", (-0.46, -0.24, 1.58), (-1, -0.2, 0.45), (0.65, 0.55, 0.0), (0.1, -0.2, -1), 30, 4),
        "fingertips.L": (0, -52, 0),
    }
    # The sea, the held breath before the drop: she has dragged it up with both arms and hangs bent right back.
    a["sea"] = {
        **body((0.0, 0.03, 0.34), (-2, -5, 8), (19, 4, -4), (29, 6, -6), (6, -2, 3), (14, -8, 12), (0, -16, -8)),
        **legs((46, 88, 30), (-24, 22, 42), (-4, 8)),
        **arm(".R", (0.27, 0.04, 1.90), (1, -0.2, 0.0), (-0.1, -0.15, 0.98), (-0.5, 0.85, 0.1), -10, 36),
        **arm(".L", (-0.60, -0.06, 1.52), (-0.5, -0.3, -0.8), (-0.8, -0.2, 0.55), (0.45, 0.6, 0.65), -14, 44),
    }

    b = {}
    # Held up by the breastbone and one wrist: the hand dangles from the thread, the head has fallen to one side, one knee is
    # hoisted and its foot hangs.
    b["hover"] = {
        **body((0.0, 0.03, 0.10), (-10, 12, -8), (8, -8, 0), (22, -14, 6), (-14, -12, 0), (-26, -30, 10), (0, 6, 4)),
        "shoulder.R": (0, -24, 0),
        **legs((54, 100, 52), (-6, 10, 54), (-6, 2)),
        **arm(".R", (0.46, 0.04, 1.62), (0.7, -0.5, 0.7), (0.15, 0.2, -0.97), (0.1, -1, -0.2), 18, 36),
        **arm(".L", (-0.34, -0.12, 0.93), (-0.6, -1, 0), (-0.1, 0.1, -0.99), (0.1, -1, -0.1), 24, 44),
    }
    # Dragged by the chest: the head lolls, both arms stream out loose behind, one foot lower than the other.
    b["fly"] = {
        **body((0.0, 0.02, 0.06), (-12, 8, -6), (12, -4, 0), (28, -8, 4), (-12, -8, 0), (-20, -24, 5), (0, 2, -14)),
        **legs((28, 74, 52), (-28, 18, 56), (-8, 6)),
        **arm(".R", (0.52, -0.22, 1.22), (0.3, -0.4, 0.9), (0.45, -0.4, -0.8), (-0.2, -0.5, -0.85), 18, 40),
        **arm(".L", (-0.44, -0.30, 0.98), (-0.7, -0.5, 0.4), (-0.3, -0.35, -0.89), (0.4, -0.6, -0.7), 26, 46),
    }
    # The thread snatches one wrist forward; the rest of her follows late and crooked.
    b["beam"] = {
        **body((0.0, -0.05, 0.09), (-6, 14, 10), (3, 2, 16), (10, -18, 26), (-10, -10, -18), (-22, -26, -30), (0, 0, 0)),
        "shoulder.R": (0, -22, 14),
        **legs((34, 70, 54), (-20, 22, 56), (-10, 4)),
        **hand(".R", (0.26, 0.50, 1.56), (0.9, 0, -0.1), (-0.05, 0.75, -0.66), (0.0, -0.66, -0.75), 24, -4),
        **arm(".L", (-0.56, -0.20, 1.12), (-0.3, -0.8, 0.5), (-0.35, -0.25, -0.9), (0.2, -1, 0.2), 30, 50),
    }

    c = {}
    # Upright and unhurried: the legs closed to a point, the chin up, one hand holding court at her breast, the other low.
    c["hover"] = {
        **body((0.0, 0.0, 0.08), (-2, 4, -5), (3, -3, 2), (6, -4, 3), (2, 2, 5), (8, 7, 17), (0, -3, -4)),
        **legs((13, 24, 40), (-2, 4, 40), (2, 2)),
        **arm(".R", (0.36, 0.25, 1.43), (0.45, -0.3, -0.85), (-0.05, 0.3, 0.95), (-0.8, 0.55, 0.2), -4, 48),
        **arm(".L", (-0.47, 0.06, 1.06), (-0.7, -0.8, 0), (-0.7, 0.4, -0.55), (0.0, 0.85, 0.5), -18, 8),
    }
    c["fly"] = {
        **body((0.0, 0.0, 0.05), (-2, 2, -3), (4, -2, 1), (9, -2, 2), (1, 1, 2), (3, 4, 9), (0, -4, -8)),
        **legs((10, 20, 44), (-6, 4, 44), (1, 1)),
        **arm(".R", (0.30, 0.34, 1.34), (0.6, -0.3, -0.75), (-0.1, 0.7, 0.7), (-0.6, -0.1, 0.8), -6, 44),
        **arm(".L", (-0.50, -0.20, 1.02), (-0.5, -0.9, 0.2), (-0.6, -0.55, -0.58), (0.0, 0.6, -0.8), -16, 10),
    }
    # She does not strain: the arm is laid out straight from a still body, the other hand raised beside her hood.
    c["beam"] = {
        **body((0.0, -0.02, 0.08), (1, 0, 8), (2, 0, 10), (4, -2, 14), (0, 0, -12), (4, 4, -17), (0, -2, 6)),
        **legs((13, 24, 40), (-2, 4, 40), (2, 2)),
        **hand(".R", (0.10, 0.55, 1.45), (0.8, 0, -0.6), (-0.02, 0.6, 0.8), (0.0, 0.8, -0.6), -14, -16),
        **arm(".L", (-0.30, 0.06, 1.66), (-0.9, -0.3, -0.4), (-0.2, 0.2, 0.96), (0.7, 0.7, -0.1), 0, 54),
    }
    return {"A": a, "B": b, "C": c}
