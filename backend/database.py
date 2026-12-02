import json
import os
import time

import boto3
import psycopg
from sqlalchemy import create_engine
from sqlalchemy.orm import DeclarativeBase, sessionmaker

_cache = {"value": None, "expires": 0.0}


def _db_secret() -> dict:
    """Read username/password from Secrets Manager (cached 5 min, so rotation is picked up)."""
    if time.time() >= _cache["expires"]:
        client = boto3.client("secretsmanager", region_name=os.environ["AWS_REGION"])
        raw = client.get_secret_value(SecretId=os.environ["DB_SECRET_ARN"])["SecretString"]
        _cache.update(value=json.loads(raw), expires=time.time() + 300)
    return _cache["value"]


def _connect():
    secret = _db_secret()
    return psycopg.connect(
        host=os.environ["DB_HOST"],
        port=int(os.getenv("DB_PORT", "5432")),
        dbname=os.getenv("DB_NAME", "formdb"),
        user=secret["username"],
        password=secret["password"],
        sslmode="verify-full",  # encrypted AND server identity verified
        sslrootcert="/etc/ssl/rds/global-bundle.pem",
        connect_timeout=5,
    )


if os.getenv("DATABASE_URL"):  # local laptop testing only
    engine = create_engine(os.environ["DATABASE_URL"], pool_pre_ping=True)
else:  # on AWS
    engine = create_engine("postgresql+psycopg://", creator=_connect,
                           pool_pre_ping=True, pool_recycle=1800)

SessionLocal = sessionmaker(bind=engine, autoflush=False)


class Base(DeclarativeBase):
    pass


def get_db():
    db = SessionLocal()
    try:
        yield db
    finally:
        db.close()
