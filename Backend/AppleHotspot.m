#import "AppleHotspot.h"
#import <dlfcn.h>

static void *netSymbol(void *library, const char *name) {
    if (!library) return NULL;
    void *found = dlsym(library, name);
    return found ?: dlsym(library, name + 1);
}

@implementation SSAppleHotspot {
    dispatch_queue_t _callbacks;
    void *(*_create)(dispatch_queue_t, void *);
    void (*_destroy)(void *);
    int (*_getGlobal)(void *, uint32_t *, uint32_t *);
    int (*_setGlobal)(void *, uint32_t);
    CFTypeRef (*_manager)(CFAllocatorRef, int);
    bool (*_getMIS)(CFTypeRef);
    void (*_setMIS)(CFTypeRef, bool);
    CFTypeRef (*_storeCreate)(CFAllocatorRef, CFStringRef, void *, void *);
    CFPropertyListRef (*_storeCopy)(CFTypeRef, CFStringRef);
}
- (instancetype)init {
    if ((self = [super init])) {
        _callbacks = dispatch_queue_create("sevenseas.netrb", DISPATCH_QUEUE_SERIAL);
        void *net = dlopen("/System/Library/PrivateFrameworks/Netrb.framework/Netrb", RTLD_NOW);
        _create = netSymbol(net, "__NETRBClientCreate");
        _destroy = netSymbol(net, "__NETRBClientDestroy");
        _getGlobal = netSymbol(net, "__NETRBClientGetGlobalServiceState");
        _setGlobal = netSymbol(net, "__NETRBClientSetGlobalServiceState");
        void *wifi = dlopen("/System/Library/PrivateFrameworks/MobileWiFi.framework/MobileWiFi", RTLD_NOW);
        if (wifi) {
            _manager = dlsym(wifi, "WiFiManagerClientCreate");
            _getMIS = dlsym(wifi, "WiFiManagerClientGetMISState");
            _setMIS = dlsym(wifi, "WiFiManagerClientSetMISState");
        }
        void *sc = dlopen("/System/Library/Frameworks/SystemConfiguration.framework/SystemConfiguration", RTLD_NOW);
        if (sc) {
            _storeCreate = dlsym(sc, "SCDynamicStoreCreate");
            _storeCopy = dlsym(sc, "SCDynamicStoreCopyValue");
        }
    }
    return self;
}
- (BOOL)available {
    return _create && _destroy && _getGlobal && _setGlobal && _manager && _getMIS && _setMIS && _storeCreate && _storeCopy;
}
- (NSInteger)globalState {
    void *client = _create(_callbacks, NULL);
    if (!client) return -1;
    uint32_t state = 0, reason = 0;
    bool ok = _getGlobal(client, &state, &reason) == 1;
    _destroy(client);
    return ok ? (NSInteger)state : -1;
}
- (BOOL)setGlobal:(uint32_t)state {
    void *client = _create(_callbacks, NULL);
    if (!client) return NO;
    bool ok = _setGlobal(client, state) == 1;
    _destroy(client);
    return ok;
}
- (NSInteger)radioState {
    CFTypeRef manager = _manager(NULL, 0);
    if (!manager) return -1;
    bool enabled = _getMIS(manager);
    CFRelease(manager);
    return enabled;
}
- (BOOL)setRadio:(BOOL)on {
    CFTypeRef manager = _manager(NULL, 0);
    if (!manager) return NO;
    _setMIS(manager, on);
    CFRelease(manager);
    return YES;
}
- (NSDictionary *)publishedInfo {
    if (!_storeCreate || !_storeCopy) return nil;
    CFTypeRef store = _storeCreate(NULL, CFSTR("SevenSeas"), NULL, NULL);
    if (!store) return nil;
    id value = CFBridgingRelease(_storeCopy(store, CFSTR("com.apple.MobileInternetSharing")));
    CFRelease(store);
    return [value isKindOfClass:NSDictionary.class] ? value : nil;
}
@end
