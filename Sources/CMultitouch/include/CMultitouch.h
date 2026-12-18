// Declarations for the private MultitouchSupport.framework, resolved with dlsym.
// Layout is community-documented, not published by Apple: validate it at runtime.
#pragma once
#include <CoreFoundation/CoreFoundation.h>
#include <stdbool.h>
#include <stdint.h>

typedef struct { float x, y; } MTPoint;
typedef struct { MTPoint position, velocity; } MTVector;

typedef struct {
    int32_t frame;
    double timestamp;
    int32_t pathIndex;
    int32_t state;          // 1...7, 4 = touching
    int32_t fingerID;
    int32_t handID;
    MTVector normalized;    // 0...1, origin bottom-left
    float zTotal;
    int32_t field9;
    float angle, majorAxis, minorAxis;
    MTVector absolute;      // mm
    int32_t field14, field15;
    float zDensity;
} MTTouch;
_Static_assert(sizeof(MTTouch) == 96, "unexpected MTTouch layout");

typedef void *MTDeviceRef;
typedef int (*MTFrameCallback)(MTDeviceRef, const MTTouch *, int32_t count, double timestamp, int32_t frame);

bool cmt_load(void);                       // false if the framework or a symbol is missing
CFArrayRef cmt_create_device_list(void);   // +1 retained, may be NULL
int32_t cmt_family_id(MTDeviceRef);
bool cmt_is_builtin(MTDeviceRef);
int32_t cmt_start(MTDeviceRef, MTFrameCallback);
