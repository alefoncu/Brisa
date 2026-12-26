#include "CSMC.h"
#include <IOKit/IOKitLib.h>
#include <string.h>

typedef struct { uint8_t major, minor, build, reserved; uint16_t release; } Vers;
typedef struct { uint16_t version, length; uint32_t cpu, gpu, mem; } Limits;
typedef struct { uint32_t size, type; uint8_t attr; } KeyInfo;
typedef struct { uint32_t key; Vers vers; Limits limits; KeyInfo info; uint8_t result, status, command; uint32_t index; uint8_t bytes[32]; } Msg;

// Únicos comandos usados: todos de lectura.
enum { CMD_READ_BYTES = 5, CMD_KEY_BY_INDEX = 8, CMD_KEY_INFO = 9 };

static io_connect_t conn;

static uint32_t code(const char *s) {
    return (uint32_t)(uint8_t)s[0] << 24 | (uint32_t)(uint8_t)s[1] << 16 | (uint32_t)(uint8_t)s[2] << 8 | (uint8_t)s[3];
}

static bool call(const Msg *in, Msg *out) {
    size_t size = sizeof(Msg);
    memset(out, 0, sizeof(Msg));
    return conn && IOConnectCallStructMethod(conn, 2, in, sizeof(Msg), out, &size) == KERN_SUCCESS && out->result == 0;
}

bool smc_open(void) {
    if (conn) return true;
    io_service_t service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("AppleSMC"));
    if (!service) return false;
    kern_return_t r = IOServiceOpen(service, mach_task_self(), 0, &conn);
    IOObjectRelease(service);
    return r == KERN_SUCCESS;
}

void smc_close(void) {
    if (conn) IOServiceClose(conn);
    conn = 0;
}

bool smc_read(const char *key, double *value) {
    Msg in = {0}, out;
    in.key = code(key);
    in.command = CMD_KEY_INFO;
    if (!call(&in, &out)) return false;
    KeyInfo info = out.info;
    in.info.size = info.size;
    in.command = CMD_READ_BYTES;
    if (!call(&in, &out)) return false;
    const uint8_t *b = out.bytes;
    if (info.type == code("flt ") && info.size == 4) { float f; memcpy(&f, b, 4); *value = f; return true; }
    if (info.type == code("ui8 ")) { *value = b[0]; return true; }
    if (info.type == code("ui32")) { *value = (uint32_t)b[0] << 24 | (uint32_t)b[1] << 16 | (uint32_t)b[2] << 8 | b[3]; return true; }
    return false;
}

uint32_t smc_key_count(void) {
    double n = 0;
    return smc_read("#KEY", &n) ? (uint32_t)n : 0;
}

bool smc_key_at(uint32_t index, char *name) {
    Msg in = {0}, out;
    in.command = CMD_KEY_BY_INDEX;
    in.index = index;
    if (!call(&in, &out)) return false;
    for (int i = 0; i < 4; i++) name[i] = (char)(out.key >> (24 - 8 * i));
    name[4] = 0;
    return true;
}
