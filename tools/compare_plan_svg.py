#!/usr/bin/env python3
"""Compare two plan SVGs by the plan lines they draw.

    python3 tools/compare_plan_svg.py <a.svg> <b.svg> [--tolerance METERS]

Each `<line>` whose class is one of `wall`, `door`, `window`, `passage` or `door-leaf`
is an unordered pair of points.  The two files are compared per class as multisets, with a
tolerance of 0.001 m by default, and adjacent collinear wall segments count as one segment.
Differences are printed and the exit status is non-zero when the plans differ.

Nothing else in a drawing takes part.  The wall-end marks of SPEC section 5 step 10 are filled
`<circle>` elements in a group of their own, so this comparison reads the wall geometry alone and
a missing or doubled mark does not hide a moved wall.

The SVG is scanned with a small attribute reader rather than an XML library: this tool only
needs the coordinates of the plan lines of files that the app and the reference reader wrote,
and it must stay standard-library only.
"""

import argparse
import math
import re
import sys

CLASSES = ("wall", "door", "window", "passage", "door-leaf")
DEFAULT_TOLERANCE = 0.001

# A `line` element in any namespace, with its attribute text.
LINE_ELEMENT = re.compile(r"<(?:[A-Za-z_][-A-Za-z0-9_.]*:)?line\b([^>]*)>")
ATTRIBUTE = re.compile(
    r"""([A-Za-z_:][-A-Za-z0-9_:.]*)\s*=\s*(?:"([^"]*)"|'([^']*)')"""
)


class CompareError(Exception):
    """An input file that cannot be compared."""


def fmt(value):
    text = f"{round(float(value), 4):.4f}"
    if "." in text:
        text = text.rstrip("0").rstrip(".")
    return "0" if text in ("-0", "") else text


def show(segment):
    (x1, y1), (x2, y2) = segment
    return f"({fmt(x1)},{fmt(y1)})-({fmt(x2)},{fmt(y2)})"


# --- reading -----------------------------------------------------------------------------


def attributes(text):
    """The attributes of a scanned element, as {name: value}."""
    found = {}
    for match in ATTRIBUTE.finditer(text):
        value = match.group(2)
        found[match.group(1)] = value if value is not None else match.group(3) or ""
    return found


def number(values, key, path):
    value = values.get(key)
    if value is None:
        raise CompareError(f"{path}: <line> is missing {key}")
    try:
        return float(value)
    except ValueError:
        raise CompareError(
            f"{path}: <line> has a non-numeric {key}: {value!r}"
        ) from None


def load(path):
    """Return {class: [segment, ...]} for the plan lines of one SVG."""
    try:
        with open(path, encoding="utf-8") as handle:
            text = handle.read()
    except OSError as error:
        raise CompareError(f"cannot read {path}: {error}") from None
    if "</svg>" not in text:
        raise CompareError(f"{path}: not a complete SVG document")
    found = {name: [] for name in CLASSES}
    for element in LINE_ELEMENT.finditer(text):
        values = attributes(element.group(1))
        names = [
            token for token in (values.get("class") or "").split() if token in CLASSES
        ]
        if not names:
            continue
        segment = (
            (number(values, "x1", path), number(values, "y1", path)),
            (number(values, "x2", path), number(values, "y2", path)),
        )
        for name in names:
            found[name].append(segment)
    return found


# --- wall merging ------------------------------------------------------------------------


def near(point, other, tolerance):
    return (
        abs(point[0] - other[0]) <= tolerance and abs(point[1] - other[1]) <= tolerance
    )


def distance_to_line(point, origin, direction):
    """Perpendicular distance from `point` to the line through `origin`."""
    dx, dy = point[0] - origin[0], point[1] - origin[1]
    return abs(dx * direction[1] - dy * direction[0])


def unite(first, second, tolerance):
    """Return the union of two adjacent collinear segments, or None."""
    for index_a in (0, 1):
        shared = first[index_a]
        far_first = first[1 - index_a]
        for index_b in (0, 1):
            if not near(shared, second[index_b], tolerance):
                continue
            far_second = second[1 - index_b]
            direction = (far_first[0] - shared[0], far_first[1] - shared[1])
            length = math.hypot(direction[0], direction[1])
            if length <= tolerance:
                continue
            direction = (direction[0] / length, direction[1] / length)
            if distance_to_line(far_second, shared, direction) <= tolerance:
                return (far_first, far_second)
    return None


def merge_collinear(segments, tolerance):
    """Join the segments that meet end to end on one line, until none are left to join."""
    remaining = list(segments)
    joined = True
    while joined:
        joined = False
        for index, first in enumerate(remaining):
            for other in range(index + 1, len(remaining)):
                union = unite(first, remaining[other], tolerance)
                if union is None:
                    continue
                remaining[index] = union
                del remaining[other]
                joined = True
                break
            if joined:
                break
    return remaining


# --- comparing ---------------------------------------------------------------------------


def same(first, second, tolerance):
    return (
        near(first[0], second[0], tolerance) and near(first[1], second[1], tolerance)
    ) or (near(first[0], second[1], tolerance) and near(first[1], second[0], tolerance))


def difference(left, right, tolerance):
    """Return (only_left, only_right) for two multisets compared with a tolerance."""
    used = [False] * len(right)
    only_left = []
    for candidate in left:
        match = -1
        for index, other in enumerate(right):
            if not used[index] and same(candidate, other, tolerance):
                match = index
                break
        if match < 0:
            only_left.append(candidate)
        else:
            used[match] = True
    only_right = [other for index, other in enumerate(right) if not used[index]]
    return only_left, only_right


def compare(path_a, path_b, tolerance):
    """Print every difference between two plans and report how many were found."""
    left = load(path_a)
    right = load(path_b)
    reported = 0
    for name in CLASSES:
        segments_a = left[name]
        segments_b = right[name]
        if name == "wall":
            # Adjacent collinear wall segments count as one segment.
            segments_a = merge_collinear(segments_a, tolerance)
            segments_b = merge_collinear(segments_b, tolerance)
        only_a, only_b = difference(segments_a, segments_b, tolerance)
        if not only_a and not only_b:
            continue
        reported += len(only_a) + len(only_b)
        print(f"{name}: {path_a} has {len(segments_a)}, {path_b} has {len(segments_b)}")
        for segment in only_a:
            print(f"{name}: only in {path_a}: {show(segment)}")
        for segment in only_b:
            print(f"{name}: only in {path_b}: {show(segment)}")
    if reported:
        print(f"plans differ: {reported} difference(s) within {fmt(tolerance)} m")
    return reported


def main(argv=None):
    parser = argparse.ArgumentParser(
        description="Compare two plan SVGs by their line classes."
    )
    parser.add_argument("a", help="first plan SVG")
    parser.add_argument("b", help="second plan SVG")
    parser.add_argument(
        "--tolerance",
        type=float,
        default=DEFAULT_TOLERANCE,
        metavar="METERS",
        help=f"point tolerance in meters; the default is {DEFAULT_TOLERANCE}",
    )
    options = parser.parse_args(argv)
    try:
        reported = compare(options.a, options.b, options.tolerance)
    except CompareError as error:
        sys.stderr.write(f"compare_plan_svg: {error}\n")
        return 2
    return 1 if reported else 0


if __name__ == "__main__":
    sys.exit(main())
