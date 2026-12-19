import logging
import os
from collections.abc import Iterator
from contextlib import contextmanager

import pymysql
from fastapi import FastAPI, HTTPException
from pydantic import BaseModel, Field

logger = logging.getLogger(__name__)

app = FastAPI()


class RecordInput(BaseModel):
    value: str = Field(min_length=1, max_length=200)


class Record(RecordInput):
    id: int


@contextmanager
def database_cursor() -> Iterator[pymysql.cursors.Cursor]:
    try:
        with pymysql.connect(
            host=os.getenv("DB_HOST", "db"),
            port=int(os.getenv("DB_PORT", "3306")),
            user=os.environ["DB_USER"],
            password=os.environ["DB_PASSWORD"],
            database=os.environ["DB_NAME"],
            charset="utf8mb4",
            autocommit=True,
            connect_timeout=2,
            read_timeout=2,
            write_timeout=2,
            ssl_ca=os.getenv("DB_SSL_CA") or None,
            ssl_verify_cert=bool(os.getenv("DB_SSL_CA")),
            ssl_verify_identity=bool(os.getenv("DB_SSL_CA")),
        ) as connection, connection.cursor() as cursor:
            yield cursor
    except (pymysql.MySQLError, KeyError, ValueError) as error:
        # Log the error class and numeric DB code without logging credentials or payloads.
        code = error.args[0] if error.args and isinstance(error.args[0], int) else "-"
        logger.warning("Database operation failed (%s, code=%s)", type(error).__name__, code)
        raise HTTPException(status_code=503, detail="database unavailable") from error


@app.get("/health")
def health():
    return {"status": "ok"}


@app.get("/ready")
def ready():
    with database_cursor() as cursor:
        cursor.execute("SELECT id, record_value FROM records LIMIT 1")
    return {"status": "ready"}


@app.get("/version")
def version():
    return {"version": os.getenv("APP_VERSION", "dev")}


@app.post("/records", response_model=Record, status_code=201)
def create_record(record: RecordInput):
    with database_cursor() as cursor:
        cursor.execute("INSERT INTO records (record_value) VALUES (%s)", (record.value,))
        return Record(id=cursor.lastrowid, value=record.value)


@app.get("/records/{record_id}", response_model=Record)
def get_record(record_id: int):
    with database_cursor() as cursor:
        cursor.execute("SELECT id, record_value FROM records WHERE id = %s", (record_id,))
        row = cursor.fetchone()
    if row is None:
        raise HTTPException(status_code=404, detail="record not found")
    return Record(id=row[0], value=row[1])

