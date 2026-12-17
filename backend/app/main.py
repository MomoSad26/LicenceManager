from __future__ import annotations

import hmac
import secrets
from pathlib import Path

from argon2 import PasswordHasher
from argon2.exceptions import VerifyMismatchError, VerificationError
from cryptography.hazmat.primitives.asymmetric.ed25519 import Ed25519PublicKey
from fastapi import FastAPI, File, Form, HTTPException, Request, UploadFile
from fastapi.responses import HTMLResponse, RedirectResponse, StreamingResponse
from fastapi.staticfiles import StaticFiles
from fastapi.templating import Jinja2Templates
from starlette.middleware.sessions import SessionMiddleware

from .audit import init_db, list_licenses, record_issue
from .config import settings
from .crypto import load_private_key, load_public_key, public_key_kid
from .license_service import PLANS, issue_license, parse_activation_request

if settings.app_env == "production":
    raise RuntimeError(
        "Este starter es un MVP de desarrollo. No habilitar producción hasta completar MFA, "
        "rate limiting, gestión de secretos y revisión de seguridad descritos en docs/security.md."
    )
    if len(settings.session_secret) < 32:
        raise RuntimeError("En producción SESSION_SECRET debe tener al menos 32 caracteres aleatorios")
    if not settings.admin_password_hash.startswith("$argon2id$"):
        raise RuntimeError("En producción ADMIN_PASSWORD_HASH debe ser un hash Argon2id")
    if not settings.private_key_password:
        raise RuntimeError("En producción la clave privada debe estar cifrada y tener contraseña")
    if not settings.session_https_only:
        raise RuntimeError("En producción SESSION_HTTPS_ONLY debe ser true")

app = FastAPI(title="License Manager", docs_url=None if settings.app_env == "production" else "/docs")
app.add_middleware(
    SessionMiddleware,
    secret_key=settings.session_secret or "DEVELOPMENT_ONLY_CHANGE_ME_32_BYTES_MINIMUM",
    https_only=settings.session_https_only,
    same_site="strict",
    session_cookie="lm_session",
    max_age=60 * 60 * 8,
)
templates = Jinja2Templates(directory=str(Path(__file__).parent / "templates"))
password_hasher = PasswordHasher()

if settings.database_path.parent:
    init_db(settings.database_path)


def is_authenticated(request: Request) -> bool:
    return request.session.get("admin") == settings.admin_username


def require_admin(request: Request) -> None:
    if not is_authenticated(request):
        raise HTTPException(status_code=303, headers={"Location": "/login"})


def csrf_token(request: Request) -> str:
    token = request.session.get("csrf")
    if not token:
        token = secrets.token_urlsafe(32)
        request.session["csrf"] = token
    return token


def check_csrf(request: Request, supplied: str) -> None:
    stored = request.session.get("csrf", "")
    if not stored or not hmac.compare_digest(stored, supplied):
        raise HTTPException(status_code=403, detail="Token CSRF inválido")


@app.get("/health")
def health() -> dict[str, str]:
    return {"status": "ok", "service": "license-manager"}


@app.get("/login", response_class=HTMLResponse)
def login_page(request: Request):
    return templates.TemplateResponse("login.html", {"request": request, "csrf": csrf_token(request), "error": None})


@app.post("/login", response_class=HTMLResponse)
async def login(request: Request, username: str = Form(...), password: str = Form(...), csrf: str = Form(...)):
    check_csrf(request, csrf)
    ok = username == settings.admin_username and bool(settings.admin_password_hash)
    if ok:
        try:
            password_hasher.verify(settings.admin_password_hash, password)
        except (VerifyMismatchError, VerificationError):
            ok = False
    if not ok:
        return templates.TemplateResponse(
            "login.html", {"request": request, "csrf": csrf_token(request), "error": "Credenciales incorrectas"},
            status_code=401,
        )
    request.session.clear()
    request.session["admin"] = settings.admin_username
    request.session["csrf"] = secrets.token_urlsafe(32)
    return RedirectResponse("/", status_code=303)


@app.post("/logout")
async def logout(request: Request, csrf: str = Form(...)):
    check_csrf(request, csrf)
    request.session.clear()
    return RedirectResponse("/login", status_code=303)


@app.get("/", response_class=HTMLResponse)
def dashboard(request: Request):
    require_admin(request)
    return templates.TemplateResponse("dashboard.html", {
        "request": request, "csrf": csrf_token(request),
        "licenses": list_licenses(settings.database_path),
    })


@app.get("/issue", response_class=HTMLResponse)
def issue_page(request: Request):
    require_admin(request)
    return templates.TemplateResponse("issue.html", {
        "request": request, "csrf": csrf_token(request), "plans": PLANS,
        "products": sorted(settings.allowed_product_ids), "error": None,
    })


@app.post("/issue")
async def issue(
    request: Request,
    csrf: str = Form(...),
    customer_ref: str = Form(...),
    plan: str = Form(...),
    activation_request: UploadFile = File(...),
):
    require_admin(request)
    check_csrf(request, csrf)
    if not customer_ref.strip() or len(customer_ref) > 120:
        raise HTTPException(status_code=400, detail="Referencia de cliente inválida")
    if plan not in PLANS:
        raise HTTPException(status_code=400, detail="Plan no válido")
    try:
        # Read at most the allowed limit plus one byte to avoid loading oversized uploads in memory.
        request_data = parse_activation_request(await activation_request.read(16_385))
        if request_data["product_id"] not in settings.allowed_product_ids:
            raise ValueError("El producto no está autorizado en ALLOWED_PRODUCT_IDS")
        private_key = load_private_key(settings.private_key_path, settings.private_key_password)
        public_key = load_public_key(settings.public_key_path)
        kid = public_key_kid(public_key)
        token, audit = issue_license(
            request_data,
            customer_ref=customer_ref,
            plan=plan,
            issuer_id=settings.issuer_id,
            private_key=private_key,
            public_key=public_key,
        )
        record_issue(settings.database_path, audit, request_data["request_id"])
    except (ValueError, OSError, TypeError) as exc:
        raise HTTPException(status_code=400, detail=str(exc)) from exc
    headers = {"Content-Disposition": f'attachment; filename="{audit["license_id"]}.lic' }
    return StreamingResponse(iter([token.encode("ascii")]), media_type="application/jose", headers=headers)
