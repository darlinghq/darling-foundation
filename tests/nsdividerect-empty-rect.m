#import <Foundation/Foundation.h>
#include <math.h>
#include <stdio.h>

static int failures = 0;

static BOOL rectNear(NSRect got, NSRect exp) {
    if (isnan(got.origin.x) || isnan(got.origin.y) ||
        isnan(got.size.width) || isnan(got.size.height))
        return NO;
    return fabs(got.origin.x - exp.origin.x) <= 1e-6 &&
           fabs(got.origin.y - exp.origin.y) <= 1e-6 &&
           fabs(got.size.width - exp.size.width) <= 1e-6 &&
           fabs(got.size.height - exp.size.height) <= 1e-6;
}

static const char *edgeName(NSRectEdge e) {
    switch (e) {
    case NSMinXEdge: return "minX";
    case NSMaxXEdge: return "maxX";
    case NSMinYEdge: return "minY";
    case NSMaxYEdge: return "maxY";
    default: return "?";
    }
}

typedef struct {
    const char *label;
    NSRect inRect;
    CGFloat amount;
    NSRectEdge edge;
    NSRect expSlice;
    NSRect expRem;
} DivideCase;

#define R(x, y, w, h) { { (x), (y) }, { (w), (h) } }

int main(void) {
    setvbuf(stdout, NULL, _IONBF, 0);
    @autoreleasepool {
        // All 64 macOS 26.1 observations for zero-sized and negative-dimension rects,
        // plus standard positive rect cases across all four edges.
        static const DivideCase cases[] = {
            // w0: (10, 20, 0, 27)
            { "w0", R(10, 20, 0, 27), 1, NSMinXEdge, R(10, 20, 0, 27), R(10, 20, 0, 27) },
            { "w0", R(10, 20, 0, 27), 82, NSMinXEdge, R(10, 20, 0, 27), R(10, 20, 0, 27) },
            { "w0", R(10, 20, 0, 27), -3, NSMinXEdge, R(10, 20, -3, 27), R(7, 20, 3, 27) },
            { "w0", R(10, 20, 0, 27), 999, NSMinXEdge, R(10, 20, 0, 27), R(10, 20, 0, 27) },
            { "w0", R(10, 20, 0, 27), 1, NSMaxXEdge, R(10, 20, 0, 27), R(10, 20, 0, 27) },
            { "w0", R(10, 20, 0, 27), 82, NSMaxXEdge, R(10, 20, 0, 27), R(10, 20, 0, 27) },
            { "w0", R(10, 20, 0, 27), -3, NSMaxXEdge, R(13, 20, -3, 27), R(10, 20, 3, 27) },
            { "w0", R(10, 20, 0, 27), 999, NSMaxXEdge, R(10, 20, 0, 27), R(10, 20, 0, 27) },
            { "w0", R(10, 20, 0, 27), 1, NSMinYEdge, R(10, 20, 0, 1), R(10, 21, 0, 26) },
            { "w0", R(10, 20, 0, 27), 82, NSMinYEdge, R(10, 20, 0, 27), R(10, 47, 0, 0) },
            { "w0", R(10, 20, 0, 27), -3, NSMinYEdge, R(10, 20, 0, -3), R(10, 17, 0, 30) },
            { "w0", R(10, 20, 0, 27), 999, NSMinYEdge, R(10, 20, 0, 27), R(10, 47, 0, 0) },
            { "w0", R(10, 20, 0, 27), 1, NSMaxYEdge, R(10, 46, 0, 1), R(10, 20, 0, 26) },
            { "w0", R(10, 20, 0, 27), 82, NSMaxYEdge, R(10, 20, 0, 27), R(10, 20, 0, 0) },
            { "w0", R(10, 20, 0, 27), -3, NSMaxYEdge, R(10, 50, 0, -3), R(10, 20, 0, 30) },
            { "w0", R(10, 20, 0, 27), 999, NSMaxYEdge, R(10, 20, 0, 27), R(10, 20, 0, 0) },

            // h0: (10, 20, 185, 0)
            { "h0", R(10, 20, 185, 0), 1, NSMinXEdge, R(10, 20, 1, 0), R(11, 20, 184, 0) },
            { "h0", R(10, 20, 185, 0), 82, NSMinXEdge, R(10, 20, 82, 0), R(92, 20, 103, 0) },
            { "h0", R(10, 20, 185, 0), -3, NSMinXEdge, R(10, 20, -3, 0), R(7, 20, 188, 0) },
            { "h0", R(10, 20, 185, 0), 999, NSMinXEdge, R(10, 20, 185, 0), R(195, 20, 0, 0) },
            { "h0", R(10, 20, 185, 0), 1, NSMaxXEdge, R(194, 20, 1, 0), R(10, 20, 184, 0) },
            { "h0", R(10, 20, 185, 0), 82, NSMaxXEdge, R(113, 20, 82, 0), R(10, 20, 103, 0) },
            { "h0", R(10, 20, 185, 0), -3, NSMaxXEdge, R(198, 20, -3, 0), R(10, 20, 188, 0) },
            { "h0", R(10, 20, 185, 0), 999, NSMaxXEdge, R(10, 20, 185, 0), R(10, 20, 0, 0) },
            { "h0", R(10, 20, 185, 0), 1, NSMinYEdge, R(10, 20, 185, 0), R(10, 20, 185, 0) },
            { "h0", R(10, 20, 185, 0), 82, NSMinYEdge, R(10, 20, 185, 0), R(10, 20, 185, 0) },
            { "h0", R(10, 20, 185, 0), -3, NSMinYEdge, R(10, 20, 185, -3), R(10, 17, 185, 3) },
            { "h0", R(10, 20, 185, 0), 999, NSMinYEdge, R(10, 20, 185, 0), R(10, 20, 185, 0) },
            { "h0", R(10, 20, 185, 0), 1, NSMaxYEdge, R(10, 20, 185, 0), R(10, 20, 185, 0) },
            { "h0", R(10, 20, 185, 0), 82, NSMaxYEdge, R(10, 20, 185, 0), R(10, 20, 185, 0) },
            { "h0", R(10, 20, 185, 0), -3, NSMaxYEdge, R(10, 23, 185, -3), R(10, 20, 185, 3) },
            { "h0", R(10, 20, 185, 0), 999, NSMaxYEdge, R(10, 20, 185, 0), R(10, 20, 185, 0) },

            // wh0: (10, 20, 0, 0)
            { "wh0", R(10, 20, 0, 0), 1, NSMinXEdge, R(10, 20, 0, 0), R(10, 20, 0, 0) },
            { "wh0", R(10, 20, 0, 0), 82, NSMinXEdge, R(10, 20, 0, 0), R(10, 20, 0, 0) },
            { "wh0", R(10, 20, 0, 0), -3, NSMinXEdge, R(10, 20, -3, 0), R(7, 20, 3, 0) },
            { "wh0", R(10, 20, 0, 0), 999, NSMinXEdge, R(10, 20, 0, 0), R(10, 20, 0, 0) },
            { "wh0", R(10, 20, 0, 0), 1, NSMaxXEdge, R(10, 20, 0, 0), R(10, 20, 0, 0) },
            { "wh0", R(10, 20, 0, 0), 82, NSMaxXEdge, R(10, 20, 0, 0), R(10, 20, 0, 0) },
            { "wh0", R(10, 20, 0, 0), -3, NSMaxXEdge, R(13, 20, -3, 0), R(10, 20, 3, 0) },
            { "wh0", R(10, 20, 0, 0), 999, NSMaxXEdge, R(10, 20, 0, 0), R(10, 20, 0, 0) },
            { "wh0", R(10, 20, 0, 0), 1, NSMinYEdge, R(10, 20, 0, 0), R(10, 20, 0, 0) },
            { "wh0", R(10, 20, 0, 0), 82, NSMinYEdge, R(10, 20, 0, 0), R(10, 20, 0, 0) },
            { "wh0", R(10, 20, 0, 0), -3, NSMinYEdge, R(10, 20, 0, -3), R(10, 17, 0, 3) },
            { "wh0", R(10, 20, 0, 0), 999, NSMinYEdge, R(10, 20, 0, 0), R(10, 20, 0, 0) },
            { "wh0", R(10, 20, 0, 0), 1, NSMaxYEdge, R(10, 20, 0, 0), R(10, 20, 0, 0) },
            { "wh0", R(10, 20, 0, 0), 82, NSMaxYEdge, R(10, 20, 0, 0), R(10, 20, 0, 0) },
            { "wh0", R(10, 20, 0, 0), -3, NSMaxYEdge, R(10, 23, 0, -3), R(10, 20, 0, 3) },
            { "wh0", R(10, 20, 0, 0), 999, NSMaxYEdge, R(10, 20, 0, 0), R(10, 20, 0, 0) },

            // negW: (10, 20, -5, 27)
            { "negW", R(10, 20, -5, 27), 1, NSMinXEdge, R(10, 20, -5, 27), R(5, 20, 0, 27) },
            { "negW", R(10, 20, -5, 27), 82, NSMinXEdge, R(10, 20, -5, 27), R(5, 20, 0, 27) },
            { "negW", R(10, 20, -5, 27), -3, NSMinXEdge, R(10, 20, -5, 27), R(5, 20, 0, 27) },
            { "negW", R(10, 20, -5, 27), 999, NSMinXEdge, R(10, 20, -5, 27), R(5, 20, 0, 27) },
            { "negW", R(10, 20, -5, 27), 1, NSMaxXEdge, R(10, 20, -5, 27), R(10, 20, 0, 27) },
            { "negW", R(10, 20, -5, 27), 82, NSMaxXEdge, R(10, 20, -5, 27), R(10, 20, 0, 27) },
            { "negW", R(10, 20, -5, 27), -3, NSMaxXEdge, R(10, 20, -5, 27), R(10, 20, 0, 27) },
            { "negW", R(10, 20, -5, 27), 999, NSMaxXEdge, R(10, 20, -5, 27), R(10, 20, 0, 27) },
            { "negW", R(10, 20, -5, 27), 1, NSMinYEdge, R(10, 20, -5, 1), R(10, 21, -5, 26) },
            { "negW", R(10, 20, -5, 27), 82, NSMinYEdge, R(10, 20, -5, 27), R(10, 47, -5, 0) },
            { "negW", R(10, 20, -5, 27), -3, NSMinYEdge, R(10, 20, -5, -3), R(10, 17, -5, 30) },
            { "negW", R(10, 20, -5, 27), 999, NSMinYEdge, R(10, 20, -5, 27), R(10, 47, -5, 0) },
            { "negW", R(10, 20, -5, 27), 1, NSMaxYEdge, R(10, 46, -5, 1), R(10, 20, -5, 26) },
            { "negW", R(10, 20, -5, 27), 82, NSMaxYEdge, R(10, 20, -5, 27), R(10, 20, -5, 0) },
            { "negW", R(10, 20, -5, 27), -3, NSMaxYEdge, R(10, 50, -5, -3), R(10, 20, -5, 30) },
            { "negW", R(10, 20, -5, 27), 999, NSMaxYEdge, R(10, 20, -5, 27), R(10, 20, -5, 0) },

            // Positive rect (10, 20, 50, 30)
            { "pos", R(10, 20, 50, 30), 12, NSMinXEdge, R(10, 20, 12, 30), R(22, 20, 38, 30) },
            { "pos", R(10, 20, 50, 30), 50, NSMinXEdge, R(10, 20, 50, 30), R(60, 20, 0, 30) },
            { "pos", R(10, 20, 50, 30), 999, NSMinXEdge, R(10, 20, 50, 30), R(60, 20, 0, 30) },
            { "pos", R(10, 20, 50, 30), 0, NSMinXEdge, R(10, 20, 0, 30), R(10, 20, 50, 30) },
            { "pos", R(10, 20, 50, 30), -3, NSMinXEdge, R(10, 20, -3, 30), R(7, 20, 53, 30) },

            { "pos", R(10, 20, 50, 30), 12, NSMaxXEdge, R(48, 20, 12, 30), R(10, 20, 38, 30) },
            { "pos", R(10, 20, 50, 30), 50, NSMaxXEdge, R(10, 20, 50, 30), R(10, 20, 0, 30) },
            { "pos", R(10, 20, 50, 30), 999, NSMaxXEdge, R(10, 20, 50, 30), R(10, 20, 0, 30) },
            { "pos", R(10, 20, 50, 30), 0, NSMaxXEdge, R(60, 20, 0, 30), R(10, 20, 50, 30) },
            { "pos", R(10, 20, 50, 30), -3, NSMaxXEdge, R(63, 20, -3, 30), R(10, 20, 53, 30) },

            { "pos", R(10, 20, 50, 30), 12, NSMinYEdge, R(10, 20, 50, 12), R(10, 32, 50, 18) },
            { "pos", R(10, 20, 50, 30), 30, NSMinYEdge, R(10, 20, 50, 30), R(10, 50, 50, 0) },
            { "pos", R(10, 20, 50, 30), 999, NSMinYEdge, R(10, 20, 50, 30), R(10, 50, 50, 0) },
            { "pos", R(10, 20, 50, 30), 0, NSMinYEdge, R(10, 20, 50, 0), R(10, 20, 50, 30) },
            { "pos", R(10, 20, 50, 30), -3, NSMinYEdge, R(10, 20, 50, -3), R(10, 17, 50, 33) },

            { "pos", R(10, 20, 50, 30), 12, NSMaxYEdge, R(10, 38, 50, 12), R(10, 20, 50, 18) },
            { "pos", R(10, 20, 50, 30), 30, NSMaxYEdge, R(10, 20, 50, 30), R(10, 20, 50, 0) },
            { "pos", R(10, 20, 50, 30), 999, NSMaxYEdge, R(10, 20, 50, 30), R(10, 20, 50, 0) },
            { "pos", R(10, 20, 50, 30), 0, NSMaxYEdge, R(10, 50, 50, 0), R(10, 20, 50, 30) },
            { "pos", R(10, 20, 50, 30), -3, NSMaxYEdge, R(10, 53, 50, -3), R(10, 20, 50, 33) },
        };

        size_t count = sizeof(cases) / sizeof(cases[0]);
        for (size_t i = 0; i < count; i++) {
            const DivideCase *c = &cases[i];
            NSRect slice = NSMakeRect(-999, -999, -999, -999);
            NSRect rem = NSMakeRect(-999, -999, -999, -999);
            NSDivideRect(c->inRect, &slice, &rem, c->amount, c->edge);
            if (!rectNear(slice, c->expSlice) || !rectNear(rem, c->expRem)) {
                failures++;
                if (failures <= 12) {
                    printf("FAIL[%zu] %s in=(%.1f,%.1f,%.1f,%.1f) amt=%.1f edge=%s "
                           "got slice=(%.1f,%.1f,%.1f,%.1f) rem=(%.1f,%.1f,%.1f,%.1f) "
                           "exp slice=(%.1f,%.1f,%.1f,%.1f) rem=(%.1f,%.1f,%.1f,%.1f)\n",
                           i, c->label,
                           c->inRect.origin.x, c->inRect.origin.y, c->inRect.size.width, c->inRect.size.height,
                           c->amount, edgeName(c->edge),
                           slice.origin.x, slice.origin.y, slice.size.width, slice.size.height,
                           rem.origin.x, rem.origin.y, rem.size.width, rem.size.height,
                           c->expSlice.origin.x, c->expSlice.origin.y, c->expSlice.size.width, c->expSlice.size.height,
                           c->expRem.origin.x, c->expRem.origin.y, c->expRem.size.width, c->expRem.size.height);
                }
            }
        }

        if (failures > 0) {
            printf("FAILURES=%d total=%zu\n", failures, count);
            return 1;
        }
        printf("PASS (%zu cases)\n", count);
    }
    return 0;
}
