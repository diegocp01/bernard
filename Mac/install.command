#!/bin/zsh
# Installs only the server. Run as your regular macOS user.
set -eu
umask 077
cd "${0:A:h}/../Backend"
root="$HOME/Library/Application Support/Bernard"
agents="$HOME/Library/LaunchAgents"
label=com.bernard.personal-server
plist="$agents/$label.plist"
if [[ ${1:-} == --stage-only ]]; then
    root=${2:?Provide an empty staging directory}
    plist="$root/$label.plist"
else
    [[ $# -eq 0 ]] || { echo 'Usage: ./Mac/install.command'; exit 1; }
    mkdir -p "$agents"
fi
mkdir -p "$root"
chmod 700 "$root"
for file in server.py openai_requests.py .env.example pyproject.toml uv.lock; do
    install -m 600 "$file" "$root/$file"
done
cd "$root"

# Use a private verified uv binary so installation also works without Homebrew, Git or Xcode.
if [[ ! -x ./uv ]]; then
    case "$(uname -m)" in
        arm64) arch=aarch64; sum=d905e1a64548255c3ed1235fc933e5f7d0d5b7351d2b458c715d47577fe1412c ;;
        x86_64) arch=x86_64; sum=ed4e96c5b2c69dc1d3f0866ad5e3b659eeb6bd3e0f2dcf60b7c7d8fa39e77e72 ;;
        *) echo 'Unsupported Mac'; exit 1 ;;
    esac
    name="uv-$arch-apple-darwin"
    curl --proto '=https' --proto-redir '=https' -fsSL --retry 2 "https://github.com/astral-sh/uv/releases/download/0.13.12/$name.tar.gz" -o uv.tar.gz
    echo "$sum  uv.tar.gz" | shasum -a 256 -c -
    tar -xzf uv.tar.gz --strip-components 1 "$name/uv"
fi
export UV_CACHE_DIR="$root/.uv-cache"
./uv sync --locked --no-dev --managed-python --python 3.13 --no-build
if [[ ! -e .env ]]; then
    sed "s/GENERATE_ON_START/$(openssl rand -hex 32)/" .env.example > .env
fi
chmod 600 .env
./.venv/bin/python - "$label" "$plist" <<'PY'
from pathlib import Path
import plistlib, sys
root = Path.cwd()
job = {
    "Label": sys.argv[1], "WorkingDirectory": str(root),
    "ProgramArguments": [str(root / ".venv/bin/python"), "server.py"],
    "RunAtLoad": True, "KeepAlive": True, "ThrottleInterval": 15,
}
with open(sys.argv[2], "wb") as target:
    plistlib.dump(job, target)
PY
plutil -lint "$plist"
if [[ ${1:-} == --stage-only ]]; then exit 0; fi
launchctl bootout "gui/$UID/$label" 2>/dev/null || true
launchctl bootstrap "gui/$UID" "$plist"
./.venv/bin/python - <<'PY'
import sys, time, httpx
from dotenv import dotenv_values
env = dotenv_values(".env", interpolate=False)
if env.get("BERNARD_TLS_CERT"):
    print("Custom TLS enabled. Verify the HTTPS endpoint in Bernard settings.")
else:
    for _ in range(25):
        try:
            usage = httpx.get("http://127.0.0.1:" + env["BERNARD_PORT"] + "/usage",
                headers={"Authorization":"Bearer " + env["BERNARD_TOKEN"]}, trust_env=False, timeout=2)
            if usage.status_code == 200:
                print("Bernard is running in " + ("mock" if usage.json()["mock"] else "live") + " mode.")
                break
        except httpx.HTTPError:
            pass
        time.sleep(0.4)
    else:
        sys.exit("Server did not respond. Check the port and .env, then retry.")
PY
echo "Server settings are in $root/.env"
echo "Next, follow Mac/README.md to set up private HTTPS and pair your iPhone."
