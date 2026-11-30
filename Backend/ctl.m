#import "../SevenSeas/Support/HotspotClient.h"
#include <stdio.h>
#include <string.h>
int main(int argc, char **argv) {
    @autoreleasepool {
        if (argc != 2 || (strcmp(argv[1],"status") && strcmp(argv[1],"start") && strcmp(argv[1],"stop"))) {
            fputs("usage: sevenseasctl status|start|stop\n", stderr); return 2;
        }
        NSString *command = [NSString stringWithUTF8String:argv[1]];
        NSDictionary *result = SSHotspotCommand([command isEqualToString:@"start"] ? @"start 0" : command);
        NSData *json = [NSJSONSerialization dataWithJSONObject:result options:0 error:NULL];
        if (!json) return 1;
        fwrite(json.bytes, 1, json.length, stdout); putchar('\n');
        if ([result[@"phase"] isEqual:@"unavailable"]) return 1;
        if ([command isEqual:@"start"] && [result[@"phase"] isEqual:@"idle"]) return 1;
        return 0;
    }
}
