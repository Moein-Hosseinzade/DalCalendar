#!/usr/bin/env python3
"""Import selected observances from developer_docs/iranian_observances_1406.xlsx
into Sources/ObservancesData.swift.

Uses Python standard library only (zipfile + xml.etree.ElementTree).
Supports Excel, Apple Numbers, and LibreOffice .xlsx saves (sharedStrings or inlineStr).
"""

from __future__ import annotations

import argparse
import re
import sys
import xml.etree.ElementTree as ET
import zipfile
from collections import Counter
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
DEFAULT_XLSX = ROOT / "developer_docs" / "iranian_observances_1406.xlsx"
DEFAULT_OUTPUT = ROOT / "Sources" / "ObservancesData.swift"

NS_MAIN = "http://schemas.openxmlformats.org/spreadsheetml/2006/main"
NS_REL = "http://schemas.openxmlformats.org/officeDocument/2006/relationships"
NS_PKG_REL = "http://schemas.openxmlformats.org/package/2006/relationships"

DIGIT_MAP = str.maketrans("۰۱۲۳۴۵۶۷۸۹٠١٢٣٤٥٦٧٨٩", "01234567890123456789")

PERSIAN_MONTHS = {
    "فروردین": 1,
    "اردیبهشت": 2,
    "خرداد": 3,
    "تیر": 4,
    "مرداد": 5,
    "شهریور": 6,
    "مهر": 7,
    "آبان": 8,
    "آذر": 9,
    "دی": 10,
    "بهمن": 11,
    "اسفند": 12,
}

HIJRI_MONTHS = {
    "محرم": 1,
    "صفر": 2,
    "ربیع الاول": 3,
    "ربیع‌الاول": 3,
    "ربیع الثانی": 4,
    "ربیع‌الثانی": 4,
    "جمادی الاولی": 5,
    "جمادی‌الاولی": 5,
    "جمادی الاول": 5,
    "جمادی‌الاول": 5,
    "جمادی الثانیه": 6,
    "جمادی‌الثانیه": 6,
    "جمادی الثانی": 6,
    "جمادی‌الثانی": 6,
    "رجب": 7,
    "شعبان": 8,
    "رمضان": 9,
    "شوال": 10,
    "ذی القعده": 11,
    "ذی‌القعده": 11,
    "ذی الحجه": 12,
    "ذی‌الحجه": 12,
}

GREG_MONTHS = {
    "jan": 1, "january": 1,
    "feb": 2, "february": 2,
    "mar": 3, "march": 3,
    "apr": 4, "april": 4,
    "may": 5,
    "jun": 6, "june": 6,
    "jul": 7, "july": 7,
    "aug": 8, "august": 8,
    "sep": 9, "sept": 9, "september": 9,
    "oct": 10, "october": 10,
    "nov": 11, "november": 11,
    "dec": 12, "december": 12,
}

CATEGORY_MAP = {
    "persian: cultural / national": "cultural",
    "cultural": "cultural",
    "national": "cultural",
    "religious + lunar": "religious",
    "religious": "religious",
    "lunar": "religious",
    "professions, guilds & provincial": "professions",
    "professions & provincial": "professions",
    "professions": "professions",
    "international / gregorian": "international",
    "international": "international",
    "gregorian": "international",
    "exclude / skip": None,
    "exclude": None,
    "skip": None,
}

def norm_fa(text: str) -> str:
    return (
        text.replace("ي", "ی")
        .replace("ك", "ک")
        .replace("ة", "ه")
        .translate(DIGIT_MAP)
        .strip()
    )

def col_index_from_ref(ref: str) -> int:
    letters = "".join(ch for ch in ref if ch.isalpha()).upper()
    idx = 0
    for ch in letters:
        idx = idx * 26 + (ord(ch) - ord("A") + 1)
    return idx - 1

def read_xlsx_sheet(xlsx_path: Path, target_sheet_name: str = "All Observances") -> list[list[str]]:
    with zipfile.ZipFile(xlsx_path, "r") as zf:
        shared_strings: list[str] = []
        if "xl/sharedStrings.xml" in zf.namelist():
            sst_root = ET.fromstring(zf.read("xl/sharedStrings.xml"))
            for si in sst_root.findall(f"{{{NS_MAIN}}}si"):
                parts = [t.text or "" for t in si.iter(f"{{{NS_MAIN}}}t")]
                shared_strings.append("".join(parts))

        wb_root = ET.fromstring(zf.read("xl/workbook.xml"))
        rels_root = ET.fromstring(zf.read("xl/_rels/workbook.xml.rels"))
        rel_targets = {
            rel.attrib["Id"]: rel.attrib["Target"]
            for rel in rels_root.findall(f"{{{NS_PKG_REL}}}Relationship")
        }

        sheet_target = None
        for sheet in wb_root.findall(f".//{{{NS_MAIN}}}sheet"):
            if sheet.attrib.get("name") == target_sheet_name:
                rid = sheet.attrib[f"{{{NS_REL}}}id"]
                sheet_target = rel_targets[rid]
                break
        if sheet_target is None:
            raise ValueError(f"Worksheet {target_sheet_name!r} not found in {xlsx_path}")

        sheet_xml_path = sheet_target.lstrip("/")
        if not sheet_xml_path.startswith("xl/"):
            sheet_xml_path = f"xl/{sheet_xml_path}"

        sheet_root = ET.fromstring(zf.read(sheet_xml_path))
        rows: list[list[str]] = []
        for row_el in sheet_root.findall(f".//{{{NS_MAIN}}}sheetData/{{{NS_MAIN}}}row"):
            row_vals: dict[int, str] = {}
            max_col = -1
            for c_el in row_el.findall(f"{{{NS_MAIN}}}c"):
                ref = c_el.attrib.get("r", "")
                c_idx = col_index_from_ref(ref) if ref else (max_col + 1)
                max_col = max(max_col, c_idx)
                c_type = c_el.attrib.get("t", "")
                if c_type == "s":
                    v_el = c_el.find(f"{{{NS_MAIN}}}v")
                    val = shared_strings[int(v_el.text)] if v_el is not None and v_el.text is not None else ""
                elif c_type == "inlineStr":
                    parts = [t.text or "" for t in c_el.iter(f"{{{NS_MAIN}}}t")]
                    val = "".join(parts)
                else:
                    v_el = c_el.find(f"{{{NS_MAIN}}}v")
                    val = v_el.text if v_el is not None and v_el.text is not None else ""
                row_vals[c_idx] = val.strip()
            if max_col >= 0:
                rows.append([row_vals.get(i, "") for i in range(max_col + 1)])
        return rows

def parse_schedule(cal_type: str, canon_date: str, row_num: int) -> str:
    cal = cal_type.strip().lower()
    raw = norm_fa(canon_date)
    compact = re.sub(r"\s+", " ", raw)

    if cal.startswith("solar"):
        if "چهارشنبه" in compact and "اسفند" in compact and "آخر" in compact:
            return ".chaharshanbeSuri"
        if "چهارشنبه" in compact and "فروردین" in compact and ("نخستین" in compact or "اول" in compact):
            return ".solarWeekday(month: 1, weekday: 4, ordinal: 1)"
        if "جمعه" in compact and "مهر" in compact and "دوم" in compact:
            return ".solarWeekday(month: 7, weekday: 6, ordinal: 2)"
        m = re.fullmatch(r"(\d{1,2})\s+(.+)", compact)
        if m:
            day = int(m.group(1))
            month_name = m.group(2).strip()
            if month_name in PERSIAN_MONTHS:
                return f".solar(month: {PERSIAN_MONTHS[month_name]}, day: {day})"
        raise ValueError(f"Row {row_num}: Could not parse Solar date {canon_date!r}")

    if cal.startswith("lunar"):
        if "پایان" in compact or "آخرین روز" in compact:
            for name, m_num in HIJRI_MONTHS.items():
                if name in compact:
                    return f".lunarMonthEnd(month: {m_num})"
        if "آخرین جمعه" in compact and "رمضان" in compact:
            return ".lunarLastWeekday(month: 9, weekday: 6)"
        m = re.fullmatch(r"(\d{1,2})\s+(.+)", compact)
        if m:
            day = int(m.group(1))
            month_name = m.group(2).strip()
            if month_name in HIJRI_MONTHS:
                return f".lunar(month: {HIJRI_MONTHS[month_name]}, day: {day})"
        raise ValueError(f"Row {row_num}: Could not parse Lunar date {canon_date!r}")

    if cal.startswith("gregorian"):
        m1 = re.fullmatch(r"(\d{1,2})\s+([A-Za-z]+)", compact)
        m2 = re.fullmatch(r"([A-Za-z]+)\s+(\d{1,2})", compact)
        if m1 and m1.group(2).lower() in GREG_MONTHS:
            return f".gregorian(month: {GREG_MONTHS[m1.group(2).lower()]}, day: {int(m1.group(1))})"
        if m2 and m2.group(1).lower() in GREG_MONTHS:
            return f".gregorian(month: {GREG_MONTHS[m2.group(1).lower()]}, day: {int(m2.group(2))})"
        raise ValueError(f"Row {row_num}: Could not parse Gregorian date {canon_date!r}")

    raise ValueError(f"Row {row_num}: Unknown Calendar type {cal_type!r}")

def swift_string(value: str) -> str:
    escaped = value.replace("\\", "\\\\").replace('"', '\\"').replace("\n", " ")
    return f'"{escaped}"'

def generate_swift(xlsx_path: Path) -> tuple[str, Counter]:
    rows = read_xlsx_sheet(xlsx_path, "All Observances")
    if not rows:
        raise ValueError(f"No rows found in {xlsx_path}")

    header = [h.strip().lower() for h in rows[0]]
    def find_col(prefix: str) -> int:
        for i, h in enumerate(header):
            if h.startswith(prefix):
                return i
        raise ValueError(f"Required column starting with {prefix!r} not found in headers: {rows[0]}")

    c_cal = find_col("calendar")
    c_canon = find_col("canonical date")
    c_fa = find_col("persian title")
    c_en = find_col("english title")
    c_hol = find_col("holiday?")
    c_sel_cat = find_col("selected category")
    c_inc = find_col("include in app?")

    entries: list[tuple[str, str, str, str, bool]] = []
    counts: Counter = Counter()

    for excel_row_num, r in enumerate(rows[1:], start=2):
        def cell(idx: int) -> str:
            return r[idx].strip() if idx < len(r) else ""

        include_val = cell(c_inc).lower()
        if include_val not in {"yes", "y", "true", "1", "✓"}:
            continue

        sel_cat_raw = cell(c_sel_cat).lower()
        if sel_cat_raw not in CATEGORY_MAP:
            raise ValueError(f"Row {excel_row_num}: Unknown Selected Category {cell(c_sel_cat)!r}")
        cat = CATEGORY_MAP[sel_cat_raw]
        if cat is None:
            continue

        fa = cell(c_fa)
        en = cell(c_en) or fa
        if not fa:
            raise ValueError(f"Row {excel_row_num}: Missing Persian Title")

        hol = cell(c_hol).lower() in {"yes", "y", "true", "1", "✓"}
        sched = parse_schedule(cell(c_cal), cell(c_canon), excel_row_num)
        entries.append((sched, fa, en, cat, hol))
        counts[cat] += 1

    lines = [
        "// Generated from developer_docs/iranian_observances_1406.xlsx by scripts/import_observances.py.",
        "// Do not edit by hand; edit the spreadsheet and re-run: python3 scripts/import_observances.py",
        f"// Imported entries: {len(entries)} "
        f"(cultural: {counts['cultural']}, religious: {counts['religious']}, "
        f"professions: {counts['professions']}, international: {counts['international']})",
        "",
        "enum ObservanceSchedule: Equatable {",
        "    case solar(month: Int, day: Int)",
        "    case solarWeekday(month: Int, weekday: Int, ordinal: Int)",
        "    case chaharshanbeSuri",
        "    case lunar(month: Int, day: Int)",
        "    case lunarMonthEnd(month: Int)",
        "    case lunarLastWeekday(month: Int, weekday: Int)",
        "    case gregorian(month: Int, day: Int)",
        "}",
        "",
        "struct ObservanceRecord: Equatable {",
        "    let schedule: ObservanceSchedule",
        "    let fa: String",
        "    let en: String",
        "    let category: OccasionCategory",
        "    let holiday: Bool",
        "}",
        "",
        "let importedObservances: [ObservanceRecord] = [",
    ]
    for sched, fa, en, cat, hol in entries:
        hol_str = "true" if hol else "false"
        lines.append(
            f"    ObservanceRecord(schedule: {sched}, fa: {swift_string(fa)}, "
            f"en: {swift_string(en)}, category: .{cat}, holiday: {hol_str}),"
        )
    lines.append("]")
    lines.append("")
    return "\n".join(lines), counts

def main() -> int:
    parser = argparse.ArgumentParser(description="Import observances from Excel into Sources/ObservancesData.swift")
    parser.add_argument("--input", type=Path, default=DEFAULT_XLSX, help="Path to iranian_observances_1406.xlsx")
    parser.add_argument("--output", type=Path, default=DEFAULT_OUTPUT, help="Path to generated Swift file")
    parser.add_argument("--check", action="store_true", help="Exit non-zero if generated output differs from existing file")
    args = parser.parse_args()

    if not args.input.exists():
        print(f"error: Excel source not found: {args.input}", file=sys.stderr)
        return 1

    generated, counts = generate_swift(args.input)
    if args.check:
        current = args.output.read_text(encoding="utf-8") if args.output.exists() else ""
        if current != generated:
            print(f"OUT OF DATE: {args.output} differs from {args.input}. Run: python3 scripts/import_observances.py", file=sys.stderr)
            return 2
        print(f"UP TO DATE: {args.output} matches {args.input} ({sum(counts.values())} entries).")
        return 0

    changed = not args.output.exists() or args.output.read_text(encoding="utf-8") != generated
    args.output.write_text(generated, encoding="utf-8")
    state = "Updated" if changed else "Unchanged"
    print(
        f"{state} {args.output}: {sum(counts.values())} observances "
        f"(cultural={counts['cultural']}, religious={counts['religious']}, "
        f"professions={counts['professions']}, international={counts['international']})."
    )
    return 0

if __name__ == "__main__":
    raise SystemExit(main())
