#ifndef SEVENSEAS_SESSION_POLICY_H
#define SEVENSEAS_SESSION_POLICY_H
#include <stdbool.h>
#include <stdint.h>
#include <string.h>

typedef enum { SSWaiting, SSConfirmed, SSStop } SSDecision;

// An observed non-Wi-Fi uplink is terminal even while the AP is still starting.
static inline SSDecision SSDecide(bool station, bool bridge, bool applied,
                                  bool published, bool exclusiveWiFi, bool wasConfirmed) {
    if (!station || (published && !exclusiveWiFi)) return SSStop;
    if (bridge && applied && published && exclusiveWiFi) return SSConfirmed;
    return wasConfirmed ? SSStop : SSWaiting;
}
static inline bool SSIsStart(uint64_t operation, uint64_t mode, uint64_t bridge, const char *downstream) {
    return operation == 1001 && mode == 201 && bridge == 302 &&
           downstream && strcmp(downstream, "ap1") == 0;
}
static inline bool SSUsableIPv4(uint32_t hostOrder) {
    unsigned first = hostOrder >> 24;
    return first != 0 && first != 127 && first < 224 && (hostOrder >> 16) != 0xa9fe;
}
#endif
