#pragma once
// Timing math of the Dev even-spacing trial, kept free of Vulkan and JNI so a host test can drive it (app/src/test/cpp).
// It only looks at when images arrive and are shown, so it is the same for every engine. All times are CLOCK_MONOTONIC
// nanoseconds.
#include <algorithm>
#include <cmath>
#include <cstdint>

namespace fgs {

constexpr int64_t STALE_NS = 500'000'000;
constexpr double MAX_PERIOD_NS = 100e6;
constexpr double MAX_AHEAD_NS = 150e6;
constexpr double PERIOD_SMOOTHING = 1.0 / 16;
constexpr double PERIOD_JUMP = 0.35;
constexpr double DELAY_SMOOTHING = 0.1;
constexpr int WARM_INTERVALS = 8;
constexpr int NEW_RATE_JUMPS = 3;

// Smoothed time between the fresh images of one window. Cursor redraws never get here; two windows that take turns keep it cold.
struct SourcePeriod {
    uint64_t count = 0;
    int64_t window = 0;
    int64_t lastNs = 0;
    double periodNs = 0;
    double jumpNs = 0;
    int intervals = 0;
    int jumps = 0;

    void fresh(int64_t id, int64_t nowNs) {
        const int64_t gap = nowNs - lastNs;
        const bool broken = lastNs == 0 || id != window || gap <= 0 || gap > STALE_NS;
        count++;
        window = id;
        lastNs = nowNs;
        if (broken) { intervals = 0; jumps = 0; return; }

        // Frames may take turns arriving early and late, so an odd gap still counts. Only odd gaps in a row that are like each
        // other are a new frame rate, such as another cap: start over.
        const bool odd = intervals > 0 && std::fabs(gap - periodNs) > periodNs * PERIOD_JUMP;
        jumps = !odd ? 0 : jumps && std::fabs(gap - jumpNs) < jumpNs * PERIOD_JUMP ? jumps + 1 : 1;
        jumpNs = (double)gap;
        if (jumps >= NEW_RATE_JUMPS) { intervals = 0; jumps = 0; }

        if (intervals == 0) periodNs = (double)gap;
        else periodNs += (std::min((double)gap, periodNs * 2) - periodNs) * std::max(PERIOD_SMOOTHING, 1.0 / (intervals + 1));
        intervals++;
    }

    bool warm() const { return intervals >= WARM_INTERVALS; }
};

constexpr uint32_t MAX_MADE = 3;

// What one pass asks for. An image without a time goes out as it does without the trial; the first only has one when its group
// waits for the game's average pace.
struct Plan {
    int64_t arrivalNs = 0;             // when the pass's fresh image arrived; 0 = no fresh image
    int64_t shownNs[MAX_MADE + 1]{};   // refresh each image should reach, the original after the generated ones
    int64_t earliestNs[MAX_MADE + 1]{};// the time to hand to the display for it, 0 = none
    bool planned = false;
};

// Where the refreshes are and how long a fresh image needs to reach the display, learned from the first generated image of
// each pass.
struct DisplayPhase {
    double refreshNs = 0;
    double delayNs = 0;
    int64_t vsyncNs = 0;  // a refresh that happened; 0 = nothing learned yet
    double shortestNs = 0;  // the screen's shortest time between two images, where that is more than one refresh
    double startNs = 0;     // where the last group started, unrounded; 0 = it wasn't planned
    int64_t lastNs = 0;     // the refresh its last image should reach
    uint64_t frame = 0;     // the source frame it was made for

    void reset(double refresh) { *this = {}; refreshNs = refresh; }

    // `queued`: this one may only have waited, for the image one refresh before it or for its own time. Counting the
    // wait as delay would move the next images later, which makes the next wait longer.
    void firstShown(int64_t arrivalNs, int64_t shownNs, bool queued) {
        const double seen = (double)(shownNs - arrivalNs);
        if (seen <= 0 || refreshNs <= 0) return;
        // The image was ready somewhere in the refresh before it was shown, on average in the middle.
        const double middle = seen - refreshNs / 2;
        if (!vsyncNs) delayNs = middle;
        else if (!queued || middle < delayNs) delayNs += (middle - delayNs) * DELAY_SMOOTHING;
        if (!queued) delayNs = std::max(delayNs, seen - refreshNs);
        delayNs = std::min(delayNs, seen);
        vsyncNs = shownNs;
    }

    int64_t refreshAt(double ns) const {
        return vsyncNs + (int64_t)std::llround(std::ceil((ns - vsyncNs) / refreshNs) * refreshNs);
    }

    // `made` generated images and then the original, spread over one source period. Frames that arrive early and late in turns
    // are shown at their average pace: an early group waits, at most two thirds of a period, and slowly gives that back.
    // The idea and its limits are DroidDeck's (sc_layer.c, commits 531d1015 and 55e19ada, GPL-3.0).
    Plan plan(const SourcePeriod& source, int64_t nowNs, uint32_t made) {
        Plan p;
        p.arrivalNs = source.lastNs;
        const double before = startNs, period = source.periodNs;
        const uint64_t frames = source.count - frame;
        startNs = 0;
        frame = source.count;
        if (!vsyncNs || nowNs - vsyncNs > STALE_NS || made > MAX_MADE) return p;

        const double apart = period / (made + 1), step = std::max(refreshNs, shortestNs), ready = source.lastNs + delayNs;
        const int64_t last = lastNs;
        // Where it ends without times. The queue holds less than two groups, so it can't run further ahead than that.
        lastNs = refreshAt(ready + std::clamp(last + step - ready, 0.0, 2 * (made + 1) * step) + made * step);
        // Up to one refresh apart is what the queue does already.
        if (made == 0 || !source.warm() || apart < step * 1.05 || period > MAX_PERIOD_NS) return p;
        // Too far behind, it goes out without times, which Android shows one by one.
        if (last + step - ready > period + step / 2) return p;

        // With hardly a refresh to spare, a group that waits costs an image.
        double wait = 0;
        if (before > 0 && apart >= step * (1 + 0.5 / (made + 1))) {
            wait = std::clamp((before + period * frames - ready) * 31 / 32, 0.0, period * 2 / 3);
        }

        // All are rounded from the unrounded time, so a distance that is no whole number of refreshes spreads out evenly.
        // Of two images with a time that are due in one refresh Android shows only the newer, so each keeps its distance from
        // the one before, also from the last one of the group before.
        const double start = ready + wait;
        int64_t shown[MAX_MADE + 1], previous = last;
        for (uint32_t i = 0; i <= made; i++) {
            shown[i] = previous = std::max(refreshAt(start + i * apart), refreshAt(previous + step - refreshNs / 2));
        }
        const int64_t original = shown[made];
        if (original <= nowNs || original - nowNs > MAX_AHEAD_NS) return p;

        p.planned = true;
        for (uint32_t i = 0; i <= made; i++) {
            p.shownNs[i] = shown[i];
            // Half a refresh early: the display compares with its own prediction, which is never exactly the same.
            if (i || shown[0] > refreshAt(ready)) p.earliestNs[i] = shown[i] - (int64_t)(refreshNs / 2);
        }
        startNs = start;
        lastNs = original;
        return p;
    }
};

}  // namespace fgs
