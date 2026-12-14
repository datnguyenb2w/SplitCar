#include "SCBubbleGeometry.h"
#include <math.h>

static const double side = 56.0;

// Keep the pixel index in the range where adjacent integers are distinguishable.
static bool usable(double x, double scale)
{
    return isfinite(x) && fabs(x) < 0x1p52 && fabs(x * scale) < 0x1p52;
}

static bool axis(double base, double extent, double offset, double scale,
                 double step, double *out)
{
    if (!usable(base, scale) || !usable(extent, scale) || extent < side)
        return false;
    double end = base + extent;
    if (!usable(end, scale) || end <= base) return false;
    // Snap the absolute origin to whole points, never the UIKit readback.
    double lo = ceil(base / step);
    double hi = floor((end - side) / step);
    if (lo > hi) return false;
    double index = round((base + offset) / step);
    double value = fmin(hi, fmax(lo, index)) * step;
    double local = value - base;
    if (!usable(value, scale) || value < base || value + side > end ||
        local > extent - side || base + local != value ||
        (value + side / 2) - side / 2 != value) return false;
    *out = value;
    return true;
}

bool SCBubblePlace(SCBubbleRect full, double scale, SCBubblePoint input,
                   SCBubbleSource source, SCBubblePlacement *out)
{
    if (!out || !isfinite(scale) || scale <= 0 || scale >= 0x1p52 / side)
        return false;
    // For binary doubles the reduced denominator is a power of two.
    // Both edges must land on pixels, so it must divide 56 (1, 2, 4 or 8).
    double step = 1;
    while (step * scale != trunc(step * scale)) {
        if (step == 8) return false;
        step *= 2;
    }
    if (source != SCBubbleSaved && source != SCBubbleDefault && source != SCBubbleDrag)
        return false;
    if (!usable(input.x, scale) || !usable(input.y, scale)) {
        if (source == SCBubbleDrag) return false;
        source = SCBubbleDefault;
    }
    if (source == SCBubbleDefault) {
        input.x = full.width - 70;
        input.y = full.height - 70;
    }
    SCBubbleRect frame = {0, 0, side, side};
    if (!axis(full.x, full.width, input.x, scale, step, &frame.x) ||
        !axis(full.y, full.height, input.y, scale, step, &frame.y)) return false;
    out->requested = input;
    out->frame = frame;
    out->local.x = frame.x - full.x;
    out->local.y = frame.y - full.y;
    out->source = source;
    return true;
}

bool SCBubbleMatches(SCBubbleRect target, SCBubbleRect actual)
{
    return isfinite(target.x) && isfinite(target.y) &&
           target.width == side && target.height == side &&
           actual.x == target.x && actual.y == target.y &&
           actual.width == target.width && actual.height == target.height;
}
