#pragma once
#include <stdint.h>
#include <math.h>

// Direction 0 = natural completion, +1/-1 = explicit navigation.
// mode 0: stop at end, 1: repeat list, 2: repeat track, 3: random distinct.
static inline int32_t qy_next(int32_t n, int32_t current, int32_t direction,
                              int32_t mode, uint32_t randomValue) {
    if (n <= 0) return -1;
    if (current < 0 || current >= n) return 0;
    if (!direction && mode == 2) return current;
    if (direction < 0) return current ? current - 1 : n - 1;
    if (mode == 3 && n > 1) {
        int32_t pick = (int32_t)(randomValue % (uint32_t)(n - 1));
        return pick >= current ? pick + 1 : pick;
    }
    if (current < n - 1) return current + 1;
    return direction || mode ? 0 : -1;
}

static inline double qy_bound(double position, double duration) {
    if (!isfinite(position) || !isfinite(duration) || duration <= 0 || position <= 0) return 0;
    return position < duration ? position : duration;
}

// Ignore a stale completion, a manual pause, or a duplicate callback.
static inline int32_t qy_accept(uint64_t event, uint64_t active, int32_t playing) {
    return playing && event == active;
}

static inline int32_t qy_after_delete(int32_t n, int32_t current, int32_t removed) {
    if (n <= 1) return -1;
    if (removed < current || current == n - 1) return current - 1;
    return current;
}
