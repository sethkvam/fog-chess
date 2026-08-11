#!/usr/bin/env python3
"""Print an available ephemeral UDP port on the loopback interface."""

import socket


with socket.socket(socket.AF_INET, socket.SOCK_DGRAM) as probe:
    probe.bind(("127.0.0.1", 0))
    print(probe.getsockname()[1])
