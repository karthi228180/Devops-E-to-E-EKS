from contextlib import asynccontextmanager

from fastapi import APIRouter, Depends, FastAPI, HTTPException
from pydantic import BaseModel, Field
from sqlalchemy import text
from sqlalchemy.orm import Session

import models
from database import Base, engine, get_db


@asynccontextmanager
async def lifespan(_: FastAPI):
    Base.metadata.create_all(bind=engine)  # fine for a lab; use Alembic later
    yield


app = FastAPI(lifespan=lifespan)
api = APIRouter(prefix="/api")  # the ALB sends /api/* here and does NOT strip it


class SubmissionIn(BaseModel):
    name: str = Field(min_length=1, max_length=100)
    email: str = Field(max_length=254, pattern=r"^[^@\s]+@[^@\s]+\.[^@\s]+$")
    message: str = Field(min_length=1, max_length=2000)


@app.get("/health")  # liveness + ALB health check (no database call)
def health():
    return {"status": "ok"}


@app.get("/ready")  # readiness: can this pod reach the database?
def ready(db: Session = Depends(get_db)):
    try:
        db.execute(text("SELECT 1"))
    except Exception:
        raise HTTPException(status_code=503, detail="database unavailable")
    return {"status": "ready"}


@api.post("/submissions", status_code=201)
def create_submission(item: SubmissionIn, db: Session = Depends(get_db)):
    row = models.Submission(**item.model_dump())
    db.add(row)
    db.commit()
    db.refresh(row)
    return {"id": row.id}


app.include_router(api)
