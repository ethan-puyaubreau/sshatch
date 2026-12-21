#!/usr/bin/env python3
"""Notification sink, clock reference and a target that answers a probe but refuses the connection.

POST /notify  records the body     GET /events   returns what was recorded
POST /hang    never answers        GET /clock    right Date header    GET /shifted  Date five minutes ahead
Port 2222: sends an SSH banner, then closes.
"""
import http.server, socketserver, threading, time

EVENTS = []


class Handler(http.server.BaseHTTPRequestHandler):
    def date_time_string(self, timestamp=None):
        return super().date_time_string(time.time() + (300 if self.path == "/shifted" else 0))

    def do_POST(self):
        body = self.rfile.read(int(self.headers.get("Content-Length", 0))).decode()
        if self.path == "/hang":
            time.sleep(60)
        EVENTS.append(body)
        self.reply("")

    def do_GET(self):
        self.reply("\n".join(EVENTS) + "\n" if self.path == "/events" else "")

    def reply(self, text):
        self.send_response(200)
        self.send_header("Content-Length", str(len(text.encode())))
        self.end_headers()
        self.wfile.write(text.encode())

    def log_message(self, *args):
        pass


class Flaky(socketserver.BaseRequestHandler):
    def handle(self):
        self.request.sendall(b"SSH-2.0-flaky\r\n")


socketserver.ThreadingTCPServer.allow_reuse_address = True
threading.Thread(target=socketserver.ThreadingTCPServer(("", 2222), Flaky).serve_forever, daemon=True).start()
http.server.ThreadingHTTPServer(("", 8080), Handler).serve_forever()
