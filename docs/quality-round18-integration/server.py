from http.server import ThreadingHTTPServer,SimpleHTTPRequestHandler
from functools import partial
class Preview(SimpleHTTPRequestHandler):
 def end_headers(self):
  self.send_header('Cross-Origin-Opener-Policy','same-origin');self.send_header('Cross-Origin-Embedder-Policy','require-corp');self.send_header('Cache-Control','no-store');super().end_headers()
 def log_message(self,*args):pass
Preview.extensions_map.update({'.wasm':'application/wasm','.js':'text/javascript'})
ThreadingHTTPServer(('127.0.0.1',18619),partial(Preview,directory='/home/user/round18-integration/ui-web')).serve_forever()
