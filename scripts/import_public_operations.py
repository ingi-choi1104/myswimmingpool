"""공공데이터(전국공공시설개방정보표준데이터) → Firestore pool_operations 일괄 임포트.

데이터 출처
  https://www.data.go.kr/data/15013117/standard.do
  (전국공공시설개방정보표준데이터 — 평일/주말 운영시각, 휴관일, 소재지도로명주소 포함)

사용법
  1) 위 페이지에서 CSV(또는 XLSX)를 내려받는다.
  2) 매칭률 먼저 확인:
       python scripts/import_public_operations.py --file "C:/down/open_facility.csv"
  3) 결과가 괜찮으면 실제 반영:
       python scripts/import_public_operations.py --file "..." --apply

매칭 방법
  우리 pools.json 의 (도로명, 건물번호)로 인덱스를 만들고, 공공데이터의
  소재지도로명주소에서 같은 값을 뽑아 후보를 찾는다. 후보가 여러 개면
  우리 region/city 문자열이 공공데이터 주소에 포함되는지로 좁힌다.
  (지자체마다 주소 표기가 조금씩 달라 단순 문자열 비교로는 안 맞기 때문)

주의
  - 공공데이터에는 '주말' 운영시각만 있어 토요일/일요일에 같은 값을 넣는다.
  - 공휴일 운영시각은 이 데이터셋에 없어 비워 둔다.
  - 기본은 이미 등록된 수영장은 건너뛴다(사용자 제안으로 더 정확한 값이 있을 수 있음).
    덮어쓰려면 --overwrite 를 준다.
"""

import argparse
import csv
import io
import json
import os
import re
import sys
import urllib.error
import urllib.request
from collections import defaultdict
from datetime import datetime, timezone

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from pool_address import road_num  # noqa: E402

POOLS = os.path.join(os.path.dirname(__file__), "../assets/data/pools.json")
PROJECT = "myswimmingpool-8cbb7"
FIREBASE_CFG = os.path.expanduser("~/.config/configstore/firebase-tools.json")
SOURCE_LABEL = "공공데이터"

# 찾을 컬럼명 후보 (공공데이터 표준이지만 지자체 파일마다 조금씩 다름)
COLS = {
    "name": ["개방시설명", "시설명", "개방장소명"],
    "type": ["개방시설유형구분", "시설유형", "시설구분"],
    "address": ["소재지도로명주소", "도로명주소", "소재지주소"],
    "wd_start": ["평일운영시작시각", "평일운영시작시간"],
    "wd_end": ["평일운영종료시각", "평일운영종료시간"],
    "we_start": ["주말운영시작시각", "주말운영시작시간"],
    "we_end": ["주말운영종료시각", "주말운영종료시간"],
    "closed": ["휴관일", "휴무일"],
}


def read_rows(path):
    """CSV(여러 인코딩) 또는 XLSX 를 dict 행 목록으로 읽는다."""
    if path.lower().endswith((".xlsx", ".xls")):
        try:
            import openpyxl
        except ImportError:
            sys.exit("XLSX를 읽으려면 'pip install openpyxl' 또는 CSV로 내려받아 주세요.")
        wb = openpyxl.load_workbook(path, read_only=True, data_only=True)
        ws = wb[wb.sheetnames[0]]
        it = ws.iter_rows(values_only=True)
        header = [str(c).strip() if c is not None else "" for c in next(it)]
        return [dict(zip(header, [("" if c is None else str(c).strip()) for c in row]))
                for row in it]

    for enc in ("utf-8-sig", "cp949", "euc-kr", "utf-8"):
        try:
            with io.open(path, encoding=enc, newline="") as f:
                rows = list(csv.DictReader(f))
            if rows:
                print(f"  (인코딩: {enc})")
                return rows
        except (UnicodeDecodeError, LookupError):
            continue
    sys.exit(f"파일을 읽을 수 없습니다(인코딩 불명): {path}")


def pick(header, kind):
    """실제 헤더에서 kind 에 해당하는 컬럼명을 찾는다."""
    for cand in COLS[kind]:
        if cand in header:
            return cand
    # 부분 일치 보조
    for cand in COLS[kind]:
        for h in header:
            if cand in h:
                return h
    return None


TIME_RE = re.compile(r"(\d{1,2})\s*[:시]?\s*(\d{2})?")


def norm_time(v):
    """'0900' / '9:00' / '09시00분' -> '09:00'. 비면 None."""
    s = (v or "").strip()
    if not s or s in {"-", "없음"}:
        return None
    if re.fullmatch(r"\d{3,4}", s):  # 0900, 900
        s = s.zfill(4)
        return f"{s[:2]}:{s[2:]}"
    m = TIME_RE.match(s)
    if not m:
        return None
    hh = int(m.group(1))
    mm = int(m.group(2) or 0)
    if hh > 24 or mm > 59:
        return None
    return f"{hh:02d}:{mm:02d}"


def span(start, end):
    a, b = norm_time(start), norm_time(end)
    if a and b:
        return f"{a}~{b}"
    return None


def clean_text(v):
    s = re.sub(r"\s+", " ", (v or "").strip())
    return s if s and s not in {"-", "없음"} else None


def load_pool_index():
    """(도로명, 건물번호) -> [우리 수영장들]"""
    data = json.load(io.open(POOLS, encoding="utf-8"))
    idx = defaultdict(list)
    for p in data["pools"]:
        idx[road_num(p["address"])].append(p)
    return idx, len(data["pools"])


def match_pool(idx, public_addr):
    """공공데이터 주소 -> 우리 수영장 1건. 못 찾거나 모호하면 None."""
    cands = idx.get(road_num(public_addr), [])
    if not cands:
        return None
    if len(cands) == 1:
        return cands[0]
    narrowed = [p for p in cands
                if p.get("region", "") in public_addr and p.get("city", "") in public_addr]
    return narrowed[0] if len(narrowed) == 1 else None


def access_token():
    try:
        return json.load(io.open(FIREBASE_CFG, encoding="utf-8"))["tokens"]["access_token"]
    except Exception as e:
        sys.exit(f"Firebase CLI 토큰을 읽을 수 없습니다({e}). 먼저 'firebase login' 후 "
                 "'firebase projects:list' 를 한 번 실행해 토큰을 갱신하세요.")


def existing_ids(token, pool_ids):
    """이미 pool_operations 에 있는 pool_id 집합"""
    found = set()
    base = (f"https://firestore.googleapis.com/v1/projects/{PROJECT}"
            f"/databases/(default)/documents/pool_operations")
    for pid in pool_ids:
        req = urllib.request.Request(f"{base}/{pid}",
                                     headers={"Authorization": "Bearer " + token})
        try:
            urllib.request.urlopen(req)
            found.add(pid)
        except urllib.error.HTTPError as e:
            if e.code != 404:
                print(f"  [경고] {pid} 조회 실패: HTTP {e.code}", file=sys.stderr)
    return found


def commit(token, writes):
    """Firestore batch commit (최대 500건/요청)"""
    url = (f"https://firestore.googleapis.com/v1/projects/{PROJECT}"
           f"/databases/(default)/documents:commit")
    for i in range(0, len(writes), 400):
        chunk = writes[i:i + 400]
        req = urllib.request.Request(
            url, data=json.dumps({"writes": chunk}).encode("utf-8"), method="POST",
            headers={"Authorization": "Bearer " + token,
                     "Content-Type": "application/json"})
        try:
            urllib.request.urlopen(req)
            print(f"  커밋 {i + len(chunk)}/{len(writes)}")
        except urllib.error.HTTPError as e:
            sys.exit(f"커밋 실패 HTTP {e.code}: {e.read().decode('utf-8', 'replace')[:400]}")


def main():
    ap = argparse.ArgumentParser(description="공공데이터 운영정보 → Firestore 임포트")
    ap.add_argument("--file", required=True, help="내려받은 CSV/XLSX 경로")
    ap.add_argument("--apply", action="store_true", help="실제로 Firestore에 반영")
    ap.add_argument("--overwrite", action="store_true",
                    help="이미 등록된 수영장도 덮어쓰기(기본: 건너뜀)")
    ap.add_argument("--limit", type=int, default=0, help="처리할 매칭 건수 상한(시험용)")
    args = ap.parse_args()

    print(f"파일 읽기: {args.file}")
    rows = read_rows(args.file)
    if not rows:
        sys.exit("데이터가 비어 있습니다.")
    header = list(rows[0].keys())
    cols = {k: pick(header, k) for k in COLS}
    print(f"총 {len(rows)}행")
    missing = [k for k in ("name", "address") if not cols[k]]
    if missing:
        sys.exit(f"필수 컬럼을 찾지 못했습니다: {missing}\n실제 헤더: {header[:30]}")
    for k, v in cols.items():
        print(f"  {k:9s} <- {v}")

    # 수영장으로 보이는 행만
    pool_rows = []
    for r in rows:
        blob = f"{r.get(cols['name'], '')} {r.get(cols['type'], '') if cols['type'] else ''}"
        if "수영" in blob:
            pool_rows.append(r)
    print(f"\n수영장으로 보이는 행: {len(pool_rows)}")

    idx, total_pools = load_pool_index()
    print(f"우리 수영장: {total_pools}개")

    matched, no_match, no_hours = [], [], 0
    for r in pool_rows:
        addr = r.get(cols["address"], "")
        pool = match_pool(idx, addr)
        if not pool:
            no_match.append((r.get(cols["name"], ""), addr))
            continue
        weekday = span(r.get(cols["wd_start"], ""), r.get(cols["wd_end"], "")) if cols["wd_start"] else None
        weekend = span(r.get(cols["we_start"], ""), r.get(cols["we_end"], "")) if cols["we_start"] else None
        closed = clean_text(r.get(cols["closed"], "")) if cols["closed"] else None
        if not (weekday or weekend or closed):
            no_hours += 1
            continue
        matched.append((pool, weekday, weekend, closed, r.get(cols["name"], "")))

    print("\n── 매칭 결과 ──────────────────────────────")
    print(f"매칭 성공(운영정보 있음): {len(matched)}")
    print(f"매칭됐지만 운영정보 비어있음: {no_hours}")
    print(f"매칭 실패: {len(no_match)}")
    if matched:
        print("\n[샘플 5건]")
        for pool, wd, we, cl, src in matched[:5]:
            print(f"  {pool['pool_id']} {pool['name']}")
            print(f"     공공데이터명: {src}")
            print(f"     평일={wd} 주말={we} 휴관일={cl}")
    if no_match[:5]:
        print("\n[매칭 실패 샘플 5건]")
        for n, a in no_match[:5]:
            print(f"  {n} | {a}")

    if not args.apply:
        print("\n(확인만 함. 실제 반영은 --apply 를 붙여 실행)")
        return
    if not matched:
        sys.exit("반영할 매칭 결과가 없습니다.")

    token = access_token()
    targets = matched[:args.limit] if args.limit else matched
    ids = [p["pool_id"] for p, *_ in targets]
    skip = set()
    if not args.overwrite:
        print(f"\n기존 등록 확인 중... ({len(ids)}건 조회)")
        skip = existing_ids(token, ids)
        print(f"  이미 등록돼 건너뜀: {len(skip)}건")

    now = datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")
    base = f"projects/{PROJECT}/databases/(default)/documents/pool_operations"
    writes = []
    for pool, wd, we, cl, _src in targets:
        pid = pool["pool_id"]
        if pid in skip:
            continue
        fields = {
            "weekday": {"stringValue": wd} if wd else {"nullValue": None},
            # 공공데이터는 '주말' 하나뿐이라 토/일에 같은 값을 넣는다
            "saturday": {"stringValue": we} if we else {"nullValue": None},
            "sunday": {"stringValue": we} if we else {"nullValue": None},
            "closedDays": {"stringValue": cl} if cl else {"nullValue": None},
            "submittedByName": {"stringValue": SOURCE_LABEL},
            "updatedAt": {"timestampValue": now},
        }
        writes.append({
            "update": {"name": f"{base}/{pid}", "fields": fields},
            "updateMask": {"fieldPaths": list(fields.keys())},
        })

    if not writes:
        print("새로 쓸 것이 없습니다.")
        return
    print(f"\n{len(writes)}건 반영 중...")
    commit(token, writes)
    print("완료. 앱 상세화면에서 바로 확인할 수 있습니다.")


if __name__ == "__main__":
    main()
