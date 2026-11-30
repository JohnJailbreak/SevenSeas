#include "../Backend/SessionPolicy.h"
#include <assert.h>
#include <stdio.h>

int main(void) {
    assert(SSIsStart(1001, 201, 302, "ap1"));
    assert(!SSIsStart(1000, 201, 302, "ap1"));
    assert(!SSIsStart(1001, 200, 302, "ap1"));
    assert(!SSIsStart(1001, 201, 301, "ap1"));
    assert(!SSIsStart(1001, 201, 302, "en0"));
    assert(!SSIsStart(1001, 201, 302, NULL));
    assert(SSUsableIPv4(0xc0a80101));
    assert(!SSUsableIPv4(0));
    assert(!SSUsableIPv4(0x7f000001));
    assert(!SSUsableIPv4(0xa9fe0102));
    assert(!SSUsableIPv4(0xe0000001));
    assert(!SSUsableIPv4(0xffffffff));
    for (int initial = 0; initial <= 1; initial++) {
        for (int inputs = 0; inputs < 16; inputs++) {
            bool station = inputs & 1, bridge = inputs & 2, hook = inputs & 4, published = inputs & 8;
            for (int wifi = 0; wifi <= 1; wifi++) {
                SSDecision expected = initial ? SSStop : SSWaiting;
                if (!station || (published && !wifi)) expected = SSStop;
                else if (bridge && hook && published && wifi) expected = SSConfirmed;
                assert(SSDecide(station, bridge, hook, published, wifi, initial) == expected);
            }
        }
    }
    puts("SevenSeas session policy checks passed.");
    return 0;
}
