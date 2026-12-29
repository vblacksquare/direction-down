"""Toll: puts his clips on the finished model and writes it back for the game.

    /Applications/Blender.app/Contents/MacOS/Blender --background --factory-startup \
        --python tools/blender/toll.py -- --out mods/core/models

Like Ruda he is not modelled by code. A turnaround was drawn from the concept (docs/images/toll/turnaround.png), an
image-to-3D generator grew the body from its four views, and that was fitted to the drawing, thinned out, painted from
it and skinned; the greatsword is a mesh of its own, cut out of its drawing. From the elbows down his arms are bare
bones, built one by one with a picture of their own (material toll_bones), each moved by one joint. So
mods/core/models/toll.glb is its own source: this script reads it, throws its clips away, authors them anew
(toll_clips.py) and writes the file again. The mesh, the weights and the textures pass through unchanged. To change
his body, open the glb in Blender, edit it there and export it with write().

The skeleton: root, hips, spine, chest, neck, head; per side shoulder, upper_arm, forearm, hand, three bones each of
index, middle, ring, little and thumb (index, index2, index3), thigh, shin, foot, toe; drape, which takes the mantle
half of the way with the arm; eight chains of robe_* bones round the hips, three each; sword, a child of the right hand
that some clips lead away to his back or to his left hand; mantle_* and cuff_*, two each, the torn edges of his mantle and
his sleeves, which toll_rags.py put there and no clip moves. Under the robe there are only thin legs that carry the boots.
He has no "polearm" bone, so the game plays his own clips instead of the hero's.
"""

import importlib.util
import os
import sys

import bpy

HERE = os.path.dirname(os.path.abspath(__file__))
MODEL = os.path.join(HERE, "..", "..", "mods", "core", "models", "toll.glb")


def load(name):
    spec = importlib.util.spec_from_file_location(name, os.path.join(HERE, name + ".py"))
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


def main():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    opts = dict(zip(argv[::2], argv[1::2]))
    glb = load("ruda")  # reads and writes any model of this kind
    skeleton, body = glb.read(opts.get("--from", MODEL))
    load("toll_clips").author(skeleton)
    path = os.path.join(opts.get("--out", os.path.dirname(MODEL)), "toll.glb")
    glb.write(path)
    print("[toll] %d triangles, %d bones -> %s, %.1f MB" % (
        sum(len(f.vertices) - 2 for f in body.data.polygons), len(skeleton.data.bones), path, os.path.getsize(path) / 1e6))


if __name__ == "__main__":
    main()
