# Modelling the things of the cards

Every thing a hero wears, and what cards put into the world, is modelled by code over the card's own icon and painted with
it. The silhouette is traced from the picture, the volume is sculpted as a signed distance field, and the picture is laid
back on the surface as a texture.

| File | What it does |
| --- | --- |
| `clay.py` | The shapes, the icon and the sculpting block |
| `paint.py` | Lays the picture on the model |
| `build.py` | One item to a cache file; the whole cache to `worn.glb`, `worn.png`, `worn_cut.png` |
| `items_*.py` | The items, a function each, listed in `ITEMS` at the end of the file |

```bash
B=/Applications/Blender.app/Contents/MacOS/Blender
$B --background --factory-startup --python tools/blender/worn/build.py -- --cache build/worn --only soul_jar,death_mask
$B --background --factory-startup --python tools/blender/worn/build.py -- --cache build/worn --pack mods/core/models
```

## Space

Coordinates are `(x, out, up)`, all in icon pixels: `x` to the right, `up` upwards, `out` toward whoever looks at the
picture. The icon is 256 x 256 and its middle is the zero. `P(px, py, out)` turns a point of the picture (from the top left)
into a point of the model. An item seen from the front is traced directly over the picture; one drawn in three-quarter view
is built square in a space of its own, and `it.fit(yaw, pitch, ...)` finds how the picture sees it.

On the hero `x` is the hero's side, `up` goes up and `out` leads out of the body. `it.at` is the point of the model that lies
on the body, `it.scale` metres a pixel, `it.pose` turns the model if its axes are not the item's.

## An item

```python
def soul_jar(it):
    it.look()                                  # the icon; drop=[polygons] leaves out smoke, sparks; plain=True paints over ink lines
    it.scale = 0.0006
    c = it.clay((-90, -90, -112), (90, 90, 122), 1.9)      # a block of clay: low corner, high corner, size of a cell
    c.melt(spun(P(128, 58), P(128, 238), [(0, 62), (0.2, 78), (0.93, 82), (1, 72)]))   # adds; a second argument melts softly
    c.cut(spun(P(128, 14), P(128, 24), [(0, 55), (1, 54)]), 1.5)                        # takes away
    it.part("_hang", c, 1300, P(128, 5))       # a mesh of so many triangles, and the point it moves about
    it.fit(0, 14)                              # the picture looks from a little above
    it.mirrors = [K.same, K.mirrored(1)]       # the back is painted as the front
    it.glow = [([(66, 78), (194, 78), (196, 240), (60, 240)], 0.9, 0.45)]   # polygon, strength, least brightness that glows
    it.belt(P(128, 5))                         # the strap and ring of what hangs at the belt
```

Shapes: `plate` (an outline as thick as told, `bend` curves it), `pillow` (an outline blown up), `spun` (turned on a lathe;
`flats` gives it sides, `squash` flattens it), `tube`, `spike`, `ball`, `box`, `hoop`, `band`, `chain`, `link`, `posed` (a shape
moved by a matrix from `frame`). An outline is a polygon of picture points, or `icon.mask(keep, cut)`, the picture's own silhouette.
The block also has what `../stone.py` gives it: `chisel` for flat facets, `chips`, `crack`, `rough`, `trim`.

`it.card` is a flat cut-out of the picture for flames, `it.cloth` a sheet of cloth that waves.

## What to watch

- Look at every model beside its icon, from the front, the side and behind. Heroes are seen from behind and above.
- Ink lines of the picture fall in the right places only where the model follows them. Otherwise use `plain=True`.
- Hidden sides take their colour from `mirrors`, first the ones that fit. `K.where(mirror, good)` keeps a face off the nape,
  `K.behind` lays the front straight through, `K.loose(mirror)` lets bumpy ground take colour where the bumps differ.
  A part no side of which is in the picture takes a `swatch`: `((px, py), half size[, "another_item"])`.
- 800 to 2200 triangles an item. Small deep detail costs more than it shows: at play a belt thing is 40 pixels tall.
