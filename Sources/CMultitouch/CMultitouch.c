#include "CMultitouch.h"
#include <dlfcn.h>

static CFArrayRef (*createList)(void);
static int32_t (*getFamily)(MTDeviceRef, int32_t *);
static bool (*isBuiltIn)(MTDeviceRef);
static void (*registerCallback)(MTDeviceRef, MTFrameCallback);
static int32_t (*start)(MTDeviceRef, int32_t);

bool cmt_load(void) {
    void *h = dlopen("/System/Library/PrivateFrameworks/MultitouchSupport.framework/MultitouchSupport", RTLD_NOW);
    if (!h) return false;
    createList = dlsym(h, "MTDeviceCreateList");
    getFamily = dlsym(h, "MTDeviceGetFamilyID");
    isBuiltIn = dlsym(h, "MTDeviceIsBuiltIn");
    registerCallback = dlsym(h, "MTRegisterContactFrameCallback");
    start = dlsym(h, "MTDeviceStart");
    return createList && getFamily && isBuiltIn && registerCallback && start;
}
CFArrayRef cmt_create_device_list(void) { return createList(); }
int32_t cmt_family_id(MTDeviceRef d) { int32_t f = -1; getFamily(d, &f); return f; }
bool cmt_is_builtin(MTDeviceRef d) { return isBuiltIn(d); }
int32_t cmt_start(MTDeviceRef d, MTFrameCallback cb) { registerCallback(d, cb); return start(d, 0); }
