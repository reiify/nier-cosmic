"""D-Bus in plain Python, as much as the services of the menu need (notify.py, tray.py), and the pictures they are sent."""
import os, re, shutil, socket, struct, tempfile, urllib.parse, zlib

BUS, BUS_PATH = "org.freedesktop.DBus", "/org/freedesktop/DBus"
ALIGN = {"y": 1, "g": 1, "v": 1, "n": 2, "q": 2, "b": 4, "i": 4, "u": 4, "h": 4, "s": 4, "o": 4, "a": 4, "x": 8, "t": 8, "d": 8, "(": 8, "{": 8}
FIXED = {"y": "B", "n": "h", "q": "H", "b": "I", "i": "i", "u": "I", "h": "I", "x": "q", "t": "Q", "d": "d"}
CALL, RETURN, ERROR, SIGNAL = 1, 2, 3, 4
FIELDS = {"path": (1, "o"), "iface": (2, "s"), "member": (3, "s"), "error": (4, "s"), "reply": (5, "u"), "to": (6, "s"), "sender": (7, "s"), "sig": (8, "g")}
CODES = {c: k for k, (c, _) in FIELDS.items()}


def split(sig):
    """The complete types of a signature: "sa{sv}i" -> ["s", "a{sv}", "i"]"""
    out, i = [], 0
    while i < len(sig):
        j = i
        while sig[j] == "a": j += 1
        depth = 0
        while True:
            depth += (sig[j] in "({") - (sig[j] in ")}")
            if depth == 0: break
            j += 1
        out.append(sig[i:j + 1]); i = j + 1
    return out


class Reader:
    def __init__(self, data, order): self.d, self.o, self.p = data, order, 0
    def one(self, t):
        c = t[0]; self.p += -self.p % ALIGN[c]
        if c in FIXED:
            v = struct.unpack_from(self.o + FIXED[c], self.d, self.p)[0]; self.p += struct.calcsize(FIXED[c])
            return bool(v) if c == "b" else v
        if c == "v": return self.one(self.one("g"))
        if c in "({": return tuple(self.one(x) for x in split(t[1:-1]))
        n = self.one("y" if c == "g" else "u")
        if c in "sog": v = self.d[self.p:self.p + n].decode("utf-8", "replace"); self.p += n + 1; return v
        self.p += -self.p % ALIGN[t[1]]; end = self.p + n
        if end > len(self.d): raise ValueError("array too long")
        if t == "ay": v = self.d[self.p:end]; self.p = end; return v
        out = []
        while self.p < end: out.append(self.one(t[1:]))
        return dict(out) if t[1] == "{" else out


def put(b, t, v):
    c = t[0]; b += bytes(-len(b) % ALIGN[c])
    if c in FIXED: b += struct.pack("<" + FIXED[c], v)
    elif c in "so": e = v.encode(); b += struct.pack("<I", len(e)) + e + b"\0"
    elif c == "g": e = v.encode(); b += bytes([len(e)]) + e + b"\0"
    elif c == "v": put(b, "g", v[0]); put(b, v[0], v[1])
    elif c == "a":
        at = len(b); b += bytes(4); b += bytes(-len(b) % ALIGN[t[1]]); start = len(b)
        for x in v.items() if isinstance(v, dict) else v: put(b, t[1:], x)
        struct.pack_into("<I", b, at, len(b) - start)
    else:
        for x, y in zip(split(t[1:-1]), v): put(b, x, y)


def address(env=os.environ):
    for a in env.get("DBUS_SESSION_BUS_ADDRESS", "").split(";"):
        kv = dict(x.split("=", 1) for x in a.partition(":")[2].split(",") if "=" in x)
        if a.startswith("unix:") and "path" in kv: return urllib.parse.unquote(kv["path"])
        if a.startswith("unix:") and "abstract" in kv: return "\0" + urllib.parse.unquote(kv["abstract"])
    return os.path.join(env.get("XDG_RUNTIME_DIR", "/run/user/%d" % os.getuid()), "bus")


SYSTEM = address({"DBUS_SESSION_BUS_ADDRESS": os.environ.get("DBUS_SYSTEM_BUS_ADDRESS") or "unix:path=/run/dbus/system_bus_socket"})

class Bus:
    def __init__(self, path=None):
        self.sock = socket.socket(socket.AF_UNIX); self.sock.connect(path or address())
        self.sock.sendall(b"\0AUTH EXTERNAL " + str(os.getuid()).encode().hex().encode() + b"\r\n")
        line = b""
        while not line.endswith(b"\r\n"):
            c = self.sock.recv(1)
            if not c: raise SystemExit("the bus closed the connection")
            line += c
        if not line.startswith(b"OK"): raise SystemExit("the bus refused: " + line.decode("ascii", "replace").strip())
        self.sock.sendall(b"BEGIN\r\n")
        self.serial, self.buf, self.waiting = 0, bytearray(), []
        self.call("Hello")

    def send(self, kind, sig="", args=(), flags=0, **fields):
        body = bytearray()
        for t, v in zip(split(sig), args): put(body, t, v)
        if sig: fields["sig"] = sig
        self.serial += 1
        head = bytearray(struct.pack("<cBBBII", b"l", kind, flags, 1, len(body), self.serial))
        put(head, "a(yv)", [(FIELDS[k][0], (FIELDS[k][1], v)) for k, v in fields.items()])
        self.sock.sendall(bytes(head) + bytes(-len(head) % 8) + body)
        return self.serial

    def parse(self):
        """The next whole message in the buffer, or None"""
        if len(self.buf) < 16: return None
        o = "<" if self.buf[0:1] == b"l" else ">"
        body, _, fields = struct.unpack_from(o + "III", self.buf, 4)
        start = 16 + fields + (-fields % 8)
        if len(self.buf) < start + body: return None
        data = bytes(self.buf[:start + body]); del self.buf[:start + body]
        r = Reader(data, o); r.p = 12
        m = {CODES[c]: v for c, v in r.one("a(yv)") if c in CODES}
        m.update(kind=data[1], flags=data[2], serial=struct.unpack_from(o + "I", data, 8)[0])
        r = Reader(data[start:], o)
        try: m["args"] = [r.one(t) for t in split(m.get("sig", ""))]
        except (ValueError, IndexError, KeyError, struct.error, RecursionError): m["args"] = None
        return m
    def fill(self):
        data = self.sock.recv(1 << 20)
        if not data: raise SystemExit("the bus closed the connection")
        self.buf += data
    def next(self):
        """A message that is already here, or None"""
        return self.waiting.pop(0) if self.waiting else self.parse()

    def call(self, member, sig="", args=()):
        """Asks the bus itself and waits; what arrives meanwhile is kept for next()"""
        n = self.send(CALL, sig, args, path=BUS_PATH, iface=BUS, member=member, to=BUS)
        while True:
            m = self.parse()
            if m is None: self.fill()
            elif m["kind"] in (RETURN, ERROR) and m.get("reply") == n:
                return m["args"][0] if m["kind"] == RETURN and m["args"] else None
            else: self.waiting.append(m)

    def owner(self, name):
        """(process id, program) of the service that has this name, or (0, "")"""
        who = self.call("GetNameOwner", "s", (name,))
        pid = who and self.call("GetConnectionUnixProcessID", "s", (who,)) or 0
        return pid, program(pid) if pid else ""


def program(pid):
    try: return os.path.basename(os.readlink("/proc/%d/exe" % pid)).replace(" (deleted)", "")
    except OSError: return "?"


def png(raw):
    """The pixels some programs send along, as a PNG file's content"""
    try: w, h, stride, alpha, bits, ch, data = raw
    except (TypeError, ValueError): return b""
    if bits != 8 or ch != (4 if alpha else 3) or not (0 < w <= 8192 and 0 < h <= 8192): return b""
    if stride < w * ch or len(data) < stride * (h - 1) + w * ch: return b""
    lines = b"".join(b"\0" + data[y * stride:y * stride + w * ch] for y in range(h))
    chunk = lambda t, d: struct.pack(">I", len(d)) + t + d + struct.pack(">I", zlib.crc32(t + d))
    return b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, 6 if alpha else 2, 0, 0, 0)) + chunk(b"IDAT", zlib.compress(lines, 1)) + chunk(b"IEND", b"")


def folder(kind):
    """A folder for pictures, in memory and only for this user; it removes those of earlier ones that were killed"""
    run = os.environ.get("XDG_RUNTIME_DIR") or tempfile.gettempdir()
    for d in os.listdir(run):
        m = re.fullmatch(r"nier-%s-(\d+)" % kind, d)
        if m and not os.path.exists("/proc/" + m[1]): shutil.rmtree(os.path.join(run, d), ignore_errors=True)
    path = os.path.join(run, "nier-%s-%d" % (kind, os.getpid()))
    os.mkdir(path, 0o700)
    return path
