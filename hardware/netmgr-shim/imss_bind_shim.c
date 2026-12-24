/*
 * Before nile's qcrild reports the modem's IMS settings service (IMSS) as ready, it binds to it
 * with message 0x98. When that fails it sleeps 500 ms and tries again, ten times, and then carries
 * on without the binding. yoshino's modem doesn't take the message, so IMSS was always ready five
 * seconds late: after Android had sent its IMS settings (VoLTE, Wi-Fi calling, video calling).
 * They were refused, Android never sends them again, and the modem kept its profile's defaults,
 * with Wi-Fi calling on although the user has it off.
 *
 * Preloaded into qcrild: when the modem answers that it doesn't support the message, return the
 * error that ends the loop, which leads to the same result without the wait.
 */

#define _GNU_SOURCE
#include <dlfcn.h>
#include <stdint.h>

#define LOG_TAG "imss_bind_shim"
#include <log/log.h>

#define IMSS_BIND_REQ 0x98
#define IMSS_BIND_REQ_LEN 4
#define IMSS_BIND_RESP_LEN 16
#define IMSS_BIND_TIMEOUT_MS 500

#define QMI_SERVICE_ERR (-2)
#define QMI_INTERNAL_ERR (-1)
#define QMI_RESULT_SUCCESS 0
#define QMI_ERR_INVALID_MESSAGE_ID 57
#define QMI_ERR_INVALID_QMI_CMD 71
#define QMI_ERR_NOT_SUPPORTED 94

/* Every QMI response starts with this. */
struct qmi_response {
    int32_t result;
    int32_t error;
};

typedef int (*send_sync_fn)(void *client, unsigned int msg_id, void *req, unsigned int req_len,
                            void *resp, unsigned int resp_len, unsigned int timeout_ms);

int qmi_client_send_msg_sync(void *client, unsigned int msg_id, void *req, unsigned int req_len,
                             void *resp, unsigned int resp_len, unsigned int timeout_ms) {
    static send_sync_fn real;
    if (!real) {
        real = (send_sync_fn)dlsym(RTLD_NEXT, "qmi_client_send_msg_sync");
        if (!real) {
            ALOGE("qmi_client_send_msg_sync not found: %s", dlerror());
            return QMI_INTERNAL_ERR;
        }
    }

    int ret = real(client, msg_id, req, req_len, resp, resp_len, timeout_ms);

    if (msg_id == IMSS_BIND_REQ && req_len == IMSS_BIND_REQ_LEN &&
        resp_len == IMSS_BIND_RESP_LEN && timeout_ms == IMSS_BIND_TIMEOUT_MS && resp) {
        const struct qmi_response *r = resp;
        ALOGI("bind: transport %d, result %d, error %d", ret, r->result, r->error);
        if (ret == 0 && r->result != QMI_RESULT_SUCCESS &&
            (r->error == QMI_ERR_INVALID_MESSAGE_ID || r->error == QMI_ERR_INVALID_QMI_CMD ||
             r->error == QMI_ERR_NOT_SUPPORTED))
            return QMI_SERVICE_ERR;
    }
    return ret;
}
