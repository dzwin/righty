#!/usr/bin/env python3
"""生成内置的空白 docx / xlsx / pptx 模板。

依赖：pip install python-docx openpyxl python-pptx
用法：python3 scripts/make_templates.py [输出目录]
生成结果已经提交在 Righty/Templates 下，平时不用跑。
"""
import sys
from pathlib import Path

def main():
    out = Path(sys.argv[1] if len(sys.argv) > 1 else "Righty/Templates")
    out.mkdir(parents=True, exist_ok=True)

    from docx import Document
    doc = Document()
    doc.save(str(out / "Blank.docx"))

    from openpyxl import Workbook
    Workbook().save(str(out / "Blank.xlsx"))

    from pptx import Presentation
    Presentation().save(str(out / "Blank.pptx"))

    for name in ("Blank.docx", "Blank.xlsx", "Blank.pptx"):
        print(name, (out / name).stat().st_size)

if __name__ == "__main__":
    main()
