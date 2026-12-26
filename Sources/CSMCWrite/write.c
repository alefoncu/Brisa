#include "CSMCWrite.h"
#include <IOKit/IOKitLib.h>
#include <string.h>
#include <stdint.h>

typedef struct { uint8_t major, minor, build, reserved; uint16_t release; } Vers;
typedef struct { uint16_t version, length; uint32_t cpu, gpu, mem; } Limits;
typedef struct { uint32_t size, type; uint8_t attr; } KeyInfo;
typedef struct { uint32_t key; Vers vers; Limits limits; KeyInfo info; uint8_t result, status, command; uint32_t index; uint8_t bytes[32]; } Msg;

enum { CMD_WRITE_BYTES = 6, CMD_KEY_INFO = 9 };

static io_connect_t conn;

static bool call(const Msg *in, Msg *out) {
    if (!conn) {
        io_service_t service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("AppleSMC"));
        if (!service) return false;
        kern_return_t r = IOServiceOpen(service, mach_task_self(), 0, &conn);
        IOObjectRelease(service);
        if (r != KERN_SUCCESS) { conn = 0; return false; }
    }
    size_t size = sizeof(Msg);
    memset(out, 0, sizeof(Msg));
    return IOConnectCallStructMethod(conn, 2, in, sizeof(Msg), out, &size) == KERN_SUCCESS && out->result == 0;
}

static bool write_key(uint32_t key, const void *bytes, uint32_t size) {
    Msg in = {0}, out;
    in.key = key;
    in.command = CMD_KEY_INFO;
    if (!call(&in, &out) || out.info.size != size) return false;
    in.info.size = size;
    in.command = CMD_WRITE_BYTES;
    memcpy(in.bytes, bytes, size);
    return call(&in, &out);
}

#define KEY(a, b, c, d) ((uint32_t)(a) << 24 | (uint32_t)(b) << 16 | (uint32_t)(c) << 8 | (d))

bool smc_fan_force(float rpm) {
    uint8_t manual = 1;
    return write_key(KEY('F','0','M','d'), &manual, 1) && write_key(KEY('F','0','T','g'), &rpm, 4);
}

bool smc_fan_auto(void) {
    uint8_t automatic = 0;
    return write_key(KEY('F','0','M','d'), &automatic, 1);
}
