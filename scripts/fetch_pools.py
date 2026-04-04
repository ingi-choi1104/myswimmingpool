"""
행정안전부_생활_수영장업 조회서비스 → pools.json 변환 스크립트

공공데이터포털(data.go.kr) API 키 발급:
  1. https://www.data.go.kr 회원가입
  2. '행정안전부_생활_체육시설업(수영장) 조회서비스' 또는
     '행정안전부_생활_수영장업 조회서비스' 검색 후 활용 신청
  3. 발급된 일반 인증키(Encoding) 아래 API_KEY에 입력

사용법:
  pip install requests
  python scripts/fetch_pools.py --key YOUR_API_KEY

출력: assets/data/pools.json (기존 파일 덮어쓰기)
"""

import argparse
import json
import os
import re
import time
import urllib.request
import urllib.parse

OUTPUT = os.path.join(os.path.dirname(__file__), "../assets/data/pools.json")

# ── 시도명 정규화 ──────────────────────────────────────────

REGION_MAP = {
    "서울": "서울특별시",
    "부산": "부산광역시",
    "대구": "대구광역시",
    "인천": "인천광역시",
    "광주": "광주광역시",
    "대전": "대전광역시",
    "울산": "울산광역시",
    "세종": "세종특별자치시",
    "경기": "경기도",
    "강원": "강원특별자치도",
    "충북": "충청북도",
    "충남": "충청남도",
    "전북": "전북특별자치도",
    "전남": "전라남도",
    "경북": "경상북도",
    "경남": "경상남도",
    "제주": "제주특별자치도",
}


def normalize_region(addr: str) -> str:
    for key, full in REGION_MAP.items():
        if addr.startswith(key) or full in addr:
            return full
    # 전체 주소에서 시/도 추출 시도
    for full in REGION_MAP.values():
        if full in addr:
            return full
    return addr.split()[0] if addr else "기타"


def extract_city(addr: str, region: str) -> str:
    cleaned = addr.replace(region, "").strip()
    tokens = cleaned.split()
    return tokens[0] if tokens else ""


# ── API 호출 ──────────────────────────────────────────────

# data.go.kr 행정안전부 생활체육시설(수영장) 서비스 엔드포인트
# opnSvcId: 07_24_02_P = 수영장업
BASE_URL = "https://apis.data.go.kr/B553077/LocalDataIF/openDataApi"
OPN_SVC_ID = "07_24_02_P"


def fetch_page(api_key: str, page: int, per_page: int = 1000) -> dict:
    params = {
        "authKey": api_key,
        "opnSvcId": OPN_SVC_ID,
        "pageIndex": str(page),
        "pageSize": str(per_page),
        "resultType": "json",
        "bsnStateGbn": "01",  # 01 = 영업중
    }
    url = BASE_URL + "?" + urllib.parse.urlencode(params)
    with urllib.request.urlopen(url, timeout=30) as resp:
        return json.loads(resp.read().decode("utf-8"))


def fetch_all(api_key: str) -> list[dict]:
    """전체 영업 중 수영장 데이터 수집"""
    all_items = []
    page = 1
    per_page = 1000

    print("데이터 수집 중...")
    while True:
        try:
            data = fetch_page(api_key, page, per_page)
        except Exception as e:
            print(f"  페이지 {page} 오류: {e}")
            break

        # 응답 구조: data > body > rows 또는 data > rows
        rows = (
            data.get("result", {}).get("body", {}).get("rows", [])
            or data.get("rows", [])
            or data.get("body", {}).get("rows", [])
        )

        if not rows:
            break

        all_items.extend(rows if isinstance(rows, list) else [rows])
        print(f"  페이지 {page}: {len(rows)}건 (누적 {len(all_items)}건)")

        total_count = (
            data.get("result", {}).get("body", {}).get("totalCount")
            or data.get("totalCount")
            or 0
        )
        if total_count and len(all_items) >= int(total_count):
            break
        if len(rows) < per_page:
            break

        page += 1
        time.sleep(0.3)  # API 과호출 방지

    return all_items


# ── 데이터 변환 ────────────────────────────────────────────

def parse_lane_length(value) -> float | None:
    """25m, 50m 등 레인 길이 파싱"""
    if not value:
        return None
    text = str(value).strip()
    m = re.search(r"(\d+(?:\.\d+)?)", text)
    if m:
        v = float(m.group(1))
        if v in (25.0, 50.0):
            return v
        if 20 <= v <= 55:
            return round(v, 1)
    return None


def parse_lane_count(value) -> int | None:
    if not value:
        return None
    try:
        v = int(float(str(value).strip()))
        return v if 1 <= v <= 50 else None
    except (ValueError, TypeError):
        return None


def parse_coord(value) -> float | None:
    if not value:
        return None
    try:
        v = float(str(value).strip())
        return v if v != 0 else None
    except (ValueError, TypeError):
        return None


def convert_item(item: dict) -> dict | None:
    """API 응답 항목 → 앱 데이터 형식"""
    # 행정안전부 localdata API 필드명
    name = (
        item.get("bplcNm") or item.get("사업장명") or ""
    ).strip()
    if not name:
        return None

    address = (
        item.get("rdnwhlAddr") or item.get("도로명전체주소")
        or item.get("siteWhlAddr") or item.get("지번전체주소") or ""
    ).strip()

    lat = parse_coord(item.get("y") or item.get("lat") or item.get("위도"))
    lon = parse_coord(item.get("x") or item.get("lon") or item.get("경도"))

    phone = (item.get("siteTel") or item.get("전화번호") or "").strip()
    phone = phone if re.match(r"\d{2,4}-\d{3,4}-\d{4}", phone) else None

    region = normalize_region(address)
    city = extract_city(address, region)

    # 레인 정보 (있을 경우)
    lane_length = parse_lane_length(
        item.get("lane_length") or item.get("레인길이") or item.get("경기장규격")
    )
    lane_count = parse_lane_count(
        item.get("lane_count") or item.get("레인수") or item.get("laneCount")
    )

    pool: dict = {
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
    if lat:
        pool["latitude"] = round(lat, 7)
    if lon:
        pool["longitude"] = round(lon, 7)

    return pool


# ── 메인 ──────────────────────────────────────────────────

def main():
    parser = argparse.ArgumentParser(description="수영장 공공데이터 수집")
    parser.add_argument("--key", required=True, help="data.go.kr API 인증키")
    args = parser.parse_args()

    items = fetch_all(args.key)
    if not items:
        print("데이터를 가져오지 못했습니다.")
        return

    pools = []
    skipped = 0
    for item in items:
        pool = convert_item(item)
        if pool:
            pools.append(pool)
        else:
            skipped += 1

    # 시/도 → 이름 순 정렬
    pools.sort(key=lambda p: (p["region"], p["name"]))

    # 중복 제거 (이름 + 시/도 기준)
    seen = set()
    unique = []
    for p in pools:
        key = (p["name"], p["region"])
        if key not in seen:
            seen.add(key)
            unique.append(p)

    output = {
        "version": 2,
        "source": "행정안전부_생활_수영장업 조회서비스 (data.go.kr)",
        "updated": __import__("datetime").date.today().isoformat(),
        "pools": unique,
    }

    os.makedirs(os.path.dirname(OUTPUT), exist_ok=True)
    with open(OUTPUT, "w", encoding="utf-8") as f:
        json.dump(output, f, ensure_ascii=False, indent=2)

    with_coords = sum(1 for p in unique if p.get("latitude"))
    with_lane = sum(1 for p in unique if p.get("lane_length"))

    print(f"\n완료: 총 {len(unique)}개 수영장")
    print(f"  좌표 있음:     {with_coords}개")
    print(f"  레인 정보 있음: {with_lane}개")
    print(f"  건너뜀:        {skipped}개")
    print(f"\n저장: {os.path.abspath(OUTPUT)}")
    print("\n[다음 단계]")
    print("  data_loader.dart의 _currentVersion을 2로 올리면 기존 사용자 앱도 갱신됩니다.")


if __name__ == "__main__":
    main()
