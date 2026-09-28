#!/usr/bin/env python3
import os
from http.server import ThreadingHTTPServer, SimpleHTTPRequestHandler

os.chdir(os.path.dirname(os.path.abspath(__file__)))
server = ThreadingHTTPServer(("127.0.0.1", 4173), SimpleHTTPRequestHandler)
server.serve_forever()
