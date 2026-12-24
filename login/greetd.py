#!/usr/bin/env python3
"""A greetd that logs nobody in, to try the login screen without one: greetd.py <socket>
Every user exists, the password is "nier". It takes as long over a wrong one as the real one does."""
import json, os, socket, struct, sys, threading, time

def answer(kind, **more): return dict(type=kind, **more)
def talk(c):
    state, tries = "", 0
    def get(n):
        b = b""
        while len(b) < n:
            d = c.recv(n - len(b))
            if not d: raise EOFError
            b += d
        return b
    while True:
        try: req = json.loads(get(struct.unpack("=I", get(4))[0]))
        except (EOFError, ConnectionError): return
        kind = req["type"]
        print("greetd:", {k: v if k != "response" else "..." for k, v in req.items()}, flush=True)
        if kind == "cancel_session": state = ""; r = answer("success")
        elif kind == "create_session":
            if state: r = answer("error", error_type="error", description="a session is already being configured")
            else: state = "asked"; r = answer("auth_message", auth_message_type="secret", auth_message="Password: ")
        elif kind == "post_auth_message_response":
            if state == "told":
                state = "failed"; r = answer("error", error_type="auth_error", description="pam_authenticate: AUTH_ERR")
            elif state != "asked": r = answer("error", error_type="error", description="no session under configuration")
            elif req.get("response") == "nier": time.sleep(.3); state = "ready"; r = answer("success")
            else:
                time.sleep(2); tries += 1
                if tries % 3 == 0: state = "told"; r = answer("auth_message", auth_message_type="info", auth_message="The account is locked for a moment (only a trial)")
                else: state = "failed"; r = answer("error", error_type="auth_error", description="pam_authenticate: AUTH_ERR")
        elif kind == "start_session":
            r = answer("success") if state == "ready" else answer("error", error_type="error", description="session is not ready"); state = ""
        else: r = answer("error", error_type="error", description="unknown request")
        d = json.dumps(r).encode(); c.sendall(struct.pack("=I", len(d)) + d)

if __name__ == "__main__":
    if len(sys.argv) != 2: raise SystemExit(__doc__)
    s = socket.socket(socket.AF_UNIX)
    if os.path.exists(sys.argv[1]): os.unlink(sys.argv[1])
    s.bind(sys.argv[1]); s.listen()
    while True: threading.Thread(target=talk, args=(s.accept()[0],), daemon=True).start()
