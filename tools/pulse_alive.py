#!/usr/bin/env python3
"""Exit with 0 if the PulseAudio server in $PULSE_SERVER answers within 2 seconds.

After Windows sleeps, WSLg's server can still accept connections but never
answer, which makes programs wait for half a minute. This sends the first
message of PulseAudio's native protocol (AUTH). Any answer will do.
"""
import os
import socket
import struct
import sys

COMMAND_AUTH, TAG, VERSION, COOKIE = 8, 0, 32, bytes(256)

path = os.environ.get("PULSE_SERVER", "unix:/mnt/wslg/PulseServer")
if not path.startswith("unix:"):
    sys.exit(0)  # not WSLg's, so leave it alone

message = b"L%sL%sL%sx%s" % (struct.pack(">I", COMMAND_AUTH), struct.pack(">I", TAG),
                             struct.pack(">I", VERSION), struct.pack(">I", len(COOKIE))) + COOKIE
# Length, channel (-1 for commands), offset (two words), flags
header = struct.pack(">IIIII", len(message), 0xFFFFFFFF, 0, 0, 0)
try:
    with socket.socket(socket.AF_UNIX) as server:
        server.settimeout(2)
        server.connect(path[5:])
        server.sendall(header + message)
        sys.exit(0 if server.recv(1) else 1)
except OSError:
    sys.exit(1)
