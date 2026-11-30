#import "AppleHotspot.h"
#import "Shared.h"
#import <dispatch/dispatch.h>
#import <notify.h>
#import <os/log.h>
#import <pwd.h>
#import <stdio.h>
#import <stdlib.h>
#import <sys/socket.h>
#import <sys/un.h>

static double now(void) { return NSProcessInfo.processInfo.systemUptime; }

static NSArray<NSString *> *upstreams(NSDictionary *info) {
    id value = info[@"ExternalInterfaces"];
    if ([value isKindOfClass:NSString.class]) return [value length] ? @[value] : @[];
    if (![value isKindOfClass:NSArray.class]) return @[];
    NSMutableArray *result = [NSMutableArray array];
    for (id item in value) {
        if (![item isKindOfClass:NSString.class] || ![item length]) return @[@"unknown"];
        if (![result containsObject:item]) [result addObject:item];
    }
    return result;
}

static BOOL publishRecord(const char *destination, uint64_t nonce, BOOL replace) {
    char temp[] = SS_DIRECTORY "/owner.XXXXXX";
    int fd = mkstemp(temp);
    if (fd < 0) return NO;
    BOOL ok = write(fd, &nonce, sizeof(nonce)) == sizeof(nonce) && fchmod(fd, 0644) == 0;
    if (close(fd) != 0) ok = NO;
    if (ok) ok = replace ? rename(temp, destination) == 0 : link(temp, destination) == 0;
    unlink(temp);
    return ok;
}

typedef enum { Idle, Probing, Starting, Sharing, Stopping } Phase;
static SSAppleHotspot *apple;
static NSString *detail;
static Phase phase;
static uint64_t nonce;
static double deadline, autoStop, nextStop;
static unsigned duration;
static int probe, ready, applied;
static BOOL notices, restartPending;
static dispatch_queue_t stateQueue;
static dispatch_source_t timer;
static void begin(unsigned seconds);

static void setPhase(Phase next, NSString *message) {
    phase = next;
    detail = [message copy];
    os_log(OS_LOG_DEFAULT, "SevenSeas %{public}@", message);
}
static BOOL off(void) {
    char bridge[INET_ADDRSTRLEN];
    return [apple globalState] == 0x3fe && [apple radioState] == 0 && !SSGetIPv4("bridge100", bridge);
}
static void endProbe(void) {
    unlink(SS_CHECK);
    if (notices) { notify_set_state(probe, 0); notify_post(SS_PROBE); }
}
static void stopOwned(NSString *why) {
    if (phase == Probing) { endProbe(); setPhase(Idle, why); return; }
    if (phase != Starting && phase != Sharing && phase != Stopping) return;
    setPhase(Stopping, why);
    nextStop = 0;
}
static void finishStop(void) {
    if (unlink(SS_MARKER) != 0 && errno != ENOENT) return;
    endProbe();
    setPhase(Idle, detail);
    if (restartPending) {
        restartPending = NO;
        begin(duration);
    }
}
static void tick(void) {
    if (phase == Idle) return;
    if (phase == Stopping) {
        if (![apple available] || now() < nextStop) return;
        nextStop = now() + 3;
        if (off()) { finishStop(); return; }
        [apple setGlobal:0x3fe];
        [apple setRadio:NO];
        if (off()) finishStop();
        return;
    }
    if (phase == Probing) {
        uint64_t response = 0;
        if (notify_get_state(ready, &response) != NOTIFY_STATUS_OK || response != nonce) {
            if (now() >= deadline) stopOwned(@"The misd policy did not acknowledge this start. Check tweak injection.");
            return;
        }
        char address[INET_ADDRSTRLEN];
        if (!SSGetIPv4("en0", address) || !off()) {
            stopOwned(@"Wi-Fi or the stock hotspot changed before the start. Nothing was started."); return;
        }
        if (!publishRecord(SS_MARKER, nonce, NO)) { stopOwned(@"Could not reserve the Wi-Fi sharing session."); return; }
        unlink(SS_CHECK);
        setPhase(Starting, @"Requesting Personal Hotspot with en0 as its upstream.");
        deadline = now() + 25;
        if (![apple setGlobal:0x3ff] || ![apple setRadio:YES])
            stopOwned(@"Apple declined hotspot startup. Restoring the off state.");
        return;
    }
    char address[INET_ADDRSTRLEN];
    BOOL station = SSGetIPv4("en0", address);
    BOOL bridge = SSGetIPv4("bridge100", address);
    uint64_t observed = 0;
    BOOL selected = notify_get_state(applied, &observed) == NOTIFY_STATUS_OK && observed == nonce;
    NSArray *external = upstreams([apple publishedInfo]);
    SSDecision decision = SSDecide(station, bridge, selected, external.count > 0,
                                   [external isEqualToArray:@[@"en0"]], phase == Sharing);
    if (decision == SSStop) {
        NSString *reason = !station ? @"The station lost en0 IPv4." :
            (external.count && ![external isEqualToArray:@[@"en0"]] ? @"MIS published a different upstream." :
             @"The Wi-Fi hotspot confirmation was lost.");
        stopOwned(reason);
    } else if (decision == SSConfirmed && phase == Starting) {
        autoStop = duration ? now() + duration : 0;
        setPhase(Sharing, @"MIS selected en0 and bridge100 has IPv4. Downstream egress needs a client test.");
    } else if (phase == Starting && now() >= deadline) {
        stopOwned(@"Timed out waiting for the scoped MIS hook, bridge100 and the published en0 uplink.");
    } else if (phase == Sharing && autoStop && now() >= autoStop) {
        stopOwned(@"The auto-disable timer expired.");
    }
}
static void begin(unsigned seconds) {
    if (phase != Idle) return;
    if (!notices || ![apple available]) { setPhase(Idle, @"The required hotspot APIs or notifications are unavailable."); return; }
    if (!off()) { setPhase(Idle, @"The stock hotspot is active or its off state could not be confirmed."); return; }
    char address[INET_ADDRSTRLEN];
    if (!SSGetIPv4("en0", address)) { setPhase(Idle, @"Join a Wi-Fi network with IPv4 first."); return; }
    do { arc4random_buf(&nonce, sizeof(nonce)); } while (!nonce);
    if (!publishRecord(SS_CHECK, nonce, YES) ||
        notify_set_state(probe, nonce) != NOTIFY_STATUS_OK || notify_post(SS_PROBE) != NOTIFY_STATUS_OK) {
        endProbe();
        setPhase(Idle, @"Could not verify the misd policy before startup."); return;
    }
    duration = seconds;
    deadline = now() + 5;
    setPhase(Probing, @"Checking the misd Wi-Fi policy.");
}
static NSDictionary *snapshot(void) {
    static NSArray *names;
    if (!names) names = @[@"idle", @"probing", @"starting", @"sharing", @"stopping"];
    char station[INET_ADDRSTRLEN], bridge[INET_ADDRSTRLEN];
    SSGetIPv4("en0", station);
    SSGetIPv4("bridge100", bridge);
    NSDictionary *info = [apple publishedInfo];
    return @{@"phase":names[phase], @"detail":detail ?: @"Ready.",
             @"wifiIPv4":[NSString stringWithUTF8String:station],
             @"bridgeIPv4":[NSString stringWithUTF8String:bridge],
             @"external":upstreams(info), @"published":@(info != nil)};
}
static NSData *answer(NSString *command) {
    if ([command hasPrefix:@"start "]) {
        NSString *seconds = [command substringFromIndex:6];
        NSSet *allowed = [NSSet setWithArray:@[@"0",@"900",@"1800",@"3600",@"7200",@"14400",@"28800"]];
        if (![allowed containsObject:seconds]) return nil;
        begin(seconds.intValue);
    } else if ([command isEqualToString:@"stop"]) {
        restartPending = NO;
        stopOwned(@"SevenSeas sharing stopped.");
        tick();
    } else if ([command isEqualToString:@"restart"]) {
        if (phase == Sharing) {
            restartPending = YES;
            stopOwned(@"Restarting the owned Wi-Fi session.");
            tick();
        }
    } else if (![command isEqualToString:@"status"]) return nil;
    return [NSJSONSerialization dataWithJSONObject:snapshot() options:0 error:nil];
}
static void serve(int fd, uid_t mobile) {
    uid_t uid; gid_t gid;
    if (getpeereid(fd, &uid, &gid) || (uid != 0 && uid != mobile)) { close(fd); return; }
    struct timeval timeout = {.tv_sec=2};
    int yes = 1;
    setsockopt(fd, SOL_SOCKET, SO_NOSIGPIPE, &yes, sizeof(yes));
    setsockopt(fd, SOL_SOCKET, SO_RCVTIMEO, &timeout, sizeof(timeout));
    setsockopt(fd, SOL_SOCKET, SO_SNDTIMEO, &timeout, sizeof(timeout));
    char request[24]; size_t used = 0;
    while (used < sizeof(request)) {
        ssize_t n = read(fd, request + used, 1);
        if (n != 1 || request[used] == 0) break;
        if (request[used++] != '\n') continue;
        NSString *text = [[NSString alloc] initWithBytes:request length:used-1 encoding:NSASCIIStringEncoding];
        __block NSData *reply;
        dispatch_sync(stateQueue, ^{ reply = text ? answer(text) : nil; });
        const uint8_t *bytes = reply.bytes; size_t remaining = reply.length;
        while (remaining) {
            ssize_t sent = write(fd, bytes, remaining);
            if (sent <= 0) break;
            bytes += sent; remaining -= sent;
        }
        break;
    }
    close(fd);
}
int main(void) {
    @autoreleasepool {
        struct passwd *mobile = getpwnam("mobile");
        if (geteuid() || !mobile) return 1;
        uid_t mobileUID = mobile->pw_uid;
        gid_t mobileGID = mobile->pw_gid;
        if (mkdir(SS_DIRECTORY, 0755) && errno != EEXIST) return 1;
        struct stat dir;
        if (lstat(SS_DIRECTORY, &dir) || !S_ISDIR(dir.st_mode) || dir.st_uid || (dir.st_mode & 022)) return 1;
        int listener = socket(AF_UNIX, SOCK_STREAM, 0);
        if (listener < 0) return 1;
        struct sockaddr_un un = {.sun_family = AF_UNIX};
        strlcpy(un.sun_path, SS_SOCKET, sizeof(un.sun_path));
        un.sun_len = sizeof(un);
        unlink(SS_SOCKET);
        if (bind(listener, (struct sockaddr *)&un, sizeof(un)) || chown(SS_SOCKET, 0, mobileGID) ||
            chmod(SS_SOCKET, 0660) || listen(listener, 8)) return 1;
        apple = [SSAppleHotspot new];
        notices = notify_register_check(SS_PROBE, &probe) == NOTIFY_STATUS_OK &&
                  notify_register_check(SS_READY, &ready) == NOTIFY_STATUS_OK &&
                  notify_register_check(SS_APPLIED, &applied) == NOTIFY_STATUS_OK;
        uint64_t previous;
        if (SSReadRecord(SS_MARKER, &previous) != 0) {
            setPhase(Stopping, @"Recovering an interrupted SevenSeas session.");
        }
        stateQueue = dispatch_queue_create("sevenseas.state", DISPATCH_QUEUE_SERIAL);
        timer = dispatch_source_create(DISPATCH_SOURCE_TYPE_TIMER, 0, 0, stateQueue);
        dispatch_source_set_timer(timer, DISPATCH_TIME_NOW, NSEC_PER_SEC / 2, NSEC_PER_MSEC * 80);
        dispatch_source_set_event_handler(timer, ^{ @autoreleasepool { tick(); } });
        dispatch_resume(timer);
        // One bounded command per local connection. The state timer runs independently.
        for (;;) {
            int fd = accept(listener, NULL, NULL);
            if (fd < 0) { if (errno == EINTR) continue; return 1; }
            @autoreleasepool { serve(fd, mobileUID); }
        }
    }
}
