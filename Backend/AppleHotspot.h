#import <Foundation/Foundation.h>

@interface SSAppleHotspot : NSObject
- (BOOL)available;
- (NSInteger)globalState;
- (NSInteger)radioState;
- (BOOL)setGlobal:(uint32_t)state;
- (BOOL)setRadio:(BOOL)on;
- (NSDictionary *)publishedInfo;
@end
