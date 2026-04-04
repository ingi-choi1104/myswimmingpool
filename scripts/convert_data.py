"""
공공데이터포털(data.go.kr) CSV/Excel → pools.json 변환 스크립트

사용법:
  1. data.go.kr에서 CSV 파일 다운로드
  2. 이 스크립트가 있는 scripts/ 폴더에 CSV 파일 복사
  3. 실행: python convert_data.py
  4. 생성된 pools.json을 assets/data/pools.json으로 복사

지원 데이터셋:
  - 경기도 공공체육시설 현황(수영장) [15057082]
  - 충청북도 수영장 현황 [15071060]
  - 경상남도 수영장 현황 [3079741]
  - 그 외 시도별 수영장 CSV (컬럼 매핑 직접 설정)

필요 패키지: pip install pandas openpyxl
"""

import json
import os
import re
import pandas as pd

# ──────────────────────────────────────────────
# 시도별 파일 설정 — 다운로드한 파일명과 컬럼 매핑을 여기서 지정
# ──────────────────────────────────────────────
FILE_CONFIGS = [
    {
        "file": "gyeonggi_pools.csv",       # 경기도 공공체육시설 현황(수영장)
        "region": "경기도",
        "encoding": "utf-8-sig",
        "columns": {
            "name":         "시설명",
            "address":      "도로명주소",
            "city":         "시군구",
            "lane_length":  None,           # 없으면 None
            "lane_count":   "레인수(정규)",
            "phone":        "전화번호",
        },
    },
    {
        "file": "chungbuk_pools.csv",       # 충청북도 수영장 현황
        "region": "충청북도",
        "encoding": "utf-8-sig",
        "columns": {
            "name":         "시설명",
            "address":      "소재지도로명주소",
            "city":         "시군구",        # 없으면 None → 주소에서 추출
            "lane_length":  "경기장규격(미터)",
            "lane_count":   None,
            "phone":        "전화번호",
        },
    },
    {
        "file": "gyeongnam_pools.csv",      # 경상남도 수영장 현황
        "region": "경상남도",
        "encoding": "utf-8-sig",
        "columns": {
            "name":         "시설명",
            "address":      "소재지",
            "city":         "시군",
            "lane_length":  None,
            "lane_count":   None,
            "phone":        None,
        },
    },
]

OUTPUT_FILE = os.path.join(os.path.dirname(__file__), "../assets/data/pools.json")
EXISTING_JSON = OUTPUT_FILE  # 기존 파일에 병합


def extract_city_from_address(address: str, region: str) -> str:
    """주소 문자열에서 시/군/구 추출"""
    if not address:
        return ""
    # 시/도 제거 후 첫 번째 시/군/구 토큰 추출
    cleaned = address.replace(region, "").strip()
    tokens = cleaned.split()
    if tokens:
        return tokens[0]
    return ""


def parse_lane_length(value) -> float | None:
    """'25m', '25', '50미터' 등 다양한 형식에서 숫자 추출"""
    if pd.isna(value) or value == "" or value is None:
        return None
    text = str(value).strip()
    match = re.search(r"(\d+(?:\.\d+)?)", text)
    if match:
        length = float(match.group(1))
        if length in (25.0, 50.0):
            return length
        # 25m 미만이나 50m 초과는 무시 (잘못된 데이터)
        if 20 <= length <= 55:
            return length
    return None


def parse_lane_count(value) -> int | None:
    if pd.isna(value) or value == "" or value is None:
        return None
    try:
        count = int(float(str(value).strip()))
        if 1 <= count <= 30:
            return count
    except (ValueError, TypeError):
        pass
    return None


def process_file(config: dict) -> list[dict]:
    file_path = os.path.join(os.path.dirname(__file__), config["file"])
    if not os.path.exists(file_path):
        print(f"  [건너뜀] 파일 없음: {config['file']}")
        return []

    print(f"  처리 중: {config['file']}")
    try:
        if file_path.endswith(".xlsx") or file_path.endswith(".xls"):
            df = pd.read_excel(file_path)
        else:
            df = pd.read_csv(file_path, encoding=config.get("encoding", "utf-8-sig"))
    except Exception as e:
        print(f"  [오류] 파일 읽기 실패: {e}")
        return []

    cols = config["columns"]
    region = config["region"]
    pools = []

    for _, row in df.iterrows():
        def get(col_key):
            col_name = cols.get(col_key)
            if col_name and col_name in df.columns:
                v = row[col_name]
                return None if pd.isna(v) else str(v).strip()
            return None

        name = get("name")
        if not name:
            continue

        address = get("address") or ""
        city = get("city") or extract_city_from_address(address, region)

        lane_length = parse_lane_length(get("lane_length"))
        lane_count = parse_lane_count(get("lane_count"))
        phone = get("phone")

        # 전화번호 형식 정리
        if phone:
            phone = re.sub(r"[^\d\-]", "", phone).strip("-")
            if not re.match(r"\d{2,4}-\d{3,4}-\d{4}", phone):
                phone = None

        pool = {
            "name": name,
            "address": address,
            "region": region,
            "city": city,
            "data_source": "공공데이터",
        }
        if lane_length is not None:
            pool["lane_length"] = lane_length
        if lane_count is not None:
            pool["lane_count"] = lane_count
        if phone:
            pool["phone"] = phone

        pools.append(pool)

    print(f"    → {len(pools)}개 수영장 추출")
    return pools


def main():
    print("=== 공공데이터 수영장 CSV 변환 ===\n")

    # 기존 JSON 로드 (있으면 병합)
    existing_pools = []
    if os.path.exists(EXISTING_JSON):
        with open(EXISTING_JSON, encoding="utf-8") as f:
            existing_data = json.load(f)
            existing_pools = existing_data.get("pools", [])
        print(f"기존 데이터: {len(existing_pools)}개\n")

    # 기존 데이터 키 집합 (중복 방지용)
    existing_keys = {(p["name"], p["region"]) for p in existing_pools}

    new_pools = []
    for config in FILE_CONFIGS:
        pools = process_file(config)
        for p in pools:
            key = (p["name"], p["region"])
            if key not in existing_keys:
                new_pools.append(p)
                existing_keys.add(key)

    all_pools = existing_pools + new_pools
    # 정렬: 시/도 → 이름
    all_pools.sort(key=lambda p: (p["region"], p["name"]))

    output = {
        "version": 1,
        "source": "공공데이터포털 (data.go.kr) 수집 데이터",
        "updated": pd.Timestamp.now().strftime("%Y-%m-%d"),
        "pools": all_pools,
    }

    os.makedirs(os.path.dirname(OUTPUT_FILE), exist_ok=True)
    with open(OUTPUT_FILE, "w", encoding="utf-8") as f:
        json.dump(output, f, ensure_ascii=False, indent=2)

    lane_info_count = sum(
        1 for p in all_pools if p.get("lane_length") or p.get("lane_count")
    )
    print(f"\n완료: 총 {len(all_pools)}개 수영장")
    print(f"  - 레인 정보 있음: {lane_info_count}개")
    print(f"  - 레인 정보 없음: {len(all_pools) - lane_info_count}개")
    print(f"  - 신규 추가: {len(new_pools)}개")
    print(f"\n저장 위치: {os.path.abspath(OUTPUT_FILE)}")


if __name__ == "__main__":
    main()
