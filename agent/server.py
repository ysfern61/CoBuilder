"""
server.py — Swift Mobil Uygulama için FastAPI Backend

Endpoint'ler (fastapi-backend-api-tasarimi.md ile birebir uyumlu):
  POST /api/v1/documents/generate         - belge üretim isteği başlatır
  GET  /api/v1/documents/status/{job_id}  - işlemin durumunu sorgular
  GET  /api/v1/documents/download/{job_id}- üretilen dosyayı indirir
  GET  /api/v1/documents/types            - desteklenen belge tiplerini listeler

Çalıştırmak için:
    uvicorn server:app --reload --host 0.0.0.0 --port 8000
"""

import uuid
import threading
from enum import Enum
from typing import Optional

from fastapi import FastAPI, HTTPException
from fastapi.responses import FileResponse
from pydantic import BaseModel

from agent import generate_document, DocumentGenerationError, KURALLAR
from render import render_document  # PDF/DOCX/XLSX render fonksiyonu

app = FastAPI(title="Belge Üretim Asistanı API")


# ------------------------------------------------------------------
# Modeller
# ------------------------------------------------------------------

class OutputFormat(str, Enum):
    pdf = "pdf"
    docx = "docx"
    xlsx = "xlsx"


class GenerateRequest(BaseModel):
    prompt: str
    output_format: OutputFormat
    user_id: str


class JobStatus(str, Enum):
    processing = "processing"
    done = "done"
    error = "error"


# ------------------------------------------------------------------
# Basit in-memory job store
# (Üretimde Redis/SQLite'a taşınması önerilir — bkz. fastapi-backend-api-tasarimi.md §5)
# ------------------------------------------------------------------

jobs: dict[str, dict] = {}


def _process_job(job_id: str, prompt: str, user_id: str, output_format: str) -> None:
    jobs[job_id]["stage"] = "intent_detection"
    try:
        jobs[job_id]["stage"] = "rag_retrieval"
        jobs[job_id]["stage"] = "llm_generation"
        output_json = generate_document(prompt=prompt, user_id=user_id)

        jobs[job_id]["stage"] = "rendering"
        file_path = render_document(output_json, output_format, job_id)

        jobs[job_id].update({
            "status": JobStatus.done,
            "stage": "done",
            "file_path": file_path,
            "belge_tipi": output_json.get("belge_tipi"),
        })
    except DocumentGenerationError as e:
        jobs[job_id].update({
            "status": JobStatus.error,
            "error_code": e.error_code,
            "message": e.message,
        })
    except Exception as e:
        jobs[job_id].update({
            "status": JobStatus.error,
            "error_code": "RENDER_FAILED",
            "message": str(e),
        })


# ------------------------------------------------------------------
# Endpoint'ler
# ------------------------------------------------------------------

@app.post("/api/v1/documents/generate")
def generate(req: GenerateRequest):
    job_id = f"job_{uuid.uuid4().hex[:8]}"
    jobs[job_id] = {
        "status": JobStatus.processing,
        "stage": "intent_detection",
        "output_format": req.output_format,
    }

    thread = threading.Thread(
        target=_process_job,
        args=(job_id, req.prompt, req.user_id, req.output_format.value),
        daemon=True,
    )
    thread.start()

    return {"job_id": job_id, "status": "processing"}


@app.get("/api/v1/documents/status/{job_id}")
def get_status(job_id: str):
    job = jobs.get(job_id)
    if job is None:
        raise HTTPException(status_code=404, detail="job_id bulunamadı")

    if job["status"] == JobStatus.done:
        return {
            "job_id": job_id,
            "status": "done",
            "file_url": f"/api/v1/documents/download/{job_id}",
            "belge_tipi": job.get("belge_tipi"),
            "output_format": job.get("output_format"),
        }
    elif job["status"] == JobStatus.error:
        return {
            "job_id": job_id,
            "status": "error",
            "error_code": job.get("error_code"),
            "message": job.get("message"),
        }
    else:
        return {"job_id": job_id, "status": "processing", "stage": job.get("stage")}


@app.get("/api/v1/documents/download/{job_id}")
def download(job_id: str):
    job = jobs.get(job_id)
    if job is None or job.get("status") != JobStatus.done:
        raise HTTPException(status_code=404, detail="Dosya hazır değil veya bulunamadı")

    file_path = job["file_path"]
    filename = f"{job.get('belge_tipi', 'belge')}.{job['output_format'].value}"
    return FileResponse(path=file_path, filename=filename)


@app.get("/api/v1/documents/types")
def list_types():
    return {
        "types": [
            {"id": tip, "label": tip.replace("_", " ").title()}
            for tip in KURALLAR.keys()
        ]
    }


@app.get("/health")
def health():
    return {"status": "ok"}