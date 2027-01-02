"""Makes the seat of Ruda's body fuller, by 15% unless told otherwise, and leaves the rest of her as it is.

    /Applications/Blender.app/Contents/MacOS/Blender --background --factory-startup \
        --python tools/blender/ruda_seat.py -- --from <the ruda.glb before it> --out mods/core/models

The size is the depth from the axis of her hips to the farthest point behind, and grows evenly from that axis; towards the
waist, the thighs and the front the change fades to nothing. The cloak is moved by the same rule, so what lay over the
metal still does. The weights, the pictures and the clips stay.

It is run once, over the model as it was before it (`git show 009cf8ff:mods/core/models/ruda.glb`): over its own result it
would add another 15%. Afterwards run tools/gen_mounts.gd, as the points on her hips lie on the surface.
"""

import importlib.util
import os
import sys

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))

SIDE = 0.058  # the middle of a side, metres from the plane between them
ARMS = ("upper_arm", "elbow", "forearm", "wrist", "hand", "fingers", "fingertips", "thumb")


def step(a, b, x):
    u = np.clip((x - a) / (b - a), 0, 1)
    return u * u * (3 - 2 * u)


def fuller(at, much):
    """Where a point goes. at: (n, 3), metres, she looks along +Y; much: the growth at each."""
    x, y, z = at.T
    out = np.abs(x)
    here = step(0.85, 0.955, z) * (1 - step(1.03, 1.135, z)) * step(0.0, -0.05, y) * (1 - step(0.12, 0.2, out))
    wide = np.sign(x) * np.maximum(out - SIDE, 0.0)  # only outwards: the two sides must not run into each other
    return np.stack([x + much * here * wide, y + much * here * y, z], 1)


def reshape(body, much, fuller=fuller, ahead=-1, low=0.94, high=1.04):
    """fuller: where the points go; ahead: 1 or -1, the side of her it is on; low, high: where its depth is measured."""
    mesh = body.data
    at = np.empty(len(mesh.vertices) * 3)
    mesh.vertices.foreach_get("co", at)
    at = at.reshape(-1, 3)
    normals = np.empty(len(mesh.loops) * 3)
    mesh.corner_normals.foreach_get("vector", normals)
    normals = normals.reshape(-1, 3)
    owner = np.empty(len(mesh.loops), int)
    mesh.loops.foreach_get("vertex_index", owner)
    # Her arms hang beside the hips: what they carry stays where it is.
    arms = {g.index for g in body.vertex_groups if g.name.split(".")[0] in ARMS}
    much = much * np.array([1.0 - min(sum(g.weight for g in v.groups if g.group in arms), 1.0) for v in mesh.vertices])
    new = fuller(at, much)
    moved = np.linalg.norm(new - at, axis=1)
    corners = np.flatnonzero(moved[owner] > 1e-7)
    # The normals turn by the inverse transpose of how the space round the point is stretched.
    here, tiny, much = at[owner[corners]], 1e-4, much[owner[corners]]
    press = np.stack([(fuller(here + tiny * axis, much) - fuller(here - tiny * axis, much)) / (2 * tiny) for axis in np.eye(3)], 2)
    assert np.linalg.det(press).min() > 0.2, "the surface would fold over"
    turned = np.einsum("nji,nj->ni", np.linalg.inv(press), normals[corners])
    normals[corners] = turned / np.linalg.norm(turned, axis=1)[:, None]
    mesh.vertices.foreach_set("co", new.ravel())
    mesh.normals_split_custom_set(normals.tolist())
    mesh.update()
    steel = [m.name.split(".")[0] for m in mesh.materials].index("ruda_steel")
    metal = np.unique([i for p in mesh.polygons if p.material_index == steel for i in p.vertices])
    seat = metal[(at[metal, 2] > low) & (at[metal, 2] < high) & (np.abs(at[metal, 0]) < 0.12)]
    before, after = (ahead * at[seat, 1]).max(), (ahead * new[seat, 1]).max()
    print("[reshape] depth %.1f -> %.1f mm (%+.1f%%), %d points moved" % (
        before * 1e3, after * 1e3, (after / before - 1) * 100, (moved > 1e-7).sum()))


def main():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    opts = dict(zip(argv[::2], argv[1::2]))
    spec = importlib.util.spec_from_file_location("ruda", os.path.join(HERE, "ruda.py"))
    ruda = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(ruda)
    skeleton, body = ruda.read(opts["--from"])
    reshape(body, float(opts.get("--much", "0.15")))
    ruda.load("ruda_clips").author(skeleton)
    path = os.path.join(opts.get("--out", os.path.dirname(ruda.MODEL)), "ruda.glb")
    ruda.write(path)
    print("[ruda_seat] -> %s, %.1f MB" % (path, os.path.getsize(path) / 1e6))


if __name__ == "__main__":
    main()
