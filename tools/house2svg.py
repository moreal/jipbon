#!/usr/bin/env python3
"""Reference reader for the `house-interchange` 1.0 interchange format.

An independent second implementation, written from `docs/interchange/SPEC.md` alone, so that
the format can be checked for completeness: a program that reads only this specification must
draw the same floor plan as the app.  (QA case QA-IX-08.)

    python3 tools/house2svg.py <house.json> [--level INDEX]

Output contract:

  * one `<g transform="scale(1,-1)">` holds all geometry, so every coordinate inside it is a
    plan coordinate in meters;
  * `<line class="wall">` for each wall piece that survives the openings that cut it;
  * `<line class="door">`, `<line class="window">`, `<line class="passage">` for each
    opening span, carrying `data-detached="true"` and a `<line class="span-tick">` across
    each end when no wall hosts it (SPEC §5 step 3);
  * `<line class="door-leaf">` from the hinge point to the open leaf end, for a door with a
    swing;
  * `<g id="wall-ends">` with one `<circle class="wall-end">` at each wall's own `start` and
    own `end` (SPEC §5 step 10), in a group of its own so the plan lines stay comparable;
  * `<g id="wall-lengths">` with one `<text class="wall-length">` per wall, the whole length
    in meters with two decimals, centred on the middle of the wall, moved off the wall line and
    turned to read along it without ever being upside down (SPEC §5 step 11);
  * `<g id="legend">` outside the plan, with one sample and one label per symbol the
    level uses, and the two lines under it that say what a wall-end mark means and what the
    number along a wall is (SPEC §5 step 9).

Specification references are given as section numbers, `§N`, for section N of SPEC.md.
"""

import argparse
import json
import math
import sys
from xml.sax.saxutils import escape

SUPPORTED_MAJOR = 1

# §4.5 opening kinds paired with the line class named in the output contract.
KIND_CLASS = {"door": "door", "window": "window", "opening": "passage"}

# §5 step 2 removes the span of every opening whose wall is known; step 3 says a wallId: null
# opening cuts no wall, which is the only exception.  The kind decides which symbol fills the
# gap (step 4), not whether the gap exists: a window keeps the wall line by drawing its own
# line across the gap, a passage leaves the gap empty and a door adds the door symbol.
CUTTING_KINDS = frozenset(KIND_CLASS)

EPS = 1e-9
MAX_DECIMALS = 4
ARC_STEPS = 16

# SPEC §5 step 10: the radius in meters of the filled dot that marks a wall end.
WALL_END_RADIUS = 0.05
WALL_END_NOTE = "Each wall runs between two wall-end marks."

# SPEC §5 step 11: the number beside each wall. The clearance is the empty space kept between
# the wall-end dot and the box of the text, and the two sizes bound how far a short wall may
# shrink its label. A drawing prints a label for every wall, so it never drops one.
WALL_LENGTH_CLEARANCE = 0.03
WALL_LENGTH_MAX_FONT = 0.15
WALL_LENGTH_MIN_FONT = 0.05
WALL_LENGTH_ADVANCE = 0.55
WALL_LENGTH_NOTE = "The number along each wall is its length in meters."

# How far a component of a unit wall direction may sit from zero and still count as that axis, so
# a wall that is vertical in the drawing reads as vertical.
WALL_AXIS_TOLERANCE = 1e-6


class DocumentError(Exception):
    """A document this reader refuses to read."""


# --- numbers and points ------------------------------------------------------------------


def fmt(value):
    """Format a number with at most four decimals, trailing zeros omitted (§2)."""
    text = f"{round(float(value), MAX_DECIMALS):.{MAX_DECIMALS}f}"
    if "." in text:
        text = text.rstrip("0").rstrip(".")
    if text in ("-0", ""):
        text = "0"
    return text


def point(value, what):
    """Take a plan point (§3): an array of at least two numbers."""
    if not isinstance(value, (list, tuple)) or len(value) < 2:
        raise DocumentError(f"{what} is not a plan point: {value!r}")
    try:
        return (float(value[0]), float(value[1]))
    except (TypeError, ValueError):
        raise DocumentError(f"{what} is not a plan point: {value!r}") from None


def unit(start, end):
    dx, dy = end[0] - start[0], end[1] - start[1]
    norm = math.hypot(dx, dy)
    if norm <= EPS:
        return None
    return (dx / norm, dy / norm)


def dist(start, end):
    return math.hypot(end[0] - start[0], end[1] - start[1])


def along(origin, direction, distance):
    return (origin[0] + direction[0] * distance, origin[1] + direction[1] * distance)


def project(target, origin, direction):
    """Distance from `origin` to the foot of `target` on the axis `direction`."""
    return (target[0] - origin[0]) * direction[0] + (target[1] - origin[1]) * direction[
        1
    ]


def number(value):
    """Return a finite float, or None when the value is not a number."""
    if isinstance(value, bool) or not isinstance(value, (int, float)):
        return None
    value = float(value)
    return value if math.isfinite(value) else None


# --- walls cut by openings ---------------------------------------------------------------


def merge_intervals(intervals, length):
    """Clip spans to the wall and merge the ones that touch or overlap."""
    clipped = []
    for low, high in intervals:
        low, high = max(0.0, low), min(length, high)
        if high - low > EPS:
            clipped.append((low, high))
    clipped.sort()
    merged = []
    for low, high in clipped:
        if merged and low <= merged[-1][1] + EPS:
            merged[-1] = (merged[-1][0], max(merged[-1][1], high))
        else:
            merged.append((low, high))
    return merged


def cut_spans(start, end, intervals):
    """Return the pieces of the wall left after the spans are removed (§5 step 2)."""
    direction = unit(start, end)
    if direction is None:
        return []
    length = dist(start, end)
    pieces = []
    cursor = 0.0
    for low, high in merge_intervals(intervals, length):
        if low > cursor + EPS:
            pieces.append(
                (along(start, direction, cursor), along(start, direction, low))
            )
        cursor = max(cursor, high)
    if cursor < length - EPS:
        pieces.append(
            (along(start, direction, cursor), along(start, direction, length))
        )
    return pieces


# --- door swing (§6) ---------------------------------------------------------------------


def arc_points(center, first, second, radius, steps=ARC_STEPS):
    """Sample the quarter arc from `first` to `second` around `center`."""
    a0 = math.atan2(first[1], first[0])
    a1 = math.atan2(second[1], second[0])
    delta = a1 - a0
    while delta > math.pi:
        delta -= 2.0 * math.pi
    while delta < -math.pi:
        delta += 2.0 * math.pi
    points = []
    for step in range(steps + 1):
        angle = a0 + delta * step / steps
        points.append(
            (center[0] + radius * math.cos(angle), center[1] + radius * math.sin(angle))
        )
    return points


def swing_geometry(opening, start, end):
    """Return (leaf, arc points) for a door with a swing, or (None, None)."""
    swing = opening.get("swing")
    if not isinstance(swing, dict):
        return None, None
    hinge_name = swing.get("hinge")
    side = swing.get("side")
    direction = unit(start, end)
    if direction is None:
        return None, None
    if side == "left":
        sideways = (-direction[1], direction[0])
    elif side == "right":
        sideways = (direction[1], -direction[0])
    else:
        return None, None
    if hinge_name == "start":
        hinge, toward = start, direction
    elif hinge_name == "end":
        hinge, toward = end, (-direction[0], -direction[1])
    else:
        return None, None
    width = number(opening.get("width"))
    if width is None:
        width = dist(start, end)
    leaf_end = along(hinge, sideways, width)
    return (hinge, leaf_end), arc_points(hinge, toward, sideways, width)


# --- the plan ----------------------------------------------------------------------------


def wall_axes(level):
    """Map each wall id of a level to its (`start`, `end`) plan points."""
    axes = {}
    for wall in level.get("walls") or []:
        if not isinstance(wall, dict):
            continue
        wall_id = wall.get("id")
        if not isinstance(wall_id, str):
            continue
        axes[wall_id] = (
            point(wall.get("start"), "wall.start"),
            point(wall.get("end"), "wall.end"),
        )
    return axes


def cut_marks(level, axes):
    """Collect the span each known-wall opening removes from its parent wall (§5 step 2)."""
    marks = {wall_id: [] for wall_id in axes}
    for opening in level.get("openings") or []:
        if not isinstance(opening, dict):
            continue
        wall_id = opening.get("wallId")
        if not isinstance(wall_id, str) or wall_id not in axes:
            continue
        if opening.get("kind") not in CUTTING_KINDS:
            continue
        start, end = axes[wall_id]
        direction = unit(start, end)
        if direction is None:
            continue
        first = project(point(opening.get("start"), "opening.start"), start, direction)
        second = project(point(opening.get("end"), "opening.end"), start, direction)
        width = dist(start, end)
        marks[wall_id].append(
            (max(0.0, min(first, second)), min(width, max(first, second)))
        )
    return marks


def level_plan(level):
    """Return the drawing primitives of one level as plan coordinates."""
    axes = wall_axes(level)
    marks = cut_marks(level, axes)

    wall_lines = []
    for wall_id, (start, end) in axes.items():
        wall_lines.extend(cut_spans(start, end, marks[wall_id]))

    symbols = {"door": [], "window": [], "passage": []}
    detached = []
    leaves = []
    arcs = []
    for opening in level.get("openings") or []:
        if not isinstance(opening, dict):
            continue
        kind = opening.get("kind")
        line_class = KIND_CLASS.get(kind) if isinstance(kind, str) else None
        if line_class is None:
            continue
        start = point(opening.get("start"), "opening.start")
        end = point(opening.get("end"), "opening.end")
        symbols[line_class].append((start, end))
        wall_id = opening.get("wallId")
        if not isinstance(wall_id, str) or wall_id not in axes:
            # §5 step 3: no wall is known to host this opening, so it cuts nothing and gets a
            # marker of its own.
            detached.append((line_class, (start, end)))
        if line_class == "door":
            leaf, arc = swing_geometry(opening, start, end)
            if leaf is not None and arc is not None:
                leaves.append(leaf)
                arcs.append(arc)

    polygons = []
    for floor in level.get("floors") or []:
        if not isinstance(floor, dict):
            continue
        corners = floor.get("polygon")
        if not isinstance(corners, list):
            continue
        polygons.append([point(corner, "floor.polygon") for corner in corners])

    labels = []
    for space in level.get("spaces") or []:
        if not isinstance(space, dict):
            continue
        center = point(space.get("center"), "space.center")
        labels.append((center, str(space.get("label", ""))))

    return {
        "walls": wall_lines,
        "wall_ends": wall_end_points(axes),
        "wall_lengths": wall_length_labels(axes),
        "symbols": symbols,
        "detached": detached,
        "leaves": leaves,
        "arcs": arcs,
        "polygons": polygons,
        "labels": labels,
    }


def wall_end_points(axes):
    """Both ends of every wall, as (wall id, side, point) (§5 step 10).

    These are the ends of the wall in the document, not of the pieces step 2 leaves after an
    opening cuts it, so a wall with a door in it keeps a mark at each of its own corners. A wall
    whose start and end are the same point has no direction to mark, so it gives none.
    """
    ends = []
    for wall_id, (start, end) in axes.items():
        if unit(start, end) is None:
            continue
        ends.append((wall_id, "start", start))
        ends.append((wall_id, "end", end))
    return ends


def wall_length_text(meters):
    """The length of a wall as a drawing prints it: meters, two decimals, the unit (§5 step 11)."""
    return f"{meters:.2f} m"


def wall_length_labels(axes):
    """One printed length per wall: which wall, the text, where its box is centred, the angle it
    reads at and its size (§5 step 11).

    The text runs along its wall and is flipped when it would read the wrong way, so a label never
    reads upside down. It sits left of the direction it reads, which is one side for every wall,
    and far enough off the wall line that it clears the wall-end marks of step 10. A short wall
    shrinks its text instead of losing its label.
    """
    labels = []
    for wall_id, (start, end) in axes.items():
        length = dist(start, end)
        if length <= EPS:
            continue
        dx = (end[0] - start[0]) / length
        dy = (end[1] - start[1]) / length
        if abs(dx) <= WALL_AXIS_TOLERANCE:
            dx = 0.0
        if abs(dy) <= WALL_AXIS_TOLERANCE:
            dy = 0.0
        if (dy < 0.0) if dx == 0.0 else (dx < 0.0):
            dx, dy = -dx, -dy

        text = wall_length_text(length)
        room = length - 2.0 * (WALL_END_RADIUS + WALL_LENGTH_CLEARANCE)
        if room > 0.0:
            size = min(
                WALL_LENGTH_MAX_FONT,
                max(WALL_LENGTH_MIN_FONT, room / (len(text) * WALL_LENGTH_ADVANCE)),
            )
        else:
            size = WALL_LENGTH_MIN_FONT

        middle = ((start[0] + end[0]) / 2.0, (start[1] + end[1]) / 2.0)
        off = WALL_END_RADIUS + WALL_LENGTH_CLEARANCE + size / 2.0
        anchor = (middle[0] - dy * off, middle[1] + dx * off)
        labels.append(
            {
                "id": wall_id,
                "text": text,
                "anchor": anchor,
                "angle": math.degrees(math.atan2(dy, dx)),
                "size": size,
            }
        )
    return labels


def bounds(plan):
    """Plan-coordinate bounds of everything that is drawn."""
    xs = []
    ys = []
    segments = list(plan["walls"]) + list(plan["leaves"])
    for line_class in plan["symbols"]:
        segments.extend(plan["symbols"][line_class])
    for start, end in segments:
        xs.extend((start[0], end[0]))
        ys.extend((start[1], end[1]))
    for polygon in plan["polygons"]:
        for corner in polygon:
            xs.append(corner[0])
            ys.append(corner[1])
    for _, _, corner in plan["wall_ends"]:
        xs.append(corner[0])
        ys.append(corner[1])
    for label in plan["wall_lengths"]:
        xs.append(label["anchor"][0])
        ys.append(label["anchor"][1])
    if not xs:
        return (0.0, 0.0, 1.0, 1.0)
    return (min(xs), min(ys), max(xs), max(ys))


def line_element(line_class, segment, extra=""):
    start, end = segment
    return (
        f'<line class="{line_class}"{extra} x1="{fmt(start[0])}" y1="{fmt(start[1])}"'
        f' x2="{fmt(end[0])}" y2="{fmt(end[1])}"/>'
    )


def tick_elements(segment, half=0.06):
    """A short tick across each end of a span that lies in no wall (§5 step 3)."""
    start, end = segment
    direction = unit(start, end)
    if direction is None:
        return []
    normal = (-direction[1], direction[0])
    return [
        line_element(
            "span-tick", (along(point, normal, half), along(point, normal, -half))
        )
        for point in (start, end)
    ]


def legend_rows(plan):
    """One sample class and one label per symbol this level uses (§5 step 9)."""
    detached = [line_class for line_class, _ in plan["detached"]]
    rows = [("legend-wall", "Wall"), ("legend-wall-end", "Wall end")]
    if len(plan["symbols"]["door"]) > detached.count("door"):
        rows.append(("legend-door", "Door"))
    if detached.count("door"):
        rows.append(("legend-door-detached", "Door (no wall found)"))
    if plan["symbols"]["window"]:
        rows.append(("legend-window", "Window"))
    if plan["symbols"]["passage"]:
        rows.append(("legend-passage", "Opening"))
    return rows


def render(plan):
    """Render one level as SVG text."""
    min_x, min_y, max_x, max_y = bounds(plan)
    pad = 0.2
    min_x -= pad
    min_y -= pad
    max_x += pad
    max_y += pad
    width = max_x - min_x
    # §5 step 9: the legend takes its own band below the plan, so it can cover no plan line.
    rows = legend_rows(plan)
    legend_row = 0.3
    # The title, one row per sample, and one row for the line under the legend.
    # The title, one row per sample, and one row for each line under the legend.
    legend_height = legend_row * (len(rows) + 3) + 0.2
    height = max_y - min_y + legend_height

    out = []
    # The group flips y so the plan is seen from +z (§3).  Every coordinate inside it is a plan
    # coordinate; the viewBox alone places that group on the page.
    out.append(
        f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="{fmt(min_x)} {fmt(-max_y)}'
        f' {fmt(width)} {fmt(height)}" width="{fmt(width * 10)}mm" height="{fmt(height * 10)}mm">'
    )
    out.append(
        "<style>"
        ".wall{stroke:#222;stroke-width:0.05;stroke-linecap:round}"
        ".door,.window,.passage,.door-leaf{stroke:#c33;stroke-width:0.02}"
        ".door-arc{stroke:#c33;stroke-width:0.01;fill:none;stroke-dasharray:0.05 0.03}"
        ".floor{fill:#f2f2f2;stroke:#ccc;stroke-width:0.01}"
        ".space-label{font:0.18px sans-serif;fill:#444;text-anchor:middle}"
        ".door[data-detached='true'],.window[data-detached='true'],"
        ".passage[data-detached='true']{stroke:#c62828;stroke-dasharray:0.04 0.03}"
        ".span-tick,.legend-tick{stroke:#c62828;stroke-width:0.02}"
        ".wall-end{fill:#222;stroke:none}"
        ".wall-length{fill:#333;font-family:sans-serif;text-anchor:middle}"
        ".legend-label{font:0.14px sans-serif;fill:#333}"
        ".legend-note{fill:#333}"
        ".legend-wall{stroke:#222;stroke-width:0.02}"
        ".legend-wall-end{fill:#222;stroke:none}"
        ".legend-door{stroke:#c33;stroke-width:0.02;stroke-dasharray:0.05 0.05}"
        ".legend-door-detached{stroke:#c62828;stroke-width:0.02;stroke-dasharray:0.04 0.03}"
        ".legend-window{stroke:#c33;stroke-width:0.02}"
        ".legend-passage{stroke:#c33;stroke-width:0.02;stroke-dasharray:0.08 0.06}"
        "</style>"
    )
    out.append('<g transform="scale(1,-1)">')

    for polygon in plan["polygons"]:
        points = " ".join(f"{fmt(x)},{fmt(y)}" for x, y in polygon)
        out.append(f'<polygon class="floor" points="{points}"/>')

    for segment in plan["walls"]:
        out.append(line_element("wall", segment))

    detached = {(line_class, segment) for line_class, segment in plan["detached"]}
    for line_class in ("window", "passage", "door"):
        for segment in plan["symbols"][line_class]:
            if (line_class, segment) in detached:
                out.append(line_element(line_class, segment, ' data-detached="true"'))
                out.extend(tick_elements(segment))
            else:
                out.append(line_element(line_class, segment))

    for arc in plan["arcs"]:
        points = " ".join(f"{fmt(x)},{fmt(y)}" for x, y in arc)
        out.append(f'<polyline class="door-arc" points="{points}"/>')

    for segment in plan["leaves"]:
        out.append(line_element("door-leaf", segment))

    if plan["wall_ends"]:
        out.append('<g id="wall-ends">')
        for wall_id, side, (x, y) in plan["wall_ends"]:
            out.append(
                f'<circle class="wall-end" data-wall="{escape(wall_id)}" data-end="{side}"'
                f' cx="{fmt(x)}" cy="{fmt(y)}" r="{fmt(WALL_END_RADIUS)}"/>'
            )
        out.append("</g>")

    if plan["wall_lengths"]:
        out.append('<g id="wall-lengths">')
        for label in plan["wall_lengths"]:
            anchor_x, anchor_y = label["anchor"]
            out.append(
                f'<text class="wall-length" data-id="{escape(label["id"])}"'
                f' transform="translate({fmt(anchor_x)},{fmt(anchor_y)})'
                f' rotate({fmt(label["angle"])}) scale(1,-1)"'
                f' font-size="{fmt(label["size"])}" font-family="sans-serif"'
                f' text-anchor="middle" dominant-baseline="middle">'
                f"{escape(label['text'])}</text>"
            )
        out.append("</g>")

    for center, label in plan["labels"]:
        out.append(
            f'<text class="space-label" x="0" y="0"'
            f' transform="translate({fmt(center[0])},{fmt(center[1])}) scale(1,-1)">'
            f"{escape(label)}</text>"
        )

    out.append("</g>")

    legend_top = -min_y + pad
    sample = 0.34
    out.append('<g id="legend">')
    out.append(
        f'<text class="legend-label" x="{fmt(min_x)}" y="{fmt(legend_top + 0.14)}">Legend</text>'
    )
    for index, (sample_class, label) in enumerate(rows):
        row_y = legend_top + legend_row * (index + 1)
        if sample_class == "legend-wall-end":
            out.append(
                f'<circle class="{sample_class}" cx="{fmt(min_x + sample / 2)}"'
                f' cy="{fmt(row_y)}" r="{fmt(0.07)}"/>'
            )
        else:
            out.append(
                f'<line class="{sample_class}" x1="{fmt(min_x)}" y1="{fmt(row_y)}"'
                f' x2="{fmt(min_x + sample)}" y2="{fmt(row_y)}"/>'
            )
        if sample_class == "legend-door-detached":
            for tick_x in (min_x, min_x + sample):
                out.append(
                    f'<line class="legend-tick" x1="{fmt(tick_x)}" y1="{fmt(row_y - 0.06)}"'
                    f' x2="{fmt(tick_x)}" y2="{fmt(row_y + 0.06)}"/>'
                )
        out.append(
            f'<text class="legend-label" x="{fmt(min_x + sample + 0.14)}"'
            f' y="{fmt(row_y + 0.05)}">{escape(label)}</text>'
        )
    note_y = legend_top + legend_row * (len(rows) + 1)
    note_font = min(0.12, width / (len(WALL_END_NOTE) * 0.55))
    out.append(
        f'<text class="legend-note" x="{fmt(min_x)}" y="{fmt(note_y)}"'
        f' font-size="{fmt(note_font)}" font-family="sans-serif">{escape(WALL_END_NOTE)}</text>'
    )
    length_note_y = legend_top + legend_row * (len(rows) + 2)
    length_note_font = min(0.12, width / (len(WALL_LENGTH_NOTE) * 0.55))
    out.append(
        f'<text class="legend-note" x="{fmt(min_x)}" y="{fmt(length_note_y)}"'
        f' font-size="{fmt(length_note_font)}" font-family="sans-serif">'
        f"{escape(WALL_LENGTH_NOTE)}</text>"
    )
    out.append("</g>")
    out.append("</svg>")
    return "\n".join(out) + "\n"


def load(path):
    """Read a document and reject a foreign major version (§8)."""
    try:
        with open(path, encoding="utf-8") as handle:
            document = json.load(handle)
    except OSError as error:
        raise DocumentError(f"cannot read {path}: {error}") from None
    except json.JSONDecodeError as error:
        raise DocumentError(f"{path}: not valid JSON: {error}") from None
    if not isinstance(document, dict):
        raise DocumentError(f"{path}: the document is not a JSON object")
    version = document.get("version")
    if not isinstance(version, str) or "." not in version:
        raise DocumentError(f"{path}: missing or malformed version: {version!r}")
    try:
        major = int(version.split(".", 1)[0])
    except ValueError:
        raise DocumentError(
            f"{path}: missing or malformed version: {version!r}"
        ) from None
    # §8: reject a foreign major version, read any document whose major version matches.
    if major != SUPPORTED_MAJOR:
        raise DocumentError(
            f"{path}: unsupported major version {version};"
            f" this reader implements {SUPPORTED_MAJOR}.x"
        )
    return document


def pick_level(document, wanted_index):
    """Return the level to draw: the requested index, or the first level of the document."""
    levels = document.get("levels")
    if not isinstance(levels, list):
        raise DocumentError("the document has no levels to draw")
    known = [level for level in levels if isinstance(level, dict)]
    if not known:
        raise DocumentError("the document has no levels to draw")
    if wanted_index is None:
        return known[0]
    for level in known:
        if level.get("index") == wanted_index:
            return level
    raise DocumentError(f"no level with index {wanted_index} in this document")


def main(argv=None):
    parser = argparse.ArgumentParser(
        description="Print an SVG floor plan for one level of a house-interchange document."
    )
    parser.add_argument("document", help="path to a .house.json document")
    parser.add_argument(
        "--level",
        type=int,
        default=None,
        metavar="INDEX",
        help="level index to draw; the default is the first level in the document",
    )
    options = parser.parse_args(argv)
    try:
        document = load(options.document)
        level = pick_level(document, options.level)
        sys.stdout.write(render(level_plan(level)))
    except DocumentError as error:
        sys.stderr.write(f"house2svg: {error}\n")
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
