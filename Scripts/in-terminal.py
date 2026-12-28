#!/usr/bin/env python3
"""Runs a program the way a person does, in a terminal window, and prints what they would see.

Usage: Scripts/in-terminal.py <columns> <program> [arguments]

aidu shows colors, a notice while it works, and hints only to someone watching, and none of that
runs in the unit tests or in a pipe. This ends with the program's own exit status.
"""

import fcntl
import os
import pty
import struct
import sys
import termios

columns, command = int(sys.argv[1]), sys.argv[2:]
ready, go = os.pipe()
child, terminal = pty.fork()
if child == 0:
    os.close(go)
    os.read(ready, 1)  # until the window has its size
    os.environ["TERM"] = "xterm-256color"
    os.execvp(command[0], command)

os.close(ready)
fcntl.ioctl(terminal, termios.TIOCSWINSZ, struct.pack("HHHH", 40, columns, 0, 0))
os.write(go, b"x")
os.close(go)

seen = b""
while True:
    try:
        chunk = os.read(terminal, 65536)
    except OSError:  # how a terminal says that the program has left
        break
    if not chunk:
        break
    seen += chunk

_, status = os.waitpid(child, 0)
sys.stdout.write(seen.decode().replace("\r\n", "\n"))
sys.stdout.flush()
sys.exit(os.waitstatus_to_exitcode(status) if os.WIFEXITED(status) else 128 + os.WTERMSIG(status))
