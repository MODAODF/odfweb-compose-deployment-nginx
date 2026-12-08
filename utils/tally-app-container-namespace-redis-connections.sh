#!/usr/bin/env bash
# Monitor Redis-bound sockets in a Docker container's network namespace and log the output.
#
# Copyright 2026 OSS Integral Institute Co., Ltd. <https://www.ossii.com.tw/contact>
# SPDX-License-Identifier: AGPL-3.0-or-later

if ! set -eu; then
    printf \
        'Error: Unable to configure defensive script interpreter behaviors.\n' \
        1>&2
    exit 1
fi

if test "${EUID}" -ne 0; then
    printf \
        'Error: This script must be run as root.\n' \
        1>&2
    exit 1
fi

if ! app_id="$(docker compose ps -q app)"; then
    printf \
        'Error: Unable to query the identifier of the app compose service.\n' \
        1>&2
    exit 1
fi

if ! app_pid="$(docker inspect --format '{{.State.Pid}}' "$app_id")"; then
    printf \
        'Error: Unable to query the process identifier of the app compose service.\n' \
        1>&2
    exit 1
fi

# Read the port range and any reserved ports in app's network namespace.
if ! nsenter -t "$app_pid" -n \
    sysctl net.ipv4.ip_local_port_range net.ipv4.ip_local_reserved_ports; then
    printf 'Error: Unable to read port range and reserved ports in the network namespace of the app compose service.\n' 1>&2
    exit 1
fi

if ! sockets=$(sudo nsenter -t "$app_pid" -n ss -Htan 'dport = :6379'); then
    printf 'Error: Unable to query Redis-bound sockets in the network namespace of the app compose service.\n' 1>&2
    exit 1
fi

if ! printf '%s\n' "$sockets" \
    | awk 'NF {
    src = $4
    sub(/:[0-9]+$/, "", src)
    total[src " -> " $5]++
    states[src " -> " $5 " " $1]++
}
END {
    for (peer in total) print total[peer], peer, "TOTAL"
    for (key in states) print states[key], key
    if (NR == 1 && NF == 0) print "0 matching sockets"
}' \
    | sort -nr; then
    printf 'Error: Unable to process Redis-bound sockets in the network namespace of the app compose service.\n' 1>&2
    exit 1
fi
