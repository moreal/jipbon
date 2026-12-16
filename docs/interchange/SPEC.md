# house-interchange 1.0

Status: draft. The name `house-interchange` is temporary and is not a product name. Version 1.0.

## 1. Purpose

A `house.json` document describes one scanned dwelling in a single self-contained JSON file. A
program that reads it can draw the floor plan and build a simple 3D model without any app code,
any RoomPlan types, or any other file.

The document carries:

- levels, each with the walls, openings, floors, spaces and objects that were scanned;
- plain geometry in meters, so lengths and directions are comparable across programs;
- the user's door swing decision, when one exists.

The document does not carry camera data, meshes, textures, renderings, wall thickness, or the
app's internal records. Everything else in an export bundle is a convenience derivative.

The HouseScan app only writes this format. It never reads it, so a document that arrives from
another program has no path into the app.

## 2. Encoding and lexical rules

| Rule | Detail |
| --- | --- |
| Encoding | UTF-8 JSON as defined by RFC 8259. Text is stored as UTF-8, not escaped beyond what JSON requires. |
| Numbers | Lengths are meters, angles are radians. Values are rounded to at most four decimal places; trailing zeros are omitted and integral values have no decimal point, so `4.2`, `0` and `1.5708` all appear. Treat small differences as insignificant. |
| Identifiers | RFC 4122 UUID strings in uppercase hexadecimal, for example `A1000000-0000-4000-8000-000000000004`. |
| Dates | RFC 3339 timestamps in UTC with second precision, for example `2026-12-13T10:00:00Z`. |
| Object keys | Written in ascending order and pretty-printed with two spaces. Key order and whitespace carry no meaning; a reader must not depend on either. |
| Absent and null | A field that may be null is always present as `null` when its value is unknown. A field that is omitted is not part of the description at all. |
| Empty arrays | Valid. A scan where nothing was recognized has `"levels": []`. |

## 3. Coordinate system

- House coordinates are right-handed with `+z` up. `units` is always `meter` and `up` is always
  `"+z"`.
- The floor plan is the `x`-`y` plane, seen from `+z` (looking down). `x` grows to the right and
  `y` grows away from the viewer, so a plan drawn on paper with `y` upward matches the numbers.
- The origin is wherever the scan started. It is not a landmark, an entrance, or a corner, and it
  may sit outside every room.
- A wall is a line in the plan between `start` and `end`, standing vertically from
  `baseElevation` to `baseElevation + height`.
- An object's `rotation` is the counter-clockwise angle from the house `+x` axis to the object's
  own width axis, in radians, about `+z`. A rotation of `0` means the object's width runs along
  `+x` and its depth along `+y`.
- The scanner's own coordinates are right-handed with `+y` up. The writer maps world `(x, y, z)`
  to house `(x, -z, y)`. A reader needs this mapping only to understand where the numbers came
  from; a document is already in house coordinates.
- Values are estimates produced by RoomPlan, not measurements. The document carries no accuracy
  value beyond a wall's `confidence`.

Three details of the geometry come from sources that do not document them: the axis order of a
surface's local dimensions, the frame that `polygonCorners` is expressed in, and the winding of
those corners. They are unverified until a device check measures a room of known size. They are
implemented in one place in the writer, so a correction changes the numbers in a document, not this
format. A reader sees only house coordinates and therefore never has to guess at them. Readers must
accept either winding for a floor polygon.

## 4. Document structure

```text
document
├── generator
└── levels[]
    ├── walls[]
    ├── openings[]
    ├── floors[]
    ├── spaces[]
    └── objects[]
```

Every JSON object in this format accepts the optional `extensions` member described in section 8.

### 4.1 Document

| Field | Type | Unit | May be null | Meaning |
| --- | --- | --- | --- | --- |
| `format` | string | – | no | Always `"house-interchange"`. |
| `version` | string | – | no | `MAJOR.MINOR`, currently `"1.0"`. See section 8. |
| `generator` | object | – | no | The program that wrote the file. |
| `id` | string (UUID) | – | no | Identifier of the scan. Re-exporting the same scan gives the same value. |
| `name` | string | – | no | Name the user gave the scan. May be empty. |
| `createdAt` | string (date) | – | no | When the scan finished. |
| `units` | string | – | no | Always `"meter"`. |
| `up` | string | – | no | Always `"+z"`. |
| `levels` | array of level | – | no | Ordered by `index` ascending. May be empty. |

### 4.2 generator

| Field | Type | May be null | Meaning |
| --- | --- | --- | --- |
| `name` | string | no | Writing program, for example `"HouseScan"`. |
| `version` | string | no | Writing program's version, for example `"1.0.0"`. |
| `source` | string | no | Geometry source, `"RoomPlan"` for this format. |

### 4.3 level

| Field | Type | Unit | May be null | Meaning |
| --- | --- | --- | --- | --- |
| `id` | string | – | no | `level-<index>`, for example `"level-0"`. |
| `index` | integer | – | no | Story number. `0` is the level where the scan started and may be negative. |
| `walls` | array of wall | – | no | May be empty. |
| `openings` | array of opening | – | no | Doors, windows and doorless openings of this level. May be empty. |
| `floors` | array of floor | – | no | May be empty. |
| `spaces` | array of space | – | no | May be empty. |
| `objects` | array of object | – | no | May be empty. |

Ids are unique inside a level. Two levels may reuse an id only if they describe unrelated scans
of the same surface; treat ids as level-local.

### 4.4 wall

| Field | Type | Unit | May be null | Meaning |
| --- | --- | --- | --- | --- |
| `id` | string (UUID) | – | no | Surface identifier. |
| `start` | array of 2 numbers | meter | no | Plan point where the wall begins. |
| `end` | array of 2 numbers | meter | no | Plan point where the wall ends. |
| `length` | number | meter | no | Distance from `start` to `end` in the plan. |
| `baseElevation` | number | meter | no | `z` of the bottom of the wall. |
| `height` | number | meter | no | Vertical extent. The wall top is at `baseElevation + height`. |
| `confidence` | string | – | no | `"low"`, `"medium"` or `"high"`, as reported by the scanner. |

There is no wall thickness field: the scanner does not measure wall thickness and this format does
not invent a value. Any thickness in a drawing is a rendering choice.

`length` exists so that a reader that wants a size does not have to compute one, and so that a
drawing can print every wall without measuring it. It is the plan distance from `start` to `end`,
rounded like every other number. `start` and `end` stay authoritative: when a `length` lies more
than `0.0001` m away from that distance, a reader uses the distance between the two points and the
wall is what `start` and `end` say.

### 4.5 opening

An opening is a door, a window, or a doorless passage. It always carries its own span in the plan,
so it can be placed even when the wall it belongs to is unknown.

| Field | Type | Unit | May be null | Meaning |
| --- | --- | --- | --- | --- |
| `id` | string (UUID) | – | no | Surface identifier. This is the id a user swing correction refers to. |
| `kind` | string | – | no | `"door"`, `"window"` or `"opening"`. `"opening"` means a passage with no door leaf. |
| `wallId` | string (UUID) | – | yes | `id` of the parent wall in the same level, or `null` when the scanner did not name a wall that exists. |
| `offset` | number | meter | yes | Distance from the parent wall's `start` to the opening's center, measured along the wall. `null` when `wallId` is `null`. |
| `width` | number | meter | no | Width of the opening, equal to the distance from `start` to `end`. |
| `sillHeight` | number | meter | no | Height of the bottom of the opening above the parent wall's `baseElevation`. Without a parent wall it is the absolute house `z` of the opening's bottom. |
| `height` | number | meter | no | Vertical extent of the opening. |
| `start` | array of 2 numbers | meter | no | First end of the opening span in the plan. |
| `end` | array of 2 numbers | meter | no | Second end of the opening span in the plan. |
| `scannedOpen` | boolean | – | no | Doors only, and absent for windows and passages: the door was open when the scanner saw it. It is a record, not a direction. |
| `swing` | object or null | – | yes | The user's door direction. `null` when nobody set it, which is the normal case. See section 6. |

When `wallId` is not `null`, `start` is the end closer to the parent wall's `start` and `end` is the
end closer to the wall's `end`. When `wallId` is `null` the order of the two ends comes from the
scanned surface's own frame. That order carries no meaning by itself, but it is the same every time
the same scan is exported, so a `swing` on such a door stays valid.

A reader must reconstruct the span from `offset` and `width` only as a consistency check; `start`
and `end` are authoritative.

### 4.6 floor

| Field | Type | Unit | May be null | Meaning |
| --- | --- | --- | --- | --- |
| `id` | string (UUID) | – | no | Surface identifier. |
| `polygon` | array of plan points | meter | no | The floor outline: at least 3 distinct points forming a simple polygon in either winding. The first point is not repeated at the end. |

A floor carries no elevation. Draw it at the level's floor elevation, for example the lowest wall
`baseElevation` on that level.

### 4.7 space

A space is one room as the scanner classified it. It has no boundary polygon in version 1.0.

| Field | Type | Unit | May be null | Meaning |
| --- | --- | --- | --- | --- |
| `id` | string (UUID) | – | no | Section identifier. |
| `label` | string | – | no | `"livingRoom"`, `"kitchen"`, `"diningRoom"`, `"bedroom"`, `"bathroom"` or `"unidentified"`. |
| `center` | array of 2 numbers | meter | no | Plan point to place the label at. |

### 4.8 object

Objects are the furniture and fixtures the scanner recognized. They are bounding boxes, not
furniture placement.

| Field | Type | Unit | May be null | Meaning |
| --- | --- | --- | --- | --- |
| `id` | string (UUID) | – | no | Object identifier. |
| `category` | string | – | no | Scanner category name, for example `"bed"` or `"diningTable"`. The set is open. |
| `center` | array of 3 numbers | meter | no | Center of the box in house coordinates. |
| `size` | array of 3 numbers | meter | no | `[width, depth, height]` in the object's own frame: width along the local `+x` axis, depth along the local `+y` axis, height along `+z`. |
| `rotation` | number | radian | no | Counter-clockwise angle about `+z` from the house `+x` axis to the object's width axis. |

### 4.9 swing

| Field | Type | May be null | Meaning |
| --- | --- | --- | --- |
| `hinge` | string | no | `"start"` or `"end"`: the end of the opening that carries the hinge. |
| `side` | string | no | `"left"` or `"right"`: the side the door opens to, seen from the opening's `start` looking toward its `end`. |
| `source` | string | no | `"user"`. Version 1.0 has no automatic source, because the scanner does not report hinge or direction. |

## 5. Drawing the plan

A reader with this document alone can draw a floor plan. For each level:

1. Draw every wall of `walls` as the segment `start` to `end`. Choose a wall thickness for
   display; the document has none.
2. For each opening whose `wallId` is not `null`: remove the span `start` to `end` from that
   wall's line, so the wall is drawn as the part before the opening and the part after it. The span
   always lies on the wall line, at distance `offset - width / 2` to `offset + width / 2` from the
   wall's `start`.
3. For each opening whose `wallId` is `null`: draw a marker over `start` to `end` and cut no
   wall. No wall is known to contain it. Give that marker a style of its own, so a reader can
   tell it from the symbol of an opening that lies in a known wall. Version 1.0 draws it as a
   red dashed span with a short tick across each end.
4. Step 2 applies to every kind of opening, windows included. The kinds differ only in the symbol
   that you draw inside the gap. A window gets a window symbol across the gap. A door gets a door
   symbol. A passage has no physical element, so leave the gap empty or draw a light marker that
   cannot be mistaken for a wall.
5. A door with `swing` `null` gets a neutral symbol that shows where the door is, without a leaf
   direction. A door with `swing` gets a leaf and an arc, drawn as in section 6.
6. Fill each `floors` polygon.
7. Place each space `label` at its `center`.
8. Keep one scale for the whole level and keep `x` and `y` square, so distances in the drawing stay
   proportional to the numbers in the document.
9. Add a legend outside the plan, in a group of its own, with one sample and one short English
   label per symbol the drawing uses: `Wall`, `Wall end`, `Door`, `Door (no wall found)`,
   `Window`, `Opening`. List only the kinds this level contains, and always list `Wall` and
   `Wall end`. Draw the `Wall end` sample as a filled dot, so the legend shows what step 10
   puts on the plan. Under the legend, add the one line
   `Each wall runs between two wall-end marks.`, and under it the line
   `The number along each wall is its length in meters.` Label the scale bar, when you draw one,
   so it is plain that the whole bar is the stated length.
10. Mark both ends of every wall of `walls`: at the wall's own `start` and its own `end`, draw
    one small filled dot of radius `0.05 m` centred on that point. These are the ends of the wall
    in the document, not the ends of the pieces that step 2 leaves: a wall with a door or a window
    in it still gets its two marks at its corners, so the marks say where each wall starts and
    stops. Two collinear walls of neighbouring rooms draw as one line and here read as two walls,
    because the end of the first and the start of the second each carry a mark; a T-junction
    carries the mark of the wall that ends there. The dot is filled and has no stroke, which is
    what keeps it apart from the short tick that step 3 draws across the end of a span with no
    wall. Draw no mark for a wall whose `start` and `end` are the same point. The dots are not
    plan lines: keep them in a group of their own, so a program that compares the wall geometry of
    two drawings reads the wall lines alone.
11. Print the length of every wall of `walls` as a number, so the drawing carries its own
    measurements. The text is the length of the whole wall in meters with two decimals and the
    unit `m`, for example `3.42 m`; an opening that cuts the drawn wall in two never shortens it.
    Place the text at the middle of the wall and move it off the wall line on one consistent
    side, which is the left of the direction the text reads, far enough that the box of the text
    clears the wall-end marks of step 10. Turn the text so it runs along the wall, and choose
    between the two directions of the wall so it never reads upside down: left to right, and
    bottom to top when the wall is vertical. A drawing prints a label for every wall and never
    drops one: a wall too short for the usual size gets smaller text instead, down to a floor
    size below which it stops being legible. Keep the labels in a group of their own,
    `wall-lengths`, so a program that compares the wall geometry of two drawings reads the wall
    lines alone. A DXF drawing carries the same number for every wall on a layer of its own,
    `DIM`, in millimeters as a whole number, for example `3420`, placed and turned the same way.

Wall heights matter only when the reader builds a 3D model: raise each wall from
`baseElevation` to `baseElevation + height`, and place each opening's lower edge at
`baseElevation + sillHeight` with the height given by `height`.

## 6. Door swing

`swing` answers two questions the scanner cannot: which end of the opening carries the hinge, and
which side of the opening the leaf turns to.

- `hinge` names the opening endpoint that holds the hinge: `"start"` or `"end"`.
- `side` is `"left"` or `"right"` **seen from the opening's `start` looking toward its `end`**. Left
  is the side on your left hand in that direction, with your head toward `+z`. As a formula: let
  `(dx, dy)` be the unit vector from `start` to `end`. The left direction is `(-dy, dx)` and the
  right direction is `(dy, -dx)`.
- To draw it: put the hinge point at the named endpoint. The leaf is as long as `width`. Draw the
  closed leaf along the opening and the open leaf perpendicular to the opening on the `side` side,
  and connect them with a quarter arc of radius `width` centered on the hinge point.
- The two values together fully determine the leaf. Screen rotation, zoom and mirroring must not
  change the result: compute the side from the opening's `start` and `end` and the `side` value,
  never from the direction the viewer happens to face.
- `swing` is `null` when no user set it. `scannedOpen` must never be used to infer a swing: a door
  standing open during the scan says nothing about its hinge or its direction of travel.

## 7. Worked example

From `examples/one-room.house.json`, abbreviated:

```json
{
  "levels": [
    {
      "id": "level-0",
      "index": 0,
      "walls": [
        { "id": "A...0001", "start": [0, 0], "end": [4.2, 0], "length": 4.2, "baseElevation": 0, "height": 2.4, "confidence": "high" },
        { "id": "A...0002", "start": [4.2, 0], "end": [4.2, 3.1], "length": 3.1, "baseElevation": 0, "height": 2.4, "confidence": "high" }
      ],
      "openings": [
        { "id": "B...0001", "kind": "door", "wallId": "A...0001", "offset": 2.1, "width": 0.9,
          "sillHeight": 0, "height": 2.1, "start": [1.65, 0], "end": [2.55, 0],
          "scannedOpen": true, "swing": null }
      ]
    }
  ]
}
```

Reading it: the room is 4.2 m by 3.1 m. The south wall runs from the origin along `+x`; its door
sits at 2.1 m from the wall's start, spans 1.65 m to 2.55 m, is 0.9 m wide, 2.1 m tall, and was open
during the scan. Nobody set its swing, so it is drawn as a gap with a neutral door marker and no
arc.

## 8. Versioning and extensions

- `version` is `MAJOR.MINOR`.
- Adding a field, or adding a value to a closed set, increments `MINOR`.
- Removing a field, renaming one, or changing the meaning or unit of one increments `MAJOR`.
- A reader must reject a document whose `MAJOR` differs from the one it implements, and must read a
  document whose `MAJOR` matches. Within the same `MAJOR`, a reader ignores fields it does not know.
- `house.schema.json` describes exactly version 1.0. A document written by a later minor version
  may carry fields this schema does not list; validating those with this schema is expected to
  fail, and reading them only requires ignoring the unknown fields.
- Every object in the document may carry `extensions`, an object whose keys are program names:
  `"extensions": { "OtherProgram": { ... } }`. Programs put their own data there and must not
  expect another program to interpret it. The schema leaves the contents unconstrained and this
  writer never emits the member.
- A reader must not put extension data back into the fields defined here.

## 9. How to read `wallId: null`

An opening with `"wallId": null` is a real opening whose parent wall the scanner could not name.

- Do not cut any wall to place it. Guessing a wall from proximity turns a correct plan into a wrong
  one, and it may cut a wall that belongs to another room.
- Draw the opening at `start` to `end` with the symbol its `kind` asks for, so the user can see
  that something is there.
- Do not use `offset`, which is `null` in that case.
- The same rule applies to `offset`: it is meaningful only together with a non-null `wallId`.

A door with a known wall is drawn inside that wall's gap. A door without one is drawn as a marked
span that belongs to no wall, which is the honest picture of what was scanned.

## 10. Known limitations of version 1.0

- **Curved walls are not modeled.** A curved wall is written as its straight segment from `start`
  to `end`, and the drawing must show that straight chord. The document does not record that the
  wall was curved.
- **Non-rectangular wall profiles are not modeled.** A wall whose height varies is written with one
  `baseElevation` and one `height`. Version 1.0 has no `profile` member.
- **No wall thickness.** The scanner does not measure it, so drawings must not present a thickness
  as measured.
- **No room boundary polygons.** A space has a label and a center only.
- **Three opening kinds.** Sliding doors, double doors, garage doors and other types are reported as
  `door`, `window` or `opening`.
- **Swing only from a user.** A door with no user decision has `swing: null`, and no reader may
  derive one.
- **Objects are bounding boxes** with one rotation about `+z`; tilted objects are approximated.
- **Floors carry no elevation.**
- **Levels are independent.** Two levels are not aligned by a common shaft, and stairs are not
  described.
- **Estimates, not measurements.** Coordinates come from the scanner's estimation. Wall
  `confidence` is the only accuracy signal in the document.
- **No extension of the closed sets.** `kind`, `label`, `confidence`, `hinge`, `side` and `source`
  are closed sets in version 1.0.

## 11. Examples and validation

- `examples/one-room.house.json` — one room, four walls, a door, a window, a door without a parent
  wall, a floor, a space and an object.
- `examples/two-rooms.house.json` — two rooms sharing one wall with a door, and that door has a
  user swing.
- `house.schema.json` — JSON Schema draft 2020-12 for version 1.0. Every object forbids unknown
  members except inside `extensions`.
- `scripts/check-interchange.sh` validates every example against the schema:

  ```bash
  scripts/check-interchange.sh
  ```

  It prints `interchange check passed` and exits 0, or prints the failing file and exits non-zero.
