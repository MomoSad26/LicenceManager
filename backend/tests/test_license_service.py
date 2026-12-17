from datetime import datetime, timezone
import uuid

import pytest
from cryptography.hazmat.primitives.asymmetric.ed25519 import Ed25519PrivateKey

from app.crypto import public_key_kid
from app.license_service import issue_license, validate_license_offline


@pytest.fixture
def setup_keys():
    private = Ed25519PrivateKey.generate()
    public = private.public_key()
    return private, public, public_key_kid(public)


def make_request():
    return {
        "format": "LM-REQUEST",
        "version": 1,
        "request_id": str(uuid.uuid4()),
        "product_id": "com.example.app",
        "platform": "android",
        "device_key_thumbprint": "a" * 64,
    }


def test_issue_and_validate_60_day_license(setup_keys):
    private, public, kid = setup_keys
    now = datetime(2026, 1, 1, tzinfo=timezone.utc)
    token, audit = issue_license(
        make_request(), customer_ref="TEST-1", plan="60d", issuer_id="https://licenses.test",
        private_key=private, public_key=public, now=now,
    )
    claims = validate_license_offline(
        token, public_keys={kid: public}, issuer_id="https://licenses.test",
        product_id="com.example.app", platform="android", local_device_thumbprint="a" * 64,
        now=datetime(2026, 2, 1, tzinfo=timezone.utc),
    )
    assert claims["plan"] == "60d"
    assert audit["expires_at"] == "2026-03-02T00:00:00+00:00"


def test_lifetime_has_no_expiration(setup_keys):
    private, public, kid = setup_keys
    token, _ = issue_license(
        make_request(), customer_ref="TEST-2", plan="lifetime", issuer_id="https://licenses.test",
        private_key=private, public_key=public,
    )
    claims = validate_license_offline(
        token, public_keys={kid: public}, issuer_id="https://licenses.test",
        product_id="com.example.app", platform="android", local_device_thumbprint="a" * 64,
    )
    assert claims["plan"] == "lifetime"
    assert "exp" not in claims


def test_wrong_device_is_rejected(setup_keys):
    private, public, kid = setup_keys
    token, _ = issue_license(
        make_request(), customer_ref="TEST-3", plan="60d", issuer_id="https://licenses.test",
        private_key=private, public_key=public,
    )
    with pytest.raises(ValueError, match="otra instalación"):
        validate_license_offline(
            token, public_keys={kid: public}, issuer_id="https://licenses.test",
            product_id="com.example.app", platform="android", local_device_thumbprint="b" * 64,
        )


def test_wrong_product_is_rejected(setup_keys):
    private, public, kid = setup_keys
    token, _ = issue_license(
        make_request(), customer_ref="TEST-4", plan="60d", issuer_id="https://licenses.test",
        private_key=private, public_key=public,
    )
    with pytest.raises(ValueError, match="otro producto"):
        validate_license_offline(
            token, public_keys={kid: public}, issuer_id="https://licenses.test",
            product_id="com.example.other", platform="android", local_device_thumbprint="a" * 64,
        )


def test_expired_license_is_rejected(setup_keys):
    private, public, kid = setup_keys
    now = datetime(2026, 1, 1, tzinfo=timezone.utc)
    token, _ = issue_license(
        make_request(), customer_ref="TEST-5", plan="60d", issuer_id="https://licenses.test",
        private_key=private, public_key=public, now=now,
    )
    with pytest.raises(ValueError, match="vencido"):
        validate_license_offline(
            token, public_keys={kid: public}, issuer_id="https://licenses.test",
            product_id="com.example.app", platform="android", local_device_thumbprint="a" * 64,
            now=datetime(2026, 5, 1, tzinfo=timezone.utc),
        )


def test_tampered_jws_is_rejected(setup_keys):
    from cryptography.exceptions import InvalidSignature
    private, public, kid = setup_keys
    token, _ = issue_license(
        make_request(), customer_ref="TEST-6", plan="60d", issuer_id="https://licenses.test",
        private_key=private, public_key=public,
    )
    parts = token.split(".")
    parts[1] = parts[1][:-1] + ("A" if parts[1][-1] != "A" else "B")
    with pytest.raises((InvalidSignature, ValueError)):
        validate_license_offline(
            ".".join(parts), public_keys={kid: public}, issuer_id="https://licenses.test",
            product_id="com.example.app", platform="android", local_device_thumbprint="a" * 64,
        )
