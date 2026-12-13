"""Bernard's single-user gateway. Only aggregate counters go to disk."""

import asyncio
import math
import os
import secrets
import sqlite3
import time
from collections import deque
from contextlib import asynccontextmanager, closing
from dataclasses import dataclass, field
from datetime import UTC, datetime
from pathlib import Path

import httpx
import uvicorn
from dotenv import load_dotenv
from fastapi import FastAPI, HTTPException, Request
from fastapi.exceptions import RequestValidationError
from fastapi.responses import JSONResponse

from openai_requests import Ask, Realtime, estimate, parse_response


@dataclass(frozen=True)
class Config:
    token: str = field(repr=False)
    key: str = field(repr=False, default="")
    mock: bool = True
    limit: float = 5
    voice_reserve: float = 1
    rpm: int = 30
    database: Path = Path("usage.sqlite3")

    def __post_init__(self):
        if (
            len(self.token) < 32
            or not self.token.isascii()
            or self.token.startswith("sk-")
            or not self.token.isprintable()
            or " " in self.token
            or self.token == self.key
        ):
            raise ValueError(
                "Use a random Bernard token with at least 32 ASCII characters."
            )
        if not self.mock and not self.key:
            raise ValueError("Set OPENAI_API_KEY before enabling live mode.")
        if self.rpm < 1 or not all(
            math.isfinite(n) and n > 0 for n in (self.limit, self.voice_reserve)
        ):
            raise ValueError("Limits must be finite and positive.")


def today():
    return datetime.now(UTC).date().isoformat()


class Budget:
    def __init__(self, config):
        self.config = config
        with closing(self.connect()) as db:
            db.execute(
                "CREATE TABLE IF NOT EXISTS usage(day TEXT PRIMARY KEY, requests INTEGER, usd REAL)"
            )

    def connect(self):
        return sqlite3.connect(self.config.database, timeout=1)

    def reserve(self, amount):
        day = today()
        with closing(self.connect()) as db, db:
            db.execute("INSERT OR IGNORE INTO usage VALUES(?, 0, 0)", (day,))
            result = db.execute(
                "UPDATE usage SET requests=requests+1, usd=usd+? WHERE day=? AND usd+?<=?",
                (amount, day, amount, self.config.limit),
            )
            if not result.rowcount:
                raise HTTPException(
                    429, "Daily estimated budget reached. Try again after midnight UTC."
                )
        return day

    def adjust(self, day, change):
        with closing(self.connect()) as db, db:
            db.execute("UPDATE usage SET usd=max(0, usd+?) WHERE day=?", (change, day))

    def summary(self):
        with closing(self.connect()) as db:
            row = db.execute(
                "SELECT requests, usd FROM usage WHERE day=?", (today(),)
            ).fetchone()
        count, usd = row or (0, 0)
        return {
            "requests": count,
            "estimatedUSD": round(usd, 6),
            "limitUSD": self.config.limit,
            "mock": self.config.mock,
        }


def create_app(config: Config, transport=None):
    budget = Budget(config)
    times = deque()

    @asynccontextmanager
    async def lifespan(app):
        async with httpx.AsyncClient(
            base_url="https://api.openai.com/v1/",
            headers={"Authorization": "Bearer " + config.key},
            transport=transport,
            timeout=httpx.Timeout(45, connect=5),
            trust_env=False,
        ) as client:
            app.state.client = client
            yield

    app = FastAPI(lifespan=lifespan, openapi_url=None)

    @app.exception_handler(RequestValidationError)
    async def invalid_request(request, exc):
        # FastAPI's default error response can echo submitted values.
        return JSONResponse(
            {"detail": "Invalid or missing Bernard input."}, status_code=422
        )

    @app.middleware("http")
    async def protect(request: Request, call_next):
        def error(status, detail):
            return JSONResponse(
                {"detail": detail},
                status_code=status,
                headers={"Cache-Control": "no-store"},
            )

        auth = request.headers.get("authorization", "").encode()
        if not secrets.compare_digest(auth, ("Bearer " + config.token).encode()):
            return error(401, "Check the Bernard token in Settings.")
        now = time.monotonic()
        while times and times[0] <= now - 60:
            times.popleft()
        if len(times) >= config.rpm:
            return error(429, "Too many requests. Wait a minute.")
        times.append(now)
        if request.method == "POST":
            size = request.headers.get("content-length", "")
            if not size.isdecimal() or "transfer-encoding" in request.headers:
                return error(411, "A fixed Content-Length is required.")
            if len(size) > 8 or int(size) > 7 * 1024 * 1024:
                return error(413, "Request too large.")
            if (
                request.headers.get("content-type", "").split(";")[0]
                != "application/json"
            ):
                return error(415, "Use JSON.")
        try:
            async with asyncio.timeout(60):
                response = await call_next(request)
        except TimeoutError:
            return error(504, "Request timed out.")
        except Exception:  # noqa: BLE001
            # Do not let ASGI exception logging dump request or upstream content.
            return error(500, "Bernard could not process this request.")
        response.headers["Cache-Control"] = "no-store"
        return response

    async def post(endpoint, payload, reserve):
        day = budget.reserve(reserve)
        try:
            async with asyncio.timeout(48):
                upstream = await app.state.client.post(endpoint, json=payload)
            upstream.raise_for_status()
            data = upstream.json()
            if endpoint == "responses":
                answer, actual = parse_response(payload, data)
                budget.adjust(day, actual - reserve)
                return {"answer": answer}
            if not data["value"].startswith("ek_") or not isinstance(
                data["expires_at"], int
            ):
                raise ValueError("Invalid client secret")
            return {"value": data["value"], "expires_at": data["expires_at"]}
        except httpx.HTTPStatusError as exc:
            status = exc.response.status_code
            if 400 <= status < 500:
                budget.adjust(day, -reserve)
            if status in (401, 403):
                raise HTTPException(
                    502, "Check the server's OpenAI key and model access."
                ) from None
            if status == 429:
                raise HTTPException(
                    429, "OpenAI rate or billing limit reached."
                ) from None
            raise HTTPException(
                502, "OpenAI rejected the request. Check the model and input."
            ) from None
        except (TimeoutError, httpx.TimeoutException):
            raise HTTPException(504, "OpenAI timed out.") from None
        except (httpx.RequestError, ValueError, KeyError, TypeError, AttributeError):
            raise HTTPException(
                502, "No complete answer was available. Try a shorter request."
            ) from None

    @app.get("/usage")
    async def usage():
        return budget.summary()

    @app.post("/ask")
    async def ask(task: Ask):
        if config.mock:
            budget.reserve(0)
            example = {
                "proofread": "I'll see you tomorrow.",
                "translate": "Hasta mañana."
                if task.language == "Spanish"
                else "See you tomorrow.",
                "reply": "Sounds good. What time works for you?",
                "factCheck": "No web search was performed.",
            }.get(
                task.action,
                f"Received {task.action}" + (" with a screen." if task.image else "."),
            )
            return {"answer": "[Mock] " + example}
        body = task.payload()
        return await post("responses", body, estimate(body))

    @app.post("/realtime")
    async def realtime(task: Realtime):
        if config.mock:
            raise HTTPException(503, "Realtime needs a live Bernard backend.")
        return await post(
            "realtime/client_secrets", task.payload(), config.voice_reserve
        )

    return app


def main():
    os.umask(0o077)
    env = Path(".env")
    if not env.exists():
        with env.open("x") as file:
            file.write(
                Path(".env.example")
                .read_text()
                .replace("GENERATE_ON_START", secrets.token_urlsafe(32))
            )
        print("Created Backend/.env. Pair using its BERNARD_TOKEN.", flush=True)
    env.chmod(0o600)
    load_dotenv(env, interpolate=False)
    mode = os.environ["BERNARD_MODE"]
    if mode not in ("mock", "live"):
        raise SystemExit("BERNARD_MODE must be mock or live.")
    config = Config(
        token=os.environ["BERNARD_TOKEN"],
        key=os.getenv("OPENAI_API_KEY", "").strip() if mode == "live" else "",
        mock=mode == "mock",
        rpm=int(os.environ["BERNARD_RPM"]),
        limit=float(os.environ["BERNARD_DAILY_USD"]),
        voice_reserve=float(os.environ["BERNARD_VOICE_USD"]),
    )
    host = os.environ["BERNARD_HOST"]
    cert = os.getenv("BERNARD_TLS_CERT") or None
    key = os.getenv("BERNARD_TLS_KEY") or None
    if bool(cert) != bool(key) or (not cert and host not in ("127.0.0.1", "::1")):
        raise SystemExit("Set both TLS paths for non-loopback hosting.")
    print(f"Bernard mode is {mode}.", flush=True)
    uvicorn.run(
        create_app(config),
        host=host,
        port=int(os.environ["BERNARD_PORT"]),
        ssl_certfile=cert,
        ssl_keyfile=key,
        access_log=False,
        proxy_headers=False,
        limit_concurrency=20,
    )


if __name__ == "__main__":
    main()
