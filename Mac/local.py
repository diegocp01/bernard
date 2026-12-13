"""Temporary HTTPS server for a single trusted Wi-Fi network on macOS."""

import base64
import hashlib
import ipaddress
import os
import ssl
import subprocess
import sys
import tempfile
from pathlib import Path

from dotenv import dotenv_values

ROOT = Path(__file__).resolve().parents[1] / "Backend"
STATE = ROOT / ".local-tls"


def local_address():
    address = subprocess.check_output(
        ["ipconfig", "getifaddr", "en0"], text=True
    ).strip()
    ip = ipaddress.ip_address(address)
    if not any(
        ip in ipaddress.ip_network(net)
        for net in ("10.0.0.0/8", "172.16.0.0/12", "192.168.0.0/16")
    ):
        raise SystemExit("Connect the Mac to a private Wi-Fi network first.")
    return str(ip)


def certificate(ip):
    STATE.mkdir(mode=0o700, exist_ok=True)
    cert = STATE / (ip + ".pem")
    key = STATE / (ip + ".key")
    if (
        cert.exists()
        and key.exists()
        and subprocess.run(
            ["openssl", "x509", "-checkend", "3600", "-noout", "-in", cert],
            check=False,
            stdout=subprocess.DEVNULL,
        ).returncode
        == 0
    ):
        return cert, key
    with tempfile.TemporaryDirectory(dir=STATE) as tmp:
        config = Path(tmp) / "tls.cnf"
        config.write_text(f"""[req]
distinguished_name = dn
prompt = no
x509_extensions = server
[dn]
CN = {ip}
[server]
subjectAltName = IP:{ip}
basicConstraints = critical,CA:FALSE
keyUsage = critical,digitalSignature,keyEncipherment
extendedKeyUsage = serverAuth
""")
        subprocess.run(
            [
                "openssl",
                "req",
                "-x509",
                "-newkey",
                "rsa:3072",
                "-nodes",
                "-sha256",
                "-days",
                "90",
                "-config",
                config,
                "-keyout",
                key,
                "-out",
                cert,
            ],
            check=True,
            stderr=subprocess.DEVNULL,
        )
    return cert, key


def pairing_code(ip, port, cert, token):
    der = ssl.PEM_cert_to_DER_cert(cert.read_text())
    pin = base64.b64encode(hashlib.sha256(der).digest()).decode("ascii")
    return f"bernard1|{ip}|{port}|{pin}|{token}"


def main():
    os.umask(0o077)
    os.chdir(ROOT)
    if len(sys.argv) != 2 or sys.argv[1] not in ("serve", "pair"):
        raise SystemExit("Choose serve or pair.")
    ip = local_address()
    port = 8000
    if sys.argv[1] == "pair":
        cert = STATE / (ip + ".pem")
        token = dotenv_values(".env", interpolate=False).get("BERNARD_TOKEN")
        if not token or token.startswith("sk-") or not cert.exists():
            raise SystemExit("Start the local server first.")
        code = pairing_code(ip, port, cert, token)
        subprocess.run(["pbcopy"], input=code, text=True, check=True)
        print("Pairing code copied. Paste into Bernard’s pairing field on your iPhone.")
        print("Overwrite your clipboard after pairing.")
        return
    cert, key = certificate(ip)
    for name in ("BERNARD_TOKEN", "OPENAI_API_KEY", "BERNARD_MODE"):
        os.environ.pop(name, None)
    os.environ.update(
        BERNARD_HOST=ip,
        BERNARD_PORT=str(port),
        BERNARD_TLS_CERT=str(cert),
        BERNARD_TLS_KEY=str(key),
    )
    print(f"Bernard Wi-Fi server at https://{ip}:{port}", flush=True)
    os.execv(sys.executable, [sys.executable, "server.py"])


if __name__ == "__main__":
    main()
