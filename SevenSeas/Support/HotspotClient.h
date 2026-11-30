#import <Foundation/Foundation.h>
NS_ASSUME_NONNULL_BEGIN
// Perform on a background queue. Returns a typed, bounded failure if the companion is unavailable.
NSDictionary<NSString *, id> *SSHotspotCommand(NSString *command);
NS_ASSUME_NONNULL_END
