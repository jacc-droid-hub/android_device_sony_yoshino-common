/*
 * The fingerprint sensor sits in the power key, so the finger that woke the
 * phone is usually still on it when the lock screen starts listening.
 *
 * Before every capture lib_fpc_tac_shared waits until no finger is on the
 * sensor, unless its "wait_finger_up" setting is 0. It then skips the wait
 * once and sets it back to 1. Sony's service only uses that for its finger
 * detection task, not for authentication, so a finger that stays on the key
 * is not read until it is lifted and put down again.
 *
 * authenticate() starts by setting "notify_finger_down" to 1. Allow one
 * capture without the wait at that point. Later captures of the same
 * authentication (after a bad read or a wrong finger) still wait.
 *
 * It ends by setting "notify_finger_down" to 0. The fingerprint settings
 * start again right after every match, so without the wait a resting finger
 * would be read over and over: only skip it if nothing was listening just
 * before, as when the phone wakes up.
 */

#define LOG_TAG "fpc_held_finger_shim"

#include <dlfcn.h>
#include <log/log.h>
#include <stdint.h>
#include <string.h>
#include <time.h>

#define RESTART_MS 500

typedef int (*set_env_t)(const char* key, uint64_t value);

static int64_t now_ms(void) {
    struct timespec ts;

    clock_gettime(CLOCK_BOOTTIME, &ts);
    return ts.tv_sec * 1000LL + ts.tv_nsec / 1000000;
}

int set_env(const char* key, uint64_t value) {
    static set_env_t real_set_env;
    static int64_t last_end_ms = -RESTART_MS;

    if (!real_set_env) {
        real_set_env = (set_env_t)dlsym(RTLD_NEXT, "set_env");
        if (!real_set_env) {
            ALOGE("set_env not found: %s", dlerror());
            return -1;
        }
    }

    if (key && !strcmp(key, "notify_finger_down")) {
        if (value == 0) {
            last_end_ms = now_ms();
        } else if (value == 1 && now_ms() - last_end_ms >= RESTART_MS) {
            real_set_env("wait_finger_up", 0);
        }
    }

    return real_set_env(key, value);
}
