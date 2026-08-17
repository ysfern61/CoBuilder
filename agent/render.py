"""
render.py — JSON çıktısını PDF / DOCX / XLSX dosyasına dönüştürür.

Bu ilk sürüm, belge tipine özel tasarlanmış şablonlar yerine JSON'u
genel (generic) bir anahtar-değer görünümünde render eder. Belge tipi
bazlı özel şablonlar (fatura görünümü, sözleşme sayfa düzeni vb.)
sonraki aşamada template/ klasörü altına eklenip buraya bağlanabilir.
"""

import os
import json
from typing import Any

OUTPUT_DIR = "./generated_docs"
os.makedirs(OUTPUT_DIR, exist_ok=True)


def render_document(data: dict, output_format: str, job_id: str) -> str:
    if output_format == "pdf":
        return _render_pdf(data, job_id)
    elif output_format == "docx":
        return _render_docx(data, job_id)
    elif output_format == "xlsx":
        return _render_xlsx(data, job_id)
    else:
        raise ValueError(f"Desteklenmeyen format: {output_format}")


def _flatten(data: Any, prefix: str = "") -> list[tuple[str, str]]:
    """İç içe JSON'u (nested dict/list) düz anahtar-değer satırlarına çevirir."""
    satirlar = []
    if isinstance(data, dict):
        for k, v in data.items():
            yeni_prefix = f"{prefix}.{k}" if prefix else k
            satirlar.extend(_flatten(v, yeni_prefix))
    elif isinstance(data, list):
        for i, v in enumerate(data):
            satirlar.extend(_flatten(v, f"{prefix}[{i}]"))
    else:
        satirlar.append((prefix, str(data)))
    return satirlar


def _render_pdf(data: dict, job_id: str) -> str:
    from weasyprint import HTML

    satirlar = _flatten(data)
    rows_html = "".join(
        f"<tr><td class='key'>{k}</td><td class='val'>{v}</td></tr>" for k, v in satirlar
    )
    html_content = f"""
    <html>
    <head>
        <meta charset="utf-8">
        <style>
            body {{ font-family: 'DejaVu Sans', sans-serif; padding: 30px; }}
            h1 {{ font-size: 18px; border-bottom: 2px solid #333; padding-bottom: 8px; }}
            table {{ width: 100%; border-collapse: collapse; margin-top: 16px; }}
            td {{ padding: 6px 8px; border-bottom: 1px solid #ddd; font-size: 12px; }}
            .key {{ font-weight: bold; width: 35%; color: #555; }}
        </style>
    </head>
    <body>
        <h1>{data.get('belge_tipi', 'Belge').replace('_', ' ').title()}</h1>
        <table>{rows_html}</table>
    </body>
    </html>
    """
    path = os.path.join(OUTPUT_DIR, f"{job_id}.pdf")
    HTML(string=html_content).write_pdf(path)
    return path


def _render_docx(data: dict, job_id: str) -> str:
    from docx import Document

    doc = Document()
    doc.add_heading(data.get("belge_tipi", "Belge").replace("_", " ").title(), level=1)

    table = doc.add_table(rows=0, cols=2)
    table.style = "Light Grid Accent 1"
    for k, v in _flatten(data):
        row = table.add_row().cells
        row[0].text = k
        row[1].text = str(v)

    path = os.path.join(OUTPUT_DIR, f"{job_id}.docx")
    doc.save(path)
    return path


def _render_xlsx(data: dict, job_id: str) -> str:
    from openpyxl import Workbook

    wb = Workbook()
    ws = wb.active
    ws.title = data.get("belge_tipi", "Belge")[:31]  # Excel sheet adı 31 karakterle sınırlı

    ws.append(["Alan", "Değer"])
    for k, v in _flatten(data):
        ws.append([k, str(v)])

    # Sütun genişliklerini otomatik ayarla
    ws.column_dimensions["A"].width = 30
    ws.column_dimensions["B"].width = 50

    path = os.path.join(OUTPUT_DIR, f"{job_id}.xlsx")
    wb.save(path)
    return path