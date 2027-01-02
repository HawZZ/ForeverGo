// Host test of even spacing when the game's own frames arrive unevenly. Run: tools/test_framegen.sh
// The arrival patterns are DroidDeck's (tools/tests/test_direct_frame_timing.py, commits 531d1015 and 55e19ada, GPL-3.0).
#undef NDEBUG
#include "framegen_spacing.h"
#include <cassert>
#include <cstdio>
#include <deque>
#include <vector>

using namespace fgs;

static constexpr double MS = 1e6;
static constexpr double REFRESH = 1e9 / 120;
// Images in the swapchain at 2x, from the phone's log; each higher multiplier has one more.
static constexpr size_t IMAGES_2X = 6;

// Android's rules: in order, one image per refresh, except that an image with a requested time isn't held back behind
// another that is due in the same refresh. It replaces that one, which is then never seen.
struct Screen {
    struct Image { int64_t arrival, earliest; double ready; bool first, last, held; int64_t shown; };

    double tick = REFRESH;  // what the display reports as its refresh; images are never closer than REFRESH
    uint32_t made;
    SourcePeriod source;
    DisplayPhase phase;
    std::deque<Image> queue;
    std::vector<Image> shown;
    double clock = 1e9, readyNs = 14 * MS;
    size_t read = 0;
    int lost = 0, dropped = 0, passes = 0, planned = 0;

    Screen(uint32_t generated, double reported) : tick(reported), made(generated) { phase.reset(tick); phase.shortestNs = REFRESH; }

    void refresh() {
        clock += tick;
        if (!shown.empty() && clock - shown.back().shown < REFRESH - tick / 4) return;
        bool latched = false;
        while (!queue.empty()) {
            Image image = queue.front();
            if (image.ready > clock || image.earliest >= clock || (latched && !image.earliest)) break;
            if (latched) { shown.pop_back(); lost++; }
            image.shown = (int64_t)clock;
            shown.push_back(image);
            queue.pop_front();
            latched = true;
        }
    }
    void until(double ns) { while (clock + tick <= ns) refresh(); }

    void pass(double arrivalNs) {
        until(arrivalNs);
        const int64_t arrival = (int64_t)arrivalNs;
        source.fresh(1, arrival);

        // The real image waits for a free buffer as long as it takes, a generated one for a refresh.
        const size_t images = IMAGES_2X - 1 + made;
        double now = arrivalNs + 2 * MS;
        while (queue.size() + 2 > images) { refresh(); now = std::max(now, clock); }
        uint32_t got = 0;
        for (const double limit = now + REFRESH; got < made; got++) {
            while (queue.size() + 3 + got > images && clock + tick <= limit) { refresh(); now = std::max(now, clock); }
            if (queue.size() + 3 + got > images) break;
        }
        dropped += made - got;

        for (; read + 4 < shown.size(); read++) {
            const Image& image = shown[read];
            const bool queued = read && image.shown - shown[read - 1].shown < tick * 1.5;
            if (image.first) phase.firstShown(image.arrival, image.shown, queued || image.held);
        }
        const Plan plan = phase.plan(source, (int64_t)now, got);
        for (uint32_t i = 0; i <= got; i++) {
            queue.push_back({arrival, plan.earliestNs[i], now + readyNs, i == 0, i == got, plan.earliestNs[0] != 0, 0});
        }
        passes++;
        planned += plan.planned;
    }
};

struct Result { double longest = 0, shortest = 1e9, spread = 0, delayMs = 0; int lost = 0, dropped = 0, planned = 0; };

// `next` gives the refreshes of 1/120 s between two frames of the game. Counted over the second half of the run.
template <typename Next>
static Result show(const char* name, uint32_t made, double tick, Next next) {
    Screen screen(made, tick);
    Result r;
    size_t from = 0;
    int lost = 0, dropped = 0;
    double at = 1e9 + 0.3 * REFRESH;
    for (int i = 0; i < 2000; i++) {
        if (i == 1000) { from = screen.shown.size(); lost = screen.lost; dropped = screen.dropped; screen.planned = 0; }
        screen.pass(at += next(i) * REFRESH);
    }
    double sum = 0, squares = 0, delay = 0;
    int n = 0, real = 0;
    for (size_t i = from + 1; i < screen.shown.size(); i++, n++) {
        const double gap = (screen.shown[i].shown - screen.shown[i - 1].shown) / REFRESH;
        r.longest = std::max(r.longest, gap);
        r.shortest = std::min(r.shortest, gap);
        sum += gap;
        squares += gap * gap;
        if (screen.shown[i].last) { delay += (double)(screen.shown[i].shown - screen.shown[i].arrival); real++; }
    }
    r.spread = std::sqrt(std::max(0.0, squares / n - sum / n * sum / n));
    r.delayMs = delay / real / MS;
    r.lost = screen.lost - lost;
    r.dropped = screen.dropped - dropped;
    r.planned = screen.planned / 10;
    printf("%ux %-18s tick %.2f  shortest %.1f longest %4.1f mean %.2f deviation %.2f  lost %d dropped %d  planned %d %%  delay %.1f ms\n",
           made + 1, name, tick / MS, r.shortest, r.longest, sum / n, r.spread, r.lost, r.dropped, r.planned, r.delayMs);
    return r;
}

template <int N>
static Result pattern(const char* name, const int (&apart)[N], uint32_t made, double tick) {
    return show(name, made, tick, [&](int i) { return (double)apart[i % N]; });
}

// Gaps between real frames as a phone logged them at a limit of 25 with LSFG at 2x, standing still, drawn at random.
static Result phone(uint32_t made, double tick) {
    static constexpr int counts[] = {22, 36, 52, 6, 10};
    unsigned seed = 1;
    return show("phone at 25", made, tick, [&](int) {
        seed = seed * 1103515245 + 12345;
        int at = (int)((seed >> 16) % 126), i = 0;
        while (at >= counts[i]) at -= counts[i++];
        return 3.0 + i;
    });
}

int main() {
    for (double tick : {REFRESH, REFRESH / 2}) {
        for (uint32_t made : {1u, 2u}) {
            const bool two = made == 1;
            const Result results[] = {
                pattern("4", {4}, made, tick),
                pattern("9 1 5 5", {9, 1, 5, 5}, made, tick),
                pattern("1 3 6 2", {1, 3, 6, 2}, made, tick),
                pattern("2 2 2 4", {2, 2, 2, 4}, made, tick),
                pattern("2 3 1 2", {2, 3, 1, 2}, made, tick),
                phone(made, tick),
            };
            const Result &steady = results[0], &droid = results[1], &random = results[5];

            for (const Result& r : results) assert(!r.lost);
            // Even frames: evenly spread, and nothing waits.
            assert(steady.planned == 100 && steady.longest < 2.1 && steady.delayMs < 48);
            if (two) assert(steady.shortest > 1.9);
            // One long wait in four, which was 8 refreshes on screen at 2x and 7 at 3x.
            assert(droid.planned == 100 && droid.longest <= (two ? 4.1 : 3.1) && droid.spread < 0.9);
            assert(random.planned >= 99 && random.spread < 0.6 && random.dropped < 2000 * 2 / 100);
            // No generated image is given up at 2x, and a wait never grows into a backlog.
            for (const Result& r : results) assert(!two || (!r.dropped && r.longest < 5.1));
            for (const Result& r : results) assert(r.delayMs < 75);
        }
    }
    puts("framegen_rhythm_test: ok");
}
