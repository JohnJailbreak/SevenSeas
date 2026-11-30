#ifndef SEVENSEAS_SHARED_H
#define SEVENSEAS_SHARED_H
#include "SessionPolicy.h"
#include <arpa/inet.h>
#include <errno.h>
#include <fcntl.h>
#include <ifaddrs.h>
#include <net/if.h>
#include <sys/stat.h>
#include <unistd.h>

#define SS_DIRECTORY "/private/var/run/sevenseas"
#define SS_MARKER SS_DIRECTORY "/owner"
#define SS_CHECK SS_DIRECTORY "/check"
#define SS_SOCKET SS_DIRECTORY "/control.sock"
#define SS_PROBE "com.johnjailbreak.sevenseas.probe"
#define SS_READY "com.johnjailbreak.sevenseas.ready"
#define SS_APPLIED "com.johnjailbreak.sevenseas.applied"

static inline bool SSGetIPv4(const char *name, char result[INET_ADDRSTRLEN]) {
    struct ifaddrs *list = NULL;
    result[0] = 0;
    if (getifaddrs(&list) != 0) return false;
    bool found = false;
    for (struct ifaddrs *it = list; it; it = it->ifa_next) {
        if (!it->ifa_addr || it->ifa_addr->sa_family != AF_INET || strcmp(it->ifa_name, name) != 0 ||
            (it->ifa_flags & (IFF_UP | IFF_RUNNING)) != (IFF_UP | IFF_RUNNING)) continue;
        struct in_addr addr = ((struct sockaddr_in *)it->ifa_addr)->sin_addr;
        if (SSUsableIPv4(ntohl(addr.s_addr)) && inet_ntop(AF_INET, &addr, result, INET_ADDRSTRLEN)) {
            found = true;
            break;
        }
    }
    freeifaddrs(list);
    return found;
}

// Zero means no owned session. Any unreadable existing marker blocks a scoped start.
static inline int SSReadRecord(const char *path, uint64_t *token) {
    *token = 0;
    int fd = open(path, O_RDONLY | O_NOFOLLOW | O_CLOEXEC | O_NONBLOCK);
    if (fd < 0) return errno == ENOENT ? 0 : -1;
    struct stat st;
    bool ok = fstat(fd, &st) == 0 && S_ISREG(st.st_mode) && st.st_uid == 0 &&
              !(st.st_mode & 022) && st.st_size == sizeof(*token) &&
              read(fd, token, sizeof(*token)) == sizeof(*token) && *token;
    close(fd);
    return ok ? 1 : -1;
}
#endif
