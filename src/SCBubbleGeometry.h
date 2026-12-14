#pragma once
#include <stdbool.h>

#ifdef __cplusplus
extern "C" {
#endif

typedef struct { double x, y; } SCBubblePoint;
typedef struct { double x, y, width, height; } SCBubbleRect;
typedef enum { SCBubbleSaved, SCBubbleDefault, SCBubbleDrag } SCBubbleSource;
typedef struct {
    SCBubbleRect frame;     // Screen points. Never round the UIKit readback.
    SCBubblePoint requested; // Effective local input before snapping.
    SCBubblePoint local;    // Relative to fullFrame, including for persistence.
    SCBubbleSource source;
} SCBubblePlacement;

// Invalid preferences may fall back. Live drag and display errors must fail.
bool SCBubblePlace(SCBubbleRect full, double scale, SCBubblePoint input,
                   SCBubbleSource source, SCBubblePlacement *out);
bool SCBubbleMatches(SCBubbleRect target, SCBubbleRect actual);

#ifdef __cplusplus
}
#endif
