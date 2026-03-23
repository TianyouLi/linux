/* SPDX-License-Identifier: GPL-2.0 */
#ifndef __PERF_HTTP_SERVER_H
#define __PERF_HTTP_SERVER_H

struct perf_session;

int http_server_start(struct perf_session *session, unsigned long nr_entries, int port);

#endif /* __PERF_HTTP_SERVER_H */
