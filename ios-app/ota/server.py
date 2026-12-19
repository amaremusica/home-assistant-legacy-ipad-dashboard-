#!/usr/bin/env python3
"""Instalator HA Panel przez Wi-Fi (bez kabla).

Na iPadzie w Safari: http://<IP-Maca>:8000
  1. certyfikat  -> iPad ufa lokalnemu HTTPS tego Maca
  2. UDID        -> iPad sam odsyła swój UDID (profil "Profile Service")
  3. instalacja  -> itms-services:// pobiera build/HAPanel.ipa po HTTPS

Uruchom:  python3 ota/server.py   (z folderu ipad-ha-app)
"""
import html, os, time, urllib.parse, plistlib, re, socket, ssl, subprocess, sys, threading, uuid
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

HERE = os.path.dirname(os.path.abspath(__file__))
APP_DIR = os.path.dirname(HERE)
IPA = os.path.join(APP_DIR, "build", "HAPanel.ipa")
INFO = os.path.join(APP_DIR, "build", "HAPanel.app", "Info.plist")
CERTS = os.path.join(HERE, "certs")
UDID_FILE = os.path.join(HERE, "udid.txt")
HTTP_PORT, HTTPS_PORT = 8000, 8443


def lan_ip():
    s = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
    try:
        s.connect(("10.255.255.255", 1))
        return s.getsockname()[0]
    finally:
        s.close()


IP = sys.argv[1] if len(sys.argv) > 1 else lan_ip()


def run(*a):
    subprocess.run(a, check=True, capture_output=True)


def ensure_certs():
    """Własne CA + certyfikat serwera na IP Maca (iOS 10 wymaga zaufanego HTTPS dla itms-services)."""
    os.makedirs(CERTS, exist_ok=True)
    ca_key, ca_crt = os.path.join(CERTS, "ca.key"), os.path.join(CERTS, "ca.crt")
    key, crt = os.path.join(CERTS, "server.key"), os.path.join(CERTS, "server.crt")
    ip_mark = os.path.join(CERTS, "server.ip")
    if not os.path.exists(ca_crt):
        run("openssl", "req", "-x509", "-newkey", "rsa:2048", "-nodes", "-keyout", ca_key, "-out", ca_crt,
            "-days", "825", "-subj", "/CN=HA Panel instalator (lokalny)",
            "-addext", "basicConstraints=critical,CA:TRUE", "-addext", "keyUsage=critical,keyCertSign,cRLSign")
    old_ip = open(ip_mark).read() if os.path.exists(ip_mark) else ""
    if not os.path.exists(crt) or old_ip != IP:
        csr, ext = os.path.join(CERTS, "server.csr"), os.path.join(CERTS, "server.ext")
        with open(ext, "w") as f:
            f.write("basicConstraints=CA:FALSE\nkeyUsage=critical,digitalSignature,keyEncipherment\n"
                    "extendedKeyUsage=serverAuth\nsubjectAltName=IP:%s\n" % IP)
        run("openssl", "req", "-newkey", "rsa:2048", "-nodes", "-keyout", key, "-out", csr, "-subj", "/CN=" + IP)
        run("openssl", "x509", "-req", "-in", csr, "-CA", ca_crt, "-CAkey", ca_key, "-CAcreateserial",
            "-out", crt, "-days", "800", "-sha256", "-extfile", ext)
        with open(ip_mark, "w") as f:
            f.write(IP)
    return ca_crt, crt, key


def app_info():
    try:
        with open(INFO, "rb") as f:
            p = plistlib.load(f)
        return p.get("CFBundleIdentifier", "?"), p.get("CFBundleShortVersionString", "1.0")
    except OSError:
        return "?", "1.0"


def udid_profile():
    payload = {
        "PayloadContent": {
            # Zwykły HTTP: odczyt UDID nie zależy od zaufania do certyfikatu (iOS 10 potrafi odrzucić HTTPS bez słowa)
            "URL": "http://%s:%d/udid" % (IP, HTTP_PORT),
            "DeviceAttributes": ["UDID", "PRODUCT", "VERSION", "DEVICE_NAME"],
        },
        "PayloadOrganization": "HA Panel",
        "PayloadDisplayName": "HA Panel — odczyt UDID",
        "PayloadDescription": "Wysyła UDID tego iPada do instalatora na Twoim Macu. Nic nie zostaje zainstalowane.",
        "PayloadIdentifier": "pl.hapanel.udid",
        "PayloadUUID": str(uuid.uuid4()).upper(),
        "PayloadVersion": 1,
        "PayloadType": "Profile Service",
    }
    return plistlib.dumps(payload)


def manifest():
    bid, ver = app_info()
    return plistlib.dumps({"items": [{
        "assets": [{"kind": "software-package", "url": "https://%s:%d/HAPanel.ipa" % (IP, HTTPS_PORT)}],
        "metadata": {"bundle-identifier": bid, "bundle-version": ver, "kind": "software", "title": "HA Panel"},
    }]})


def read_udid():
    try:
        return open(UDID_FILE).read().strip()
    except OSError:
        return ""


PAGE = """<!doctype html><html lang="pl"><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1"><title>Instalator HA Panel</title>
<style>body{{font-family:-apple-system,Helvetica,sans-serif;background:#111;color:#eee;margin:0;padding:28px;max-width:720px}}
h1{{font-weight:600;font-size:28px}}.s{{background:#1d1d1f;border:1px solid #333;border-radius:14px;padding:18px 20px;margin:0 0 16px}}
.s h2{{font-size:19px;margin:0 0 6px}}.s p{{color:#aaa;margin:6px 0 12px;line-height:1.4}}
a.b{{display:inline-block;background:#0a84ff;color:#fff;text-decoration:none;padding:12px 20px;border-radius:10px;font-weight:600}}
code{{background:#000;padding:6px 10px;border-radius:6px;display:inline-block;word-break:break-all;font-size:15px;color:#7ee787}}</style></head><body>
<h1>Instalator HA Panel</h1>
<div class="s"><h2>1. Certyfikat</h2><p>Stuknij, potem <b>Instaluj</b>. Następnie: Ustawienia → Ogólne → To urządzenie → <b>Ustawienia zaufania certyfikatów</b> → włącz „HA Panel instalator”.</p>
<a class="b" href="/ca.crt">Pobierz certyfikat</a></div>
<div class="s"><h2>2. UDID iPada</h2><p>Stuknij i zainstaluj profil. iPad wyśle swój UDID do Maca i wróci na tę stronę.</p>
<a class="b" href="/udid.mobileconfig">Odczytaj UDID</a>{udid}</div>
<div class="s"><h2>3. Instalacja aplikacji</h2><p>Dopiero gdy iPad jest dodany do konta deweloperskiego i aplikacja podpisana od nowa.</p>
<a class="b" href="itms-services://?action=download-manifest&amp;url=https://{ip}:{https}/manifest.plist">Zainstaluj HA Panel</a></div>
<div class="s"><h2>Raport awarii</h2><p>Gdy aplikacja się zamyka: Ustawienia → Prywatność → Diagnostyka i użycie → Dane diagnostyki i użycia → najnowszy wpis <b>HAPanel-…</b>. Przytrzymaj tekst → Zaznacz wszystko → Kopiuj, potem wklej tutaj.</p>
<form method="post" action="/log"><textarea name="t" style="width:100%;height:160px;background:#000;color:#ddd;border:1px solid #333;border-radius:8px;font-size:12px"></textarea><br><br><button class="b" style="border:0;font-size:16px">Wyślij do Maca</button></form>{logok}</div>
</body></html>"""


class H(BaseHTTPRequestHandler):
    def send(self, code, body, ctype, extra=None):
        self.send_response(code)
        self.send_header("Content-Type", ctype)
        self.send_header("Content-Length", str(len(body)))
        self.send_header("Cache-Control", "no-store")
        for k, v in (extra or {}).items():
            self.send_header(k, v)
        self.end_headers()
        self.wfile.write(body)

    def do_GET(self):
        path = self.path.split("?")[0]
        if path in ("/", "/index.html"):
            u = read_udid()
            udid = ('<p style="margin-top:14px">Odczytany UDID:<br><code>%s</code></p>' % html.escape(u)) if u else ""
            logok = '<p style="color:#7ee787">Raport dotarł do Maca.</p>' if "log=ok" in self.path else ""
            self.send(200, PAGE.format(udid=udid, ip=IP, https=HTTPS_PORT, logok=logok).encode(), "text/html; charset=utf-8")
        elif path == "/ca.crt":
            self.send(200, open(os.path.join(CERTS, "ca.crt"), "rb").read(), "application/x-x509-ca-cert")
        elif path == "/udid.mobileconfig":
            self.send(200, udid_profile(), "application/x-apple-aspen-config")
        elif path == "/manifest.plist":
            self.send(200, manifest(), "text/xml")
        elif path == "/HAPanel.ipa" and os.path.exists(IPA):
            self.send(200, open(IPA, "rb").read(), "application/octet-stream")
        else:
            self.send(404, b"nie ma", "text/plain")

    def do_POST(self):
        if self.path.split("?")[0] == "/log":
            raw = self.rfile.read(int(self.headers.get("Content-Length", 0) or 0)).decode("utf-8", "replace")
            text = urllib.parse.parse_qs(raw).get("t", [""])[0]
            fn = os.path.join(HERE, "crash-%s.txt" % time.strftime("%H%M%S"))
            with open(fn, "w") as f:
                f.write(text)
            print("RAPORT zapisany: %s (%d znaków)" % (fn, len(text)), flush=True)
            return self.send(303, b"", "text/plain", {"Location": "/?log=ok"})
        if self.path.split("?")[0] != "/udid":
            return self.send(404, b"", "text/plain")
        body = self.rfile.read(int(self.headers.get("Content-Length", 0) or 0))
        # Odpowiedź to podpisany CMS z plistą w środku — sama plista jest tekstem, wystarczy ją wyciąć.
        m = re.search(rb"<\?xml.*?</plist>", body, re.S)
        info = plistlib.loads(m.group(0)) if m else {}
        udid = info.get("UDID", "")
        if udid:
            with open(UDID_FILE, "w") as f:
                f.write(udid + "\n")
            print("UDID: %s  (%s, iOS %s, %s)" % (udid, info.get("PRODUCT"), info.get("VERSION"),
                                                  info.get("DEVICE_NAME", "")), flush=True)
        self.send(301, b"", "text/plain", {"Location": "http://%s:%d/" % (IP, HTTP_PORT)})

    def log_message(self, fmt, *a):
        print("%s %s" % (self.client_address[0], fmt % a), flush=True)


class LoggingHTTPS(ThreadingHTTPServer):
    def handle_error(self, request, client_address):
        print("HTTPS błąd od %s: %s" % (client_address[0], sys.exc_info()[1]), flush=True)

    def get_request(self):
        try:
            return super().get_request()
        except ssl.SSLError as e:
            print("TLS odrzucony: %s" % e, flush=True)
            raise


def main():
    _, crt, key = ensure_certs()
    https = LoggingHTTPS(("0.0.0.0", HTTPS_PORT), H)
    ctx = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER)
    ctx.minimum_version = ssl.TLSVersion.TLSv1_2  # iOS 10 obsługuje TLS 1.2
    ctx.load_cert_chain(crt, key)
    https.socket = ctx.wrap_socket(https.socket, server_side=True)
    threading.Thread(target=https.serve_forever, daemon=True).start()
    print("Na iPadzie w Safari otwórz:  http://%s:%d" % (IP, HTTP_PORT), flush=True)
    ThreadingHTTPServer(("0.0.0.0", HTTP_PORT), H).serve_forever()


if __name__ == "__main__":
    main()
