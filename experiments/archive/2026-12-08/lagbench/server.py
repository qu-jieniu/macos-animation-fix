import http.server, json, time, threading
LOG=open('/tmp/lagbench/events.jsonl','a')
class H(http.server.SimpleHTTPRequestHandler):
    def do_POST(self):
        n=int(self.headers['Content-Length']); d=json.loads(self.rfile.read(n)); d['rx']=time.time()*1000
        LOG.write(json.dumps(d)+'\n'); LOG.flush(); self.send_response(204); self.end_headers()
    def log_message(self,*a): pass
http.server.ThreadingHTTPServer(('127.0.0.1',8765),H).serve_forever()
