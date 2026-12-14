// cc -std=c11 -Wall -Wextra -Werror tests/bubble_geometry_test.c src/SCBubbleGeometry.c -lm -o /tmp/bubble
#include "../src/SCBubbleGeometry.h"
#include <float.h>
#include <math.h>
#include <stdio.h>
#include <stdlib.h>

static unsigned checks;
#define CHECK(expr) do { ++checks; if (!(expr)) { \
    fprintf(stderr, "FAIL line %d: %s\n", __LINE__, #expr); exit(1); } } while (0)

static const SCBubbleRect screen = {0, 0, 800, 480};

static void expect(SCBubbleRect area, double scale, double x, double y,
                   double expectedX, double expectedY, SCBubbleSource expectedSource)
{
    SCBubblePoint input = {x, y};
    SCBubblePlacement result, replay;
    CHECK(SCBubblePlace(area, scale, input, SCBubbleSaved, &result));
    CHECK(result.source == expectedSource);
    CHECK(result.frame.x == expectedX && result.frame.y == expectedY);
    CHECK(result.frame.width == 56 && result.frame.height == 56);
    CHECK(SCBubblePlace(area, scale, result.local, SCBubbleSaved, &replay));
    CHECK(replay.frame.x == expectedX && replay.frame.y == expectedY);
}

// Claude's T4 examples. Expected point coordinates come from the case table,
// not from the placement routine. No UIKit runs in this executable.
static void t4Cases(void)
{
    const SCBubbleRect car = {0,0,640,240};
    const double x[] = {512, 512, 512};
    const double y[] = {142, 142, 142};
    const SCBubblePoint old = {512.3,141.7};
    for (int i=0; i<3; ++i) {
        double s = i+1;
        SCBubblePlacement drag, reconnect;
        CHECK(SCBubblePlace(car, s, old, SCBubbleDrag, &drag)); // A1
        CHECK(drag.local.x == x[i] && drag.local.y == y[i]);
        expect(car, s, 0,0,0,0, SCBubbleSaved); // A2
        expect(car, s, 584,184,584,184, SCBubbleSaved);
        expect(car, s, 630,-5,584,0, SCBubbleSaved); // A3
        expect(car, s, 583.99,183.99,584,184, SCBubbleSaved);
        expect(car, s, old.x,old.y,x[i],y[i], SCBubbleSaved); // A4

        // D1: synthetic pixel readback only. Compare legacy raw target and
        // #3 after persisting the verified local position of #2.
        SCBubbleRect readback = {x[i],y[i],56,56};
        SCBubbleRect legacy = {old.x,old.y,56,56};
        CHECK(!SCBubbleMatches(legacy, readback));
        CHECK(SCBubbleMatches(drag.frame, readback));
        CHECK(SCBubblePlace(car, s, drag.local, SCBubbleSaved, &reconnect));
        CHECK(SCBubbleMatches(reconnect.frame, readback));
    }
    expect((SCBubbleRect){0,0,320,160}, 2, old.x,old.y,264,104, SCBubbleSaved); // A5
    expect((SCBubbleRect){50,30,640,240}, 2, old.x,old.y,562,172, SCBubbleSaved); // A6
    expect(car, 1, NAN,10,570,170, SCBubbleDefault); // B1
    expect(car, 2, INFINITY,-INFINITY,570,170, SCBubbleDefault); // B2
    // B3: default path after rejecting malformed preferences in Objective-C.
    SCBubblePlacement def;
    CHECK(SCBubblePlace(car, 1, (SCBubblePoint){0,0}, SCBubbleDefault, &def));
    CHECK(def.frame.x == 570 && def.frame.y == 170);
    expect(car, 3, 1e12,-1e12,584,0, SCBubbleSaved); // B4
    // B5/B6 covered by invalid scale and invalid region checks in main.
    SCBubbleRect t = {512,142,56,56};
    CHECK(!SCBubbleMatches(t,car)); // C1
    CHECK(!SCBubbleMatches(t,(SCBubbleRect){512,142,57,57})); // C2
    CHECK(!SCBubbleMatches(t,(SCBubbleRect){512,142,55,55}));
    CHECK(!SCBubbleMatches(t,(SCBubbleRect){513,142,56,56})); // C3
    CHECK(SCBubbleMatches(t,t)); // C6: synthetic change after initial match
    CHECK(!SCBubbleMatches(t,(SCBubbleRect){512,142.125,56,56}));
}

// Arithmetic model only: an assumed center and bounds, not UIKit.
static double centerRoundTrip(double origin)
{
    volatile double center = origin + 28;
    return center - 28;
}

static void wholePointCases(void)
{
    SCBubblePlacement out, saved;
    SCBubblePoint zero = {0,0};
    CHECK(centerRoundTrip(31.0/3) != 31.0/3); // negative control for R1
    expect(screen, 1.5, 11.4,13.3,12,14, SCBubbleSaved);
    expect(screen, 1.25, 11.4,13.3,12,12, SCBubbleSaved);
    expect(screen, 1.125, 11.4,13.3,8,16, SCBubbleSaved);
    CHECK(!SCBubblePlace(screen, 1.2, zero, SCBubbleSaved, &out));
    CHECK(!SCBubblePlace(screen, nextafter(3,4), zero, SCBubbleSaved, &out));
    CHECK(!SCBubblePlace(screen, DBL_MIN, zero, SCBubbleSaved, &out));
    CHECK(!SCBubblePlace(screen, 0x1p52, zero, SCBubbleSaved, &out));
    CHECK(!SCBubblePlace((SCBubbleRect){0.25,0,56.5,80}, 3, zero, SCBubbleDrag, &out));
    CHECK(!SCBubblePlace((SCBubbleRect){1,1,56,56}, 1.5, zero, SCBubbleDrag, &out));
    expect((SCBubbleRect){0.25,-1.75,56.75,56.75}, 3, 12,-2,1,-1, SCBubbleSaved);
    expect((SCBubbleRect){-5.25,1.25,57.5,57.5}, 1.5, 0,0,-4,2, SCBubbleSaved);
    expect((SCBubbleRect){0,0,56,56}, 2, NAN,10,0,0, SCBubbleDefault);
    CHECK(!SCBubblePlace((SCBubbleRect){0x1p52,0,80,80}, 1, zero, SCBubbleDrag, &out));
    const double scales[] = {1,2,3,1.5,1.25,1.125};
    for (unsigned i=0; i<sizeof scales/sizeof *scales; ++i) {
        double scale = scales[i];
        SCBubbleRect area = {-3.25,2.125,640.5,240.25};
        for (int j=-40; j<=6000; ++j) {
            SCBubblePoint drag = {j/10.0, (6000-j)/30.0};
            CHECK(SCBubblePlace(area, scale, drag, SCBubbleDrag, &out));
            double x = out.frame.x, y = out.frame.y;
            CHECK(x == trunc(x) && y == trunc(y));
            CHECK(x >= -3.25 && x + 56 <= 637.25 && y >= 2.125 && y + 56 <= 242.375);
            CHECK(x*scale == trunc(x*scale) && y*scale == trunc(y*scale));
            SCBubbleRect observed = {centerRoundTrip(x), centerRoundTrip(y), 56,56};
            CHECK(SCBubbleMatches(out.frame, observed));
            CHECK(SCBubblePlace(area, scale, out.local, SCBubbleSaved, &saved));
            CHECK(SCBubbleMatches(saved.frame, observed));
        }
    }
}

int main(void)
{
    wholePointCases();
    t4Cases();
    expect(screen, 1, 10.4, 13.6, 10, 14, SCBubbleSaved);
    expect(screen, 2, 10.4, 13.6, 10, 14, SCBubbleSaved);
    expect(screen, 3, 10.4, 13.6, 10, 14, SCBubbleSaved);
    expect(screen, 2, -5, 9999, 0, 424, SCBubbleSaved);
    expect((SCBubbleRect){100,50,800,480}, 2, 744,424,844,474, SCBubbleSaved);
    expect((SCBubbleRect){0.2,-0.8,80,70}, 2, -3,100,1,13, SCBubbleSaved);
    expect((SCBubbleRect){0,0,320,240}, 1, 730,410,264,184, SCBubbleSaved);
    expect((SCBubbleRect){0,0,56,56}, 3, 123,456,0,0, SCBubbleSaved);
    SCBubblePlacement out;
    SCBubblePoint zero = {0,0};
    CHECK(SCBubblePlace(screen, 2, zero, SCBubbleDefault, &out));
    CHECK(out.frame.x == 730 && out.frame.y == 410);
    double corrupt[] = {NAN, INFINITY, -INFINITY, DBL_MAX, -DBL_MAX};
    for (unsigned i=0; i<sizeof corrupt/sizeof *corrupt; ++i) {
        double v = corrupt[i];
        expect(screen, 2, v, 10, 730,410, SCBubbleDefault);
        expect(screen, 2, 10, v, 730,410, SCBubbleDefault);
        CHECK(!SCBubblePlace(screen, 2, (SCBubblePoint){v,1}, SCBubbleDrag, &out));
        CHECK(!SCBubblePlace(screen, v, zero, SCBubbleSaved, &out));
        CHECK(!SCBubblePlace((SCBubbleRect){v,0,800,480}, 1, zero, SCBubbleSaved, &out));
        CHECK(!SCBubblePlace((SCBubbleRect){0,0,800,v}, 1, zero, SCBubbleSaved, &out));
    }
    CHECK(!SCBubblePlace(screen, 0, zero, SCBubbleSaved, &out));
    CHECK(!SCBubblePlace(screen, -2, zero, SCBubbleSaved, &out));
    CHECK(!SCBubblePlace((SCBubbleRect){0,0,0,0}, 1, zero, SCBubbleDefault, &out));
    CHECK(!SCBubblePlace((SCBubbleRect){0,0,55.99,100}, 1, zero, SCBubbleDefault, &out));
    CHECK(!SCBubblePlace((SCBubbleRect){0.1,0,56,80}, 2, zero, SCBubbleDefault, &out));
    CHECK(!SCBubblePlace(screen, 2, zero, SCBubbleSaved, NULL));

    for (int scale=1; scale<=3; ++scale) {
        for (int corner=0; corner<4; ++corner) {
            double x = (corner & 1) ? 744 : 0;
            double y = (corner & 2) ? 424 : 0;
            expect(screen, scale, x, y, x, y, SCBubbleSaved);
            SCBubblePoint drag = {x ? 1e8 : -1e8, y ? 1e8 : -1e8};
            CHECK(SCBubblePlace(screen, scale, drag, SCBubbleDrag, &out));
            CHECK(out.local.x == x && out.local.y == y);
        }
    }

    // Enumerate all axis positions in a small region independently of the production rounding code.
    for (int s=1; s<=3; ++s) {
        for (int i=-100; i<=200; ++i) {
            double pos = i/16.0;
            SCBubbleRect area = {-2,4,64,64};
            CHECK(SCBubblePlace(area, s, (SCBubblePoint){pos,pos}, SCBubbleDrag, &out));
            CHECK(out.frame.x >= -2 && out.frame.x <= 6 && out.frame.y >= 4 && out.frame.y <= 12);
            CHECK(out.frame.x*s == trunc(out.frame.x*s) && out.frame.y*s == trunc(out.frame.y*s));
            CHECK(out.frame.x == trunc(out.frame.x) && out.frame.y == trunc(out.frame.y));
            for (int j=0; j<=8; ++j) {
                double distance = fabs(j-pos);
                CHECK(fabs(out.frame.x - (-2+pos)) <= distance);
                CHECK(fabs(out.frame.y - (4+pos)) <= distance);
            }
        }
    }
    // Synthetic readbacks, not a simulation of how UIKit actually rounds.
    SCBubbleRect t = {10.5, 14, 56, 56}, a = t;
    CHECK(SCBubbleMatches(t,a));
    a.x = nextafter(t.x, INFINITY); CHECK(!SCBubbleMatches(t,a));
    a = t; a.y -= 0.5; CHECK(!SCBubbleMatches(t,a));
    a = t; a.width = 55.5; CHECK(!SCBubbleMatches(t,a));
    a = t; a.height = nextafter(56, 0); CHECK(!SCBubbleMatches(t,a));
    a = t; a.x = NAN; CHECK(!SCBubbleMatches(t,a));
    CHECK(!SCBubbleMatches(screen,screen));
    printf("PASS: %u geometry checks\n", checks);
    return 0;
}
