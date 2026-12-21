#!/usr/bin/env python3
"""Drives the web terminal through the proxy, as a browser does (ttyd protocol).

web.py <code> <passphrase> [menu choice ...]   prints everything the terminal shows
"""
import base64, json, os, re, ssl, sys, time
import websocket

code, passphrase, choices = sys.argv[1], sys.argv[2], sys.argv[3:]
ws = websocket.create_connection(
    "wss://hatch.example.org/ws", subprotocols=["tty"], timeout=5, origin="https://hatch.example.org",
    header=["Authorization: Basic " + base64.b64encode(b"sso:").decode()],
    sslopt={"ca_certs": os.environ["SSL_CERT_FILE"], "cert_reqs": ssl.CERT_REQUIRED})
ws.send(json.dumps({"AuthToken": "", "columns": 100, "rows": 40}).encode(), opcode=websocket.ABNF.OPCODE_BINARY)


def send(text):
    ws.send(b"0" + text.encode() + b"\r", opcode=websocket.ABNF.OPCODE_BINARY)


shown, pending, end = "", "", time.time() + 25
answers = [(r"One-time code: $", [code]), (r"Enter passphrase for \S+ $", [passphrase]),
           (r"\n> $", choices + ["q"]), (r"root@node-[ab]:\S*# $", ["echo LANDED=$(hostname); exit"])]
while time.time() < end:
    try:
        data = ws.recv()
    except websocket.WebSocketTimeoutException:
        continue
    except websocket.WebSocketException:
        break
    if not data:
        break
    if isinstance(data, str):
        data = data.encode()
    if data[:1] != b"0":
        continue
    text = data[1:].decode("utf-8", "replace")
    shown += text
    pending = re.sub(r"\x1b\[[0-9;?]*[A-Za-z]|\r", "", pending + text)
    for pattern, replies in answers:
        if re.search(pattern, pending):
            pending = ""
            if not replies:
                end = 0          # asked again after our only answer: refused
            else:
                send(replies.pop(0))
            break
print(shown)
