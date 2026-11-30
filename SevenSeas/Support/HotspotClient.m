#import "HotspotClient.h"
#import "../../Backend/Shared.h"
#import <sys/socket.h>
#import <sys/un.h>

static NSDictionary *failure(NSString *why) { return @{@"phase":@"unavailable", @"detail":why}; }
NSDictionary *SSHotspotCommand(NSString *command) {
    int fd = socket(AF_UNIX, SOCK_STREAM, 0);
    if (fd < 0) return failure(@"Could not open the local control socket.");
    struct sockaddr_un addr = {.sun_family=AF_UNIX};
    addr.sun_len = sizeof(addr);
    strlcpy(addr.sun_path, SS_SOCKET, sizeof(addr.sun_path));
    struct timeval timeout = {.tv_sec=4};
    int yes = 1;
    setsockopt(fd, SOL_SOCKET, SO_NOSIGPIPE, &yes, sizeof(yes));
    setsockopt(fd, SOL_SOCKET, SO_RCVTIMEO, &timeout, sizeof(timeout));
    setsockopt(fd, SOL_SOCKET, SO_SNDTIMEO, &timeout, sizeof(timeout));
    if (connect(fd, (struct sockaddr *)&addr, sizeof(addr))) {
        int code = errno;
        close(fd);
        return failure(code == EACCES || code == EPERM ? @"iOS denied access to the SevenSeas control socket." :
                       @"Install and load the SevenSeas rootless companion to use the hotspot.");
    }
    NSData *request = [[command stringByAppendingString:@"\n"] dataUsingEncoding:NSASCIIStringEncoding];
    const char *bytes = request.bytes;
    size_t remaining = request.length;
    while (remaining) {
        ssize_t sent = write(fd, bytes, remaining);
        if (sent <= 0) { close(fd); return failure(@"Could not send the hotspot request."); }
        bytes += sent; remaining -= sent;
    }
    shutdown(fd, SHUT_WR);
    NSMutableData *reply = [NSMutableData data];
    char buf[1024]; ssize_t n = 0;
    while (reply.length < 16384 && (n = read(fd, buf, sizeof(buf))) > 0) [reply appendBytes:buf length:n];
    close(fd);
    if (n != 0 || !reply.length || reply.length >= 16384) return failure(@"The companion did not return a complete status.");
    id value = [NSJSONSerialization JSONObjectWithData:reply options:0 error:nil];
    if (![value isKindOfClass:NSDictionary.class] || ![value[@"phase"] isKindOfClass:NSString.class])
        return failure(@"The companion returned an unreadable status.");
    return value;
}
