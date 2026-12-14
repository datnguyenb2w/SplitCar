#include "SCBubbleGeometry.h"
#include <math.h>

static const double side = 56.0;

// Keep the pixel index in the range where adjacent integers are distinguishable.
static bool usable(double x, double scale)
{
    return isfinite(x) && fabs(x) < 0x1p52 && fabs(x * scale) < 0x1p52;
}

static bool axis(double base, double extent, double offset, double scale, double *out)
{
    if (!usable(base, scale) || !usable(extent, scale) || extent < side)
        return false;
    double end = base + extent;
    if (!usable(end, scale) || end <= base) return false;
    double lo = ceil(base * scale);
    double hi = floor((end - side) * scale);
    if (lo > hi) return false;

    // Clamp in integer pixels, so snapping at the edge cannot cross the boundary.
    double pixel = round((base + offset) * scale);
    double value = fmin(hi, fmax(lo, pixel)) / scale;
    if (!isfinite(value) || value < base || value + side > end) return false;
    *out = value;
    return true;
}

bool SCBubblePlace(SCBubbleRect full, double scale, SCBubblePoint input,
                   SCBubbleSource source, SCBubblePlacement *out)
{
    if (!out || !isfinite(scale) || scale <= 0 || !isfinite(1.0 / scale))
        return false;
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
    if (!axis(full.x, full.width, input.x, scale, &frame.x) ||
        !axis(full.y, full.height, input.y, scale, &frame.y)) return false;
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
