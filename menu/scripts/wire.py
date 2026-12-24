"""The Wayland protocol in plain Python, as much as windows.py and clipboard.py need."""
import os, socket, struct


class Args:
    """Reads the arguments of one event."""
    def __init__(self, data): self.d, self.p = data, 0
    def u(self): v = struct.unpack_from("<I", self.d, self.p)[0]; self.p += 4; return v
    def i(self): v = struct.unpack_from("<i", self.d, self.p)[0]; self.p += 4; return v
    def raw(self): n = self.u(); v = self.d[self.p:self.p + n]; self.p += (n + 3) & ~3; return v
    def s(self): return self.raw().rstrip(b"\0").decode("utf-8", "replace")


class Wire:
    """A connection to the compositor. Who uses it adds event(object, interface, opcode, args)"""
    KEEP_FDS = False                       # whether files that come with events are wanted (in self.fds, in their order)
    def __init__(self):
        path = os.environ.get("WAYLAND_DISPLAY", "wayland-0")
        self.sock = socket.socket(socket.AF_UNIX)
        self.sock.connect(path if path.startswith("/") else os.path.join(os.environ["XDG_RUNTIME_DIR"], path))
        self.next_id, self.buf, self.fds, self.synced = 2, b"", [], set()
        self.kind = {1: "wl_display"}      # object id -> interface
        self.bound = {}                    # interface -> object id (the single ones)
    def start(self): self.registry = self.new("wl_registry"); self.send(1, 1, self.registry); self.roundtrip()

    def new(self, kind): n = self.next_id; self.next_id += 1; self.kind[n] = kind; return n
    def send(self, obj, op, *args, fd=None):
        b = b""
        for a in args:
            if isinstance(a, str): e = a.encode() + b"\0"; b += struct.pack("<I", len(e)) + e + b"\0" * (-len(e) % 4)
            else: b += struct.pack("<I", a)
        b = struct.pack("<II", obj, (len(b) + 8) << 16 | op) + b
        if fd is None: self.sock.sendall(b)
        else: socket.send_fds(self.sock, [b], [fd])
    def roundtrip(self):
        cb = self.new("wl_callback"); self.send(1, 0, cb)
        while cb not in self.synced: self.read()
    def read(self):
        data, fds, _, _ = socket.recv_fds(self.sock, 65536, 16)
        if not data: raise SystemExit("the compositor closed the connection")
        if self.KEEP_FDS: self.fds += fds
        else:
            for f in fds: os.close(f)
        self.buf += data
        while len(self.buf) >= 8:
            obj, x = struct.unpack_from("<II", self.buf); n = x >> 16
            if n < 8: raise SystemExit("broken message")
            if len(self.buf) < n: break
            body, self.buf = self.buf[8:n], self.buf[n:]
            kind, op, a = self.kind.get(obj, ""), x & 0xffff, Args(body)
            if kind == "wl_callback": self.synced.add(obj)
            elif kind != "wl_display": self.event(obj, kind, op, a)
            elif op == 0: who, code, msg = a.u(), a.u(), a.s(); raise SystemExit("protocol error %s %d: %s" % (self.kind.get(who), code, msg))
            elif op == 1: self.kind.pop(a.u(), None)
