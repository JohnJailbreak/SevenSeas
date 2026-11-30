#include "Shared.h"
#include <dispatch/dispatch.h>
#include <dlfcn.h>
#include <notify.h>
#include <os/log.h>
#include <stdatomic.h>
#include <stdlib.h>

// Object representations are opaque here. Resolve the installed iOS XPC ABI.
typedef const char *(*StringRead)(void *, const char *);
static StringRead savedString;
static void *(*getValue)(void *, const char *);
static uint64_t (*getUInt)(void *, const char *);
static const void *(*getType)(void *);
static const void *dictionaryType;
static int appliedToken;
static atomic_bool verifiedAccess;

static const char *readString(void *request, const char *key) {
    const char *stock = savedString(request, key);
    if (!key || strcmp(key, "extName") || !request || getType(request) != dictionaryType) return stock;
    void *nested = getValue(request, "interfaceParam");
    if (!nested || getType(nested) != dictionaryType ||
        !SSIsStart(getUInt(request, "xpcKey"), getUInt(request, "opMode"),
                   getUInt(request, "bridgeType"), savedString(nested, "interfaceName"))) return stock;
    uint64_t cookie;
    int owner = SSReadRecord(SS_MARKER, &cookie);
    if (!owner || (owner < 0 && !atomic_load(&verifiedAccess))) return stock;
    char ip[INET_ADDRSTRLEN];
    bool wifi = owner == 1 && SSGetIPv4("en0", ip);
    if (wifi) notify_set_state(appliedToken, cookie);
    os_log(OS_LOG_DEFAULT, "SevenSeas MIS ap1 start selected %{public}s", wifi ? "en0" : "unavailable");
    return wifi ? "en0" : "ss-no-wifi";
}

__attribute__((constructor)) static void loadPolicy(void) {
    if (strcmp(getprogname(), "misd") != 0) return;
    void *target = dlsym(RTLD_DEFAULT, "xpc_dictionary_get_string");
    getValue = dlsym(RTLD_DEFAULT, "xpc_dictionary_get_value");
    getUInt = dlsym(RTLD_DEFAULT, "xpc_dictionary_get_uint64");
    getType = dlsym(RTLD_DEFAULT, "xpc_get_type");
    dictionaryType = dlsym(RTLD_DEFAULT, "_xpc_type_dictionary");
    void (*install)(void *, void *, void **) = dlsym(RTLD_DEFAULT, "MSHookFunction");
    if (!install) {
        void *lib = dlopen("/var/jb/usr/lib/libsubstrate.dylib", RTLD_NOW | RTLD_LOCAL);
        if (lib) install = dlsym(lib, "MSHookFunction");
    }
    if (!install || !target || !getValue || !getUInt || !getType || !dictionaryType) return;
    int ready;
    if (notify_register_check(SS_APPLIED, &appliedToken) != NOTIFY_STATUS_OK ||
        notify_register_check(SS_READY, &ready) != NOTIFY_STATUS_OK) return;
    install(target, (void *)readString, (void **)&savedString);
    if (!savedString) return;
    int registration;
    notify_register_dispatch(SS_PROBE, &registration, dispatch_get_global_queue(QOS_CLASS_UTILITY, 0), ^(int probe) {
        uint64_t challenge = 0;
        if (notify_get_state(probe, &challenge) != NOTIFY_STATUS_OK) return;
        uint64_t record = 0;
        if (!challenge) { atomic_store(&verifiedAccess, false); return; }
        if (SSReadRecord(SS_CHECK, &record) == 1 && record == challenge) {
            atomic_store(&verifiedAccess, true);
            notify_set_state(ready, challenge);
        }
    });
}
