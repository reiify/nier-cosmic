#!/usr/bin/env python3
"""The login screen's other half: who can log in, the talk with greetd, and the chosen user's keyboard and monitors.

greet.py serve     reads one JSON object per line from its input:
                     {"do": "begin", "user": "name"}       start over with this user
                     {"do": "answer", "text": "..."}       what was asked for, mostly the password
                     {"do": "start", "session": "COSMIC"}  after "ok"
                     {"do": "power", "what": "suspend" | "reboot" | "poweroff"}
                   and prints:
                     {"users": [{"name", "full", "icon"}], "sessions": ["COSMIC"], "user": "name", "last": {"name": "COSMIC"}, "host": "..."}
                     {"ask": "Password: ", "secret": true}   {"info": "..."}   {"ok": true}   {"started": true}
                     {"denied": "..."}  wrong password, a new talk has begun     {"error": "..."}  something else, likewise
                     {"layouts": ["us", "ru"]}
greet.py wishes    prints the settings of all users, as COSMIC's own greeter service hands them out (only the login screen may ask)

It speaks greetd's protocol itself (greetd-ipc(7)): a length and a JSON object, one answer to every request, in order. What is
typed goes from the input to greetd and nowhere else. When the input closes, a talk that was not finished is cancelled.
"""
import json, os, pwd, re, selectors, shlex, shutil, socket, struct, subprocess, sys
sys.dont_write_bytecode = True; sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))      # -I leaves this folder out

HOME = os.environ.get("HOME", "/")
STATE = HOME + "/.local/state/nier-greeter.json"
COMP = HOME + "/.config/cosmic/com.system76.CosmicComp/v1/"
KEYS = ("xkb_config", "input_default", "input_touchpad", "keyboard_config")       # of COSMIC's compositor, taken over from the user


def read(path):
    try: return open(path, encoding="utf-8", errors="replace").read()
    except OSError: return ""
def write(path, text):
    try:
        os.makedirs(os.path.dirname(path), exist_ok=True)
        with open(path + ".tmp", "w", encoding="utf-8") as f: f.write(text)
        os.replace(path + ".tmp", path)
    except OSError as e: print("cannot write %s: %s" % (path, e), file=sys.stderr)
def say(**what): print(json.dumps(what, ensure_ascii=False), flush=True)


# ---- who and what can be started: the same choice as COSMIC's greeter makes ----
def users():
    limit = dict(re.findall(r"(?m)^\s*(UID_MIN|UID_MAX)\s+(\d+)", read("/etc/login.defs")))
    low, high = int(limit.get("UID_MIN", 1000)), int(limit.get("UID_MAX", 65000))
    out = {}
    for p in pwd.getpwall():
        if not low <= p.pw_uid <= high or os.path.basename(p.pw_shell) in ("false", "nologin"): continue
        icon = "/var/lib/AccountsService/icons/" + p.pw_name
        if os.path.islink(icon) or not os.path.isfile(icon) or not os.access(icon, os.R_OK): icon = ""
        out[p.pw_name] = {"name": p.pw_name, "full": p.pw_gecos.split(",")[0] or p.pw_name, "icon": icon, "uid": p.pw_uid}
    return sorted(out.values(), key=lambda u: u["uid"])

def sessions():
    """name -> (command, environment)"""
    out = {}
    for base in (os.environ.get("XDG_DATA_DIRS") or "/usr/local/share:/usr/share").split(":"):
        for kind in ("wayland", "x11"):
            d = os.path.join(base, "wayland-sessions" if kind == "wayland" else "xsessions")
            if kind == "x11" and not shutil.which("startx"): continue
            for f in sorted(os.listdir(d)) if os.path.isdir(d) else ():
                if not f.endswith(".desktop"): continue
                part = re.split(r"(?m)^\[", read(os.path.join(d, f)))
                part = next((p for p in part if p.startswith("Desktop Entry]")), "")
                e = dict(re.findall(r"(?m)^([A-Za-z]+)[ \t]*=[ \t]*(.*?)[ \t]*$", part))
                if not e.get("Name") or not e.get("Exec") or e.get("Hidden") == "true" or e.get("NoDisplay") == "true": continue
                if e.get("TryExec") and not shutil.which(e["TryExec"]): continue
                try: run = shlex.split(e["Exec"])
                except ValueError: continue
                env = ["XDG_SESSION_TYPE=" + kind]
                names = ":".join(n for n in re.split(r"[;:]", e.get("DesktopNames", "")) if n)
                if names: env += ["XDG_CURRENT_DESKTOP=" + names, "XDG_SESSION_DESKTOP=" + names.split(":")[0]]
                # the environment is also part of the command, so that it survives the login shell
                out.setdefault(e["Name"], ((["startx"] if kind == "x11" else []) + ["/usr/bin/env"] + env + run, env))
    return out


# ---- the user's settings, from com.system76.CosmicGreeter ----
def value(text, at):
    """The end of the RON value that starts at `at`"""
    depth, i = 0, at
    while i < len(text):
        c = text[i]
        if c == '"':
            i += 1
            while i < len(text) and text[i] != '"': i += 2 if text[i] == "\\" else 1
        elif c in "([{": depth += 1
        elif c in ")]}":
            if depth == 0: return i
            depth -= 1
            if depth == 0: return i + 1
        elif c == "," and depth == 0: return i
        i += 1
    return i

def wishes(text):
    """{user: {"xkb_config": RON, ..., "outputs": [KDL]}} from what the service sends. It holds the wallpapers too, as lists of
    numbers: many megabytes that are passed over here."""
    out, marks = {}, [m for m in re.finditer(r'\(uid:\d+,name:"([^"\\]*)",full_name:', text)]
    for m, after in zip(marks, marks[1:] + [None]):
        end, mine = after.start() if after else len(text), {}
        for key, name in (("xkb_config", "xkb_config_opt:Some("), ("input_default", "input_default:"), ("input_touchpad", "input_touchpad:"),
                          ("keyboard_config", "keyboard_config:"), ("outputs", "kdl_output_lists:")):
            i = text.rfind("," + name, m.end(), end)
            if i >= 0: i += len(name) + 1; mine[key] = text[i:value(text, i)]
        lists = []
        for s in re.findall(r'"(?:[^"\\]|\\.)*"', mine.pop("outputs", "")):
            try: lists.append(json.loads(re.sub(r"\\'", "'", s), strict=False))
            except ValueError: pass
        mine["outputs"] = lists
        out[m[1]] = mine
    return out

def ask_service():
    os.environ["DBUS_SESSION_BUS_ADDRESS"] = "unix:path=/run/dbus/system_bus_socket"
    from bus import Bus, CALL, RETURN, ERROR
    try: b = Bus()
    except OSError as e: raise SystemExit("no system bus: %s" % e)
    name = "com.system76.CosmicGreeter"
    n = b.send(CALL, path="/com/system76/CosmicGreeter", iface=name, member="GetUserData", to=name)
    while True:
        m = b.next()
        if m is None: b.fill()
        elif m.get("reply") == n and m["kind"] == RETURN: return m["args"][0]
        elif m.get("reply") == n and m["kind"] == ERROR: raise SystemExit("the greeter service refused: %s" % (m["args"] or m.get("error")))

def screens(kdl):
    """What matters of a list of monitors: {name: (make, model, on, position, scale, transform, mode)}"""
    out = {}
    for m in re.finditer(r'(?m)^output "([^"]+)"([^\n{]*)\{(.*?)^\}', kdl, re.S):
        find = lambda rx: (re.search(rx, m[3]) or [None, ""])[1]
        out[m[1]] = (find(r'make="([^"]*)"'), find(r'model="([^"]*)"'), "#false" not in m[2], find(r"(?m)^\s*position (.+?)\s*$"),
                     find(r"(?m)^\s*scale ([\d.]+)").rstrip("0").rstrip("."), find(r'transform "?(\w+)'), find(r"(?m)^\s*mode (\d+ \d+ \d+)[^\n]*current=#true"))
    return out

def arrange(lists):
    """Sets the monitors up as the user has them, if the very same ones are connected"""
    try: now = screens(subprocess.run(["cosmic-randr", "list", "--kdl"], stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, timeout=5).stdout.decode())
    except (OSError, subprocess.TimeoutExpired): return
    ident = lambda s: {n: v[:2] for n, v in s.items()}
    for l in lists:
        want = screens(l)
        if want and ident(want) == ident(now) and any(v[2] for v in want.values()):
            if want != now:
                try: subprocess.run(["cosmic-randr", "kdl"], input=l.encode(), stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, timeout=10)
                except (OSError, subprocess.TimeoutExpired): pass
            return


# ---- greetd ----
class Greetd:
    """One connection. Requests wait for the answer to the one before; `talk` tells whose answer it is, so that what still
    comes for a user who was left again is passed over."""
    def __init__(self):
        self.sock = socket.socket(socket.AF_UNIX); self.sock.connect(os.environ["GREETD_SOCK"])
        self.buf, self.queue, self.open, self.talk, self.user, self.ready = b"", [], None, 0, "", False
    def ask(self, **req):
        self.queue.append((self.talk, req)); self.push()
    def push(self):
        if self.open or not self.queue: return
        self.open = self.queue.pop(0)
        data = json.dumps(self.open[1]).encode()
        self.sock.sendall(struct.pack("=I", len(data)) + data)
        self.open = (self.open[0], self.open[1]["type"])          # not what was typed
    def begin(self, user):
        self.talk += 1; self.user = user; self.ready = False
        self.queue = []
        self.ask(type="cancel_session")
        if user: self.ask(type="create_session", username=user)
    def read(self):
        data = self.sock.recv(65536)
        if not data: raise SystemExit("greetd closed the connection")
        self.buf += data
        while len(self.buf) >= 4:
            n = struct.unpack_from("=I", self.buf)[0]
            if len(self.buf) < 4 + n: break
            answer = json.loads(self.buf[4:4 + n]); self.buf = self.buf[4 + n:]
            (talk, asked), self.open = self.open, None
            if talk == self.talk and asked != "cancel_session": self.take(asked, answer)
            self.push()
    def leave(self):
        """Nobody is there any more. A session that was started is not touched by this"""
        self.begin(""); self.sock.settimeout(5)
        try:
            while self.open or self.queue: self.read()
        except (OSError, SystemExit): pass
    def take(self, asked, a):
        if a["type"] == "auth_message":
            kind, text = a["auth_message_type"], a["auth_message"]
            if kind in ("visible", "secret"): say(ask=text, secret=kind == "secret")
            else: say(info=text); self.ask(type="post_auth_message_response", response=None)      # greetd waits for a word after each
        elif a["type"] == "success":
            if asked == "start_session": say(started=True)
            else: self.ready = True; say(ok=True)
        else:
            say(**{"denied" if a.get("error_type") == "auth_error" else "error": a.get("description", "")})
            self.begin(self.user)


def serve():
    g, all_sessions, people = Greetd(), sessions(), users()
    try: state = json.loads(read(STATE))
    except ValueError: state = {}
    last = {k: v for k, v in (state.get("last") or {}).items() if v in all_sessions} if isinstance(state, dict) else {}
    user = state.get("user", "") if isinstance(state, dict) else ""
    if user not in [p["name"] for p in people]:                # the first time: who COSMIC's greeter had last
        uid = re.search(r"\d+", read(HOME + "/.config/cosmic/com.system76.CosmicGreeter/v1/last_user"))
        user = next((p["name"] for p in people if uid and p["uid"] == int(uid[0])), people[0]["name"] if people else "")
    say(users=people, sessions=sorted(all_sessions, key=lambda s: (s != "COSMIC", s)), user=user, last=last, host=socket.gethostname())

    own = {}                                                   # wishes, once they are here
    def suit(name):
        mine = own.get(name)
        if not mine: return
        for k in KEYS:
            if mine.get(k) and read(COMP + k) != mine[k]: write(COMP + k, mine[k])
        m = re.search(r'\blayout:\s*"([^"]*)"', mine.get("xkb_config", ""))
        if m: say(layouts=[l for l in m[1].split(",") if l])
        arrange(mine["outputs"])

    sel = selectors.DefaultSelector()
    sel.register(0, selectors.EVENT_READ, "in"); sel.register(g.sock, selectors.EVENT_READ, "greetd")
    # asked in a process of its own: the answer is large, and the screen does not wait for it. Without it the login works too
    try:
        helper = subprocess.Popen([sys.executable or "python3", "-I", os.path.abspath(__file__), "wishes"], stdin=subprocess.DEVNULL, stdout=subprocess.PIPE)
        sel.register(helper.stdout, selectors.EVENT_READ, "own")
    except OSError as e: print("no user settings: %s" % e, file=sys.stderr)
    typed, got = b"", b""
    while True:
        for key, _ in sel.select():
            if key.data == "greetd": g.read()
            elif key.data == "own":
                data = os.read(helper.stdout.fileno(), 65536); got += data
                if data: continue
                sel.unregister(helper.stdout); helper.wait()
                try: own.update(json.loads(got))
                except ValueError: pass
                got = b""; suit(g.user or user)
            else:
                data = os.read(0, 65536)
                if not data: g.leave(); return
                typed += data
                *lines, typed = typed.split(b"\n")
                for line in lines:
                    try: c = json.loads(line)
                    except ValueError: continue
                    do = c.get("do")
                    if do == "begin": g.begin(str(c.get("user", ""))); suit(g.user)
                    elif do == "answer": g.ask(type="post_auth_message_response", response=str(c.get("text", "")))
                    elif do == "start" and g.ready:
                        s = c.get("session")
                        if s not in all_sessions: s = "COSMIC" if "COSMIC" in all_sessions else next(iter(all_sessions), None)
                        if s is None: say(error="no session found"); continue
                        if g.user in [p["name"] for p in people]:
                            last[g.user] = s; write(STATE, json.dumps({"user": g.user, "last": last}))
                        cmd, env = all_sessions[s]
                        g.ask(type="start_session", cmd=cmd, env=env)
                    elif do == "power" and c.get("what") in ("suspend", "reboot", "poweroff"):
                        subprocess.Popen(["systemctl", c["what"]], stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL)


if __name__ == "__main__":
    mode = sys.argv[1] if len(sys.argv) == 2 else ""
    try:
        if mode == "serve": serve()
        elif mode == "wishes": print(json.dumps(wishes(ask_service())))
        else: raise SystemExit(__doc__)
    except (KeyboardInterrupt, BrokenPipeError): pass
