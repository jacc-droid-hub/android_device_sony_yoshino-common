/*
 * Copyright (C) 2026 The LineageOS Project
 *
 * SPDX-License-Identifier: Apache-2.0
 *
 * yoshino runs nile's qcrild (and its libdsi_netctrl/libnetmgr) against yoshino's own netmgrd.
 * nile's netmgr user command struct carries 0x18 bytes of APN type fields at offset 0xe0 that
 * yoshino's lacks, so nile's dsi read the route lookup result (the link netmgrd picked) past the
 * end of yoshino's reply and always got link 0. netmgrd had reserved a different link, which was
 * never released, so every network-side data drop leaked a link until none were left.
 *
 * Preloaded into qcrild: widen yoshino route lookup replies to nile's layout before nile's
 * libnetmgr decodes them. Everything else is passed through untouched.
 */

#define _GNU_SOURCE
#include <dlfcn.h>
#include <stdint.h>
#include <stdlib.h>
#include <string.h>

#define LOG_TAG "netmgr_nile_shim"
#include <log/log.h>

#define NETMGR_ATTR_EVENT 0x1000
#define NETMGR_ATTR_CMD 0x1008
#define NETMGR_ATTR_CMD_DATA 0x1009
#define NETMGR_EVENT_USER_CMD 0xf
#define NETMGR_USER_CMD_ROUTE_LOOKUP 5

#define YOSHINO_CMD_DATA_LEN 0xf8
#define NILE_EXTRA_OFFSET 0xe0
#define NILE_EXTRA_LEN 0x18

#define NLA_HDRLEN 4
#define NLA_ALIGN(len) (((len) + 3) & ~3)

typedef int (*decode_fn)(const char *buffer, unsigned int buflen, void *event_info);

static uint16_t rd16(const char *p) {
    uint16_t v;
    memcpy(&v, p, sizeof(v));
    return v;
}

static uint32_t rd32(const char *p) {
    uint32_t v;
    memcpy(&v, p, sizeof(v));
    return v;
}

/* Returns the offset of a yoshino-sized route lookup reply attribute, or -1. */
static long find_yoshino_route_lookup(const char *buf, unsigned int len) {
    unsigned int off = 0;
    int is_user_cmd = 0, is_route_lookup = 0;
    long data_off = -1;

    while (off + NLA_HDRLEN <= len) {
        uint16_t alen = rd16(buf + off), type = rd16(buf + off + 2);
        if (alen < NLA_HDRLEN || off + alen > len) return -1;
        if (type == NETMGR_ATTR_EVENT && alen == 8)
            is_user_cmd = rd32(buf + off + NLA_HDRLEN) == NETMGR_EVENT_USER_CMD;
        else if (type == NETMGR_ATTR_CMD && alen == 8)
            is_route_lookup = rd32(buf + off + NLA_HDRLEN) == NETMGR_USER_CMD_ROUTE_LOOKUP;
        else if (type == NETMGR_ATTR_CMD_DATA && alen == NLA_HDRLEN + YOSHINO_CMD_DATA_LEN)
            data_off = off;
        off += NLA_ALIGN(alen);
    }
    return (is_user_cmd && is_route_lookup) ? data_off : -1;
}

int netmgr_nl_decode_netmgr_event(const char *buffer, unsigned int buflen, void *event_info) {
    static decode_fn real;
    if (!real) {
        real = (decode_fn)dlsym(RTLD_NEXT, "netmgr_nl_decode_netmgr_event");
        if (!real) {
            ALOGE("netmgr_nl_decode_netmgr_event not found: %s", dlerror());
            return -1;
        }
    }

    long attr = buffer ? find_yoshino_route_lookup(buffer, buflen) : -1;
    if (attr < 0) return real(buffer, buflen, event_info);

    unsigned int newlen = buflen + NILE_EXTRA_LEN;
    char *nbuf = calloc(1, newlen);
    if (!nbuf) return real(buffer, buflen, event_info);

    unsigned int split = attr + NLA_HDRLEN + NILE_EXTRA_OFFSET;
    memcpy(nbuf, buffer, split);
    memcpy(nbuf + split + NILE_EXTRA_LEN, buffer + split, buflen - split);
    uint16_t alen = NLA_HDRLEN + YOSHINO_CMD_DATA_LEN + NILE_EXTRA_LEN;
    memcpy(nbuf + attr, &alen, sizeof(alen));

    ALOGD("widened route lookup reply: link %u", rd32(buffer + split));
    int ret = real(nbuf, newlen, event_info);
    free(nbuf);
    return ret;
}
