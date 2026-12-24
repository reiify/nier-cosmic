#!/usr/bin/env python3
"""The lock screen in place of COSMIC's: when to lock, and the check of the password.

lock.py serve      what COSMIC's session runs instead of cosmic-greeter (see on). It waits for logind to say "lock" or "going to
                   sleep", starts menu/locker.qml and keeps the computer awake until the screen is covered.
lock.py pam        the other half of that screen: asks PAM, as cosmic-greeter does. The same lines as greet.py, one JSON object each:
                     in   {"do": "begin"}   {"do": "answer", "text": "..."}   {"do": "power", "what": "suspend"}
                     out  {"users": [...], ...}   {"ask": "Password: ", "secret": true}   {"info": "..."}   {"denied": "..."}   {"error": "..."}   {"ok": true}
lock.py on | off   use it, or COSMIC's again; from now on and at every login
lock.py state      prints which one runs
lock.py check      whether it can work here

What makes it safe: the compositor keeps the screen closed when the program that locked it is gone, until another one takes the lock
over. COSMIC's own does so at once if it finds the file LOCK. So whatever goes wrong here ends in COSMIC's lock screen, and never
in an open one: that file is there from before the screen is locked until the password was right.
"""
import ctypes, json, os, pwd, queue, re, select, shutil, signal, socket, subprocess, sys, threading, time
sys.dont_write_bytecode = True; sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))      # -I leaves this folder out

HERE = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
HOME = os.environ.get("HOME") or pwd.getpwuid(os.getuid()).pw_dir
RUN = os.environ.get("XDG_RUNTIME_DIR", "/run/user/%d" % os.getuid())
SESSION = os.environ.get("XDG_SESSION_ID", "")
LOCK = "%s/cosmic-greeter-%s.lock" % (RUN, SESSION)          # the name and the meaning are cosmic-greeter's
READY = "%s/nier-lock-ready-%s" % (RUN, SESSION)
WRAPPER = HOME + "/.local/bin/cosmic-greeter"
MARK = "nier-cosmic"
LOGIN1, MANAGER = "org.freedesktop.login1", "/org/freedesktop/login1"
PATIENCE = 4                                                  # seconds for the screen to come up; logind waits 5 before it sleeps


def note(*what): print("nier-lock:", *what, file=sys.stderr, flush=True)
def say(**what): print(json.dumps(what, ensure_ascii=False), flush=True)
def quickshell():
    own = HOME + "/.local/share/nier-cosmic/quickshell"
    if os.access(own + "/bin/quickshell", os.X_OK):
        try: release = int(re.search(r"release (\d+)", open(own + "/VERSION").read())[1])
        except (OSError, TypeError): release = 0
        return own + "/bin/quickshell" if release >= 2 else None       # the first bundle was built without the lock
    return shutil.which("quickshell") or shutil.which("qs")
def ours(path):
    try: return MARK in open(path, errors="replace").read(400)
    except OSError: return False
def cosmics():
    """COSMIC's own program: the first of that name that is not the one put before it"""
    for d in (os.environ.get("PATH") or "/usr/local/bin:/usr/bin").split(":") + ["/usr/bin"]:
        p = os.path.join(d, "cosmic-greeter")
        if os.access(p, os.X_OK) and not ours(p): return p
def leave_with(sig):
    """This process ends when the one that started it does"""
    ctypes.CDLL(None).prctl(1, sig)


# ---- when to lock ----
class Logind:
    def __init__(self):
        from bus import Bus, SYSTEM
        self.bus = Bus(SYSTEM)
        # only what logind itself says counts: anybody may send a signal of this name
        self.who = self.bus.call("GetNameOwner", "s", (LOGIN1,))
        if not self.who: raise OSError("logind is not there")
        for m in ("type='signal',sender='%s',interface='%s.Session'" % (LOGIN1, LOGIN1), "type='signal',sender='%s',interface='%s.Manager',member='PrepareForSleep'" % (LOGIN1, LOGIN1)):
            self.bus.call("AddMatch", "s", (m,))
        self.path = self.ask("GetSession", "s", (SESSION,))
    def ask(self, member, sig, args):
        from bus import CALL, RETURN, ERROR
        n = self.bus.send(CALL, sig, args, path=MANAGER, iface=LOGIN1 + ".Manager", member=member, to=LOGIN1)
        end = time.monotonic() + 5
        while time.monotonic() < end:
            m = self.bus.parse()
            if m is None:
                if select.select([self.bus.sock], [], [], 1)[0]: self.bus.fill()
            elif m.get("reply") == n and m["kind"] in (RETURN, ERROR):
                if m["kind"] == ERROR: raise OSError("logind: %s" % (m["args"] or m.get("error")))
                return m["args"][0]
            else: self.bus.waiting.append(m)
        raise OSError("logind does not answer")
    def events(self):
        """What arrived: "lock", "unlock", "sleep", "awake" """
        from bus import SIGNAL
        while True:
            m = self.bus.next()
            if m is None: return
            if m["kind"] != SIGNAL or m.get("sender") != self.who: continue
            if m.get("path") == self.path and m.get("member") in ("Lock", "Unlock"): yield m["member"].lower()
            elif m.get("member") == "PrepareForSleep" and m.get("path") == MANAGER and m["args"]: yield "sleep" if m["args"][0] else "awake"


class Awake:
    """Asks logind to wait a moment before the computer sleeps, for as long as it is held. If this process is gone or becomes
    COSMIC's lock screen, it holds for three more seconds: time to close the screen"""
    def __init__(self): self.p = None; self.hold()
    def hold(self):
        if self.p: return
        try: self.p = subprocess.Popen(["systemd-inhibit", "--what=sleep", "--mode=delay", "--who=NieR lock screen", "--why=The screen is locked first",
                                        "sh", "-c", "read x || sleep 3"], stdin=subprocess.PIPE, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        except OSError as e: note("cannot delay the sleep:", e)
    def release(self):
        if not self.p: return
        try: self.p.stdin.write(b"x\n"); self.p.stdin.close()
        except OSError: pass
        self.p.wait(); self.p = None


class Locker:
    def __init__(self):
        self.screen = None
        self.awake = Awake()

    def hand_over(self, why, back=False):
        """COSMIC's lock screen goes on from here, in this very process: its session is found by the process it was started from.
        back: when it is unlocked, ours takes its place again"""
        note(why + "; COSMIC's own lock screen takes over")
        self.end()
        p = cosmics()
        if not p: raise SystemExit(1)                         # COSMIC's session starts all of this again
        if back and not os.fork():
            me = os.getppid(); os.setsid()
            while os.path.exists(LOCK) and os.getppid() == me: time.sleep(.3)
            time.sleep(1)
            if os.getppid() == me: os.kill(me, signal.SIGTERM)
            os._exit(0)
        os.execv(p, ["cosmic-greeter"])
    def end(self):
        if self.screen and self.screen.poll() is None: self.screen.kill(); self.screen.wait()

    def lock(self):
        if self.screen: return
        with open(LOCK, "w"): pass
        if os.path.exists(READY): os.unlink(READY)
        env = dict(os.environ, NIER_LOCK="1", NIER_LOGIN_READY=READY)
        # Chinese, Japanese and Korean write some signs differently: fonts are picked for the menu's language
        try: lang = json.load(open(HOME + "/.local/share/nier-cosmic/data/menu.json")).get("lang", "")
        except (OSError, ValueError, AttributeError): lang = ""
        if lang in ("zh-Hans", "zh-Hant", "ja", "ko"): env["FC_LANG"] = {"zh-Hans": "zh-cn", "zh-Hant": "zh-tw"}.get(lang, lang)
        qs = quickshell()
        if not qs: self.hand_over("Quickshell is missing")
        # it must not outlive this process: a lock that nobody watches could not be taken over
        try: self.screen = subprocess.Popen([qs, "-p", HERE + "/locker.qml"], env=env, stdin=subprocess.DEVNULL, preexec_fn=lambda: leave_with(signal.SIGKILL))
        except OSError as e: self.hand_over("the screen does not start: %s" % e)
        end = time.monotonic() + PATIENCE
        while not (os.path.exists(READY) and os.path.getsize(READY)):
            if self.screen.poll() is not None: break
            if time.monotonic() > end: self.hand_over("the screen did not come up in time")
            time.sleep(.03)
        self.awake.release()
        self.over()
    def over(self):
        """Has the screen ended? 0 is the one good way: unlocked"""
        if self.screen is None: return
        code = self.screen.poll()
        if code is None: return
        if code == 3: self.hand_over("asked for", back=True)
        if code: self.hand_over("the screen broke (%d)" % code)
        self.screen = None
        if os.path.exists(LOCK): os.unlink(LOCK)
        self.awake.hold()
    def tell(self, what):
        if self.screen: subprocess.Popen([quickshell(), "-p", HERE + "/locker.qml", "ipc", "call", "lock", what], stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)

    def run(self):
        from wire import Wire
        logind, desktop = Logind(), Wire()                    # the second only tells when the desktop is gone
        note("ready")
        if os.path.exists(LOCK): self.lock()                  # somebody before us was locked and is gone
        while True:
            for e in logind.events():
                if e == "lock": self.lock()
                elif e == "sleep": self.lock(); self.awake.release()
                elif e == "awake": self.awake.hold(); self.tell("awake")
                elif e == "unlock": self.tell("open")
            look = [logind.bus.sock, desktop.sock]
            fd = os.pidfd_open(self.screen.pid) if self.screen else -1
            if fd >= 0: look.append(fd)
            try: got = select.select(look, [], [])[0]
            finally:
                if fd >= 0: os.close(fd)
            if desktop.sock in got and not desktop.sock.recv(65536): self.end(); return
            if logind.bus.sock in got: logind.bus.fill()
            self.over()


def serve():
    leave_with(signal.SIGTERM)
    l = Locker()
    try: l.run()
    except Exception as e: l.hand_over("%s: %s" % (type(e).__name__, e))
    except SystemExit as e:                                   # a connection was lost
        if e.code == 1: raise
        l.hand_over(str(e.code))


# ---- the password ----
class Message(ctypes.Structure): _fields_ = [("style", ctypes.c_int), ("text", ctypes.c_char_p)]
class Answer(ctypes.Structure): _fields_ = [("text", ctypes.c_void_p), ("code", ctypes.c_int)]
TALK = ctypes.CFUNCTYPE(ctypes.c_int, ctypes.c_int, ctypes.POINTER(ctypes.POINTER(Message)), ctypes.POINTER(ctypes.c_void_p), ctypes.c_void_p)
class Conversation(ctypes.Structure): _fields_ = [("talk", TALK), ("data", ctypes.c_void_p)]

class Pam:
    SERVICE, ECHO_OFF, ECHO_ON = b"cosmic-greeter", 1, 2
    WRONG = (6, 7, 8, 10, 11, 13)                             # PAM_PERM_DENIED, AUTH_ERR, CRED_INSUFFICIENT, USER_UNKNOWN, MAXTRIES, ACCT_EXPIRED
    def __init__(self, user):
        self.user, self.answers, self.asked = user.encode(), queue.Queue(), 0
        self.pam, self.c = ctypes.CDLL("libpam.so.0"), ctypes.CDLL(None)
        self.c.calloc.restype = self.c.strdup.restype = ctypes.c_void_p
        self.c.calloc.argtypes = [ctypes.c_size_t, ctypes.c_size_t]; self.c.strdup.argtypes = [ctypes.c_char_p]
        self.pam.pam_start.argtypes = [ctypes.c_char_p, ctypes.c_char_p, ctypes.POINTER(Conversation), ctypes.POINTER(ctypes.c_void_p)]
        for f in (self.pam.pam_authenticate, self.pam.pam_acct_mgmt, self.pam.pam_end): f.argtypes = [ctypes.c_void_p, ctypes.c_int]
        self.pam.pam_strerror.argtypes = [ctypes.c_void_p, ctypes.c_int]; self.pam.pam_strerror.restype = ctypes.c_char_p
        self.conversation = Conversation(TALK(self.talk), None)      # kept: PAM calls it later
    def talk(self, n, messages, out, _):
        try:
            block = self.c.calloc(n, ctypes.sizeof(Answer))          # PAM frees this and the texts in it
            answers = ctypes.cast(block, ctypes.POINTER(Answer))
            for i in range(n):
                m = messages[i].contents; text = (m.text or b"").decode("utf-8", "replace")
                if m.style in (self.ECHO_OFF, self.ECHO_ON):
                    self.asked += 1
                    while not self.answers.empty(): self.answers.get()
                    say(ask=text, secret=m.style == self.ECHO_OFF)
                    answers[i].text = self.c.strdup(self.answers.get().replace("\0", "").encode())
                else: say(info=text)
            out[0] = block
            return 0
        except Exception: return 19                                  # PAM_CONV_ERR
    def once(self):
        """(right or not, what PAM says)"""
        h = ctypes.c_void_p()
        code = self.pam.pam_start(self.SERVICE, self.user, ctypes.byref(self.conversation), ctypes.byref(h))
        if code: return False, code, "PAM does not start"
        code = self.pam.pam_authenticate(h, 0) or self.pam.pam_acct_mgmt(h, 0)
        text = (self.pam.pam_strerror(h, code) or b"").decode("utf-8", "replace")
        self.pam.pam_end(h, code)
        return code == 0, code, text
    def run(self):
        mute = 0
        while True:
            start, self.asked = time.monotonic(), 0
            right, code, text = self.once()
            if right: say(ok=True); return
            say(**{"denied" if code in self.WRONG else "error": text})
            mute = 0 if self.asked else mute + 1                     # it fails without a question: COSMIC's own may know better
            if mute == 3: note("PAM asks nothing:", text); os._exit(1)
            time.sleep(max(0, .5 - (time.monotonic() - start)))


def pam():
    me = pwd.getpwuid(os.getuid()); icon = "/var/lib/AccountsService/icons/" + me.pw_name
    if os.path.islink(icon) or not os.access(icon, os.R_OK): icon = ""
    p, busy = Pam(me.pw_name), False
    say(users=[{"name": me.pw_name, "full": me.pw_gecos.split(",")[0] or me.pw_name, "icon": icon}], sessions=[os.environ.get("XDG_SESSION_DESKTOP") or "COSMIC"],
        user=me.pw_name, last={}, host=socket.gethostname())
    for line in sys.stdin:
        try: c = json.loads(line)
        except ValueError: continue
        if c.get("do") == "begin" and not busy: busy = True; threading.Thread(target=p.run, daemon=True).start()
        elif c.get("do") == "answer": p.answers.put(str(c.get("text", "")))
        elif c.get("do") == "power" and c.get("what") == "suspend": subprocess.Popen(["systemctl", "suspend"], stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL)


# ---- on and off ----
def running():
    """(process id, "nier" or "cosmic", its environment) of the lock screen of this desktop, or (0, "", {})"""
    here = lambda e: (e.get("XDG_RUNTIME_DIR"), e.get("WAYLAND_DISPLAY"))      # there may be a desktop inside this one
    for p in filter(str.isdigit, os.listdir("/proc")):
        try:
            if os.stat("/proc/" + p).st_uid != os.getuid(): continue
            args = open("/proc/%s/cmdline" % p, "rb").read().split(b"\0")
            own = os.path.abspath(__file__).encode() in args and b"serve" in args
            if not own and os.path.basename(args[0]) != b"cosmic-greeter": continue
            parent = re.search(r"(?m)^PPid:\s*(\d+)", open("/proc/%s/status" % p).read())[1]
            env = dict(x.split("=", 1) for x in open("/proc/%s/environ" % p, errors="replace").read().split("\0") if "=" in x)
            if open("/proc/%s/comm" % parent).read().strip() == "cosmic-session" and (here(env) == here(os.environ) or "WAYLAND_DISPLAY" not in os.environ):
                return int(p), "nier" if own else "cosmic", env
        except (OSError, TypeError): pass
    return 0, "", {}

def check():
    if not quickshell(): return "Quickshell with a session lock is missing: run ./install.sh again."
    if not cosmics(): return "cosmic-greeter was not found: this is made for COSMIC's lock screen."
    if not shutil.which("systemd-inhibit"): return "systemd-inhibit was not found."
    if not os.path.exists("/etc/pam.d/cosmic-greeter") and not os.path.exists("/usr/lib/pam.d/cosmic-greeter"): return "PAM does not know cosmic-greeter."
    try: ctypes.CDLL("libpam.so.0")
    except OSError: return "libpam was not found."

def switch(to):
    pid, now, env = running()
    if os.path.exists("%s/cosmic-greeter-%s.lock" % (RUN, env.get("XDG_SESSION_ID", SESSION))): raise SystemExit("The screen is locked.")
    if to == "nier":
        why = check()
        if why: raise SystemExit(why)
        if os.path.lexists(WRAPPER) and not ours(WRAPPER): raise SystemExit(WRAPPER + " is there already and not from this project.")
        # COSMIC's session looks the name up in its own PATH, which can differ from that of a terminal
        mine, theirs, dirs = os.path.dirname(WRAPPER), os.path.dirname(cosmics()), (env or os.environ).get("PATH", "").split(":")
        os.makedirs(mine, exist_ok=True)
        if mine not in dirs or theirs in dirs and dirs.index(theirs) < dirs.index(mine):
            raise SystemExit("COSMIC's session does not look for programs in ~/.local/bin first. If that folder is new, log in again and repeat this.")
        with open(WRAPPER + ".tmp", "w") as f: f.write(open(os.path.join(HERE, "lock-wrapper")).read())
        os.chmod(WRAPPER + ".tmp", 0o755); os.replace(WRAPPER + ".tmp", WRAPPER)
    elif ours(WRAPPER): os.unlink(WRAPPER)
    # COSMIC's session starts the other one in its place; ours is started again too, it may be an older one
    if pid and (now != to or to == "nier"): os.kill(pid, signal.SIGTERM)
    else: pid = 0
    end = time.monotonic() + 6
    while pid and (running()[0] in (0, pid) or running()[1] != to) and time.monotonic() < end: time.sleep(.1)
    print("lock screen:", {"nier": "NieR", "cosmic": "COSMIC"}.get(running()[1], "none runs; it comes back when you log in again"))


def main():
    mode = sys.argv[1] if len(sys.argv) == 2 else ""
    if mode == "serve": serve()
    elif mode == "pam": pam()
    elif mode in ("on", "off"): switch("nier" if mode == "on" else "cosmic")
    elif mode == "state": print(running()[1] or "none")
    elif mode == "check":
        why = check()
        if why: raise SystemExit(why)
    else: raise SystemExit(__doc__)


if __name__ == "__main__":
    try: main()
    except (KeyboardInterrupt, BrokenPipeError): pass
