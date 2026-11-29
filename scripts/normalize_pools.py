"""assets/data/pools.json 정규화: 주소 중복 제거 + 안정적 pool_id 부여.

데이터 파이프라인:
    python scripts/fetch_pools.py --key ...     # 공공데이터 -> pools.json (중복 포함)
    python scripts/normalize_pools.py           # 중복 제거 + pool_id 부여  <-- 이 스크립트
    python scripts/upload_pools_firebase.py --version N

왜 필요한가:
  - fetch_pools.py 로 재수집하면 같은 건물의 수영장이 이름만 다르게 여러 건 들어온다.
  - 앱의 즐겨찾기/리뷰/운영정보는 수영장별로 저장되는데, SQLite의 AUTOINCREMENT id는
    동기화(deleteAll+insertAll)마다 바뀌므로 키로 쓸 수 없다. 그래서 데이터 자체에
    안정적 pool_id 를 심어둔다.

pool_id 설계:
  주소키 = (region, city, 도로명토큰, 건물번호)  — 중복 제거 후 전체에서 유일함.
  pool_id = 'p' + sha1(주소키)[:10]
  => 수영장 '이름'이 바뀌어도 ID가 유지되므로 사용자 데이터가 끊기지 않는다.
"""

import argparse
import io
import json
import os
import sys
from collections import defaultdict

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from pool_address import address_key, make_pool_id  # noqa: E402

POOLS = os.path.join(os.path.dirname(__file__), "../assets/data/pools.json")

# 정보 풍부도 가중치 (레인 정보가 이 앱에서 가장 중요)
WEIGHTS = {
    "lane_length": 3, "lane_count": 3,
    "latitude": 2, "longitude": 2,
    "phone": 1, "website": 1, "price_info": 1, "notes": 1,
}


def pool_key(pool) -> tuple:
    return address_key(pool.get("region", ""), pool.get("city", ""),
                       pool.get("address", ""))


def is_filled(p, field) -> bool:
    v = p.get(field)
    return v is not None and v != ""


def info_score(p) -> int:
    return sum(w for f, w in WEIGHTS.items() if is_filled(p, f))


def main():
    ap = argparse.ArgumentParser(description="pools.json 중복 제거 + pool_id 부여")
    ap.add_argument("--dry-run", action="store_true", help="파일을 쓰지 않고 결과만 출력")
    args = ap.parse_args()

    data = json.load(io.open(POOLS, encoding="utf-8"))
    pools = data["pools"]

    # 1) 주소키로 묶기
    groups = defaultdict(list)
    for i, p in enumerate(pools):
        groups[pool_key(p)].append(i)

    # 2) 그룹별로 정보가 가장 많은 하나만 남기고, 승자의 빈 필드만 보완
    keep_idx, drop_count, fill_count = [], 0, 0
    for key, idxs in groups.items():
        ranked = sorted(idxs, key=lambda i: (-info_score(pools[i]), i))
        winner, losers = ranked[0], ranked[1:]
        wp = pools[winner]
        for field in WEIGHTS:
            if is_filled(wp, field):
                continue
            for j in losers:
                if is_filled(pools[j], field):
                    wp[field] = pools[j][field]
                    fill_count += 1
                    break
        drop_count += len(losers)
        keep_idx.append(winner)

    keep_idx.sort()
    result = []
    seen_ids = {}
    for i in keep_idx:
        p = pools[i]
        key = pool_key(p)
        pid = make_pool_id(key)
        if pid in seen_ids:
            print(f"[오류] pool_id 충돌: {pid} <- {key} / {seen_ids[pid]}", file=sys.stderr)
            sys.exit(1)
        seen_ids[pid] = key
        p["pool_id"] = pid
        result.append(p)

    print(f"입력 {len(pools)}개 -> 중복 제거 {drop_count}건 -> 결과 {len(result)}개")
    print(f"빈 필드 보완: {fill_count}건 / pool_id 부여: {len(result)}개 (충돌 0)")

    if args.dry_run:
        print("(dry-run: 파일을 쓰지 않았습니다)")
        return

    data["pools"] = result
    json.dump(data, io.open(POOLS, "w", encoding="utf-8"), ensure_ascii=False, indent=2)
    print(f"저장 완료: {os.path.abspath(POOLS)}")
    print("다음: python scripts/upload_pools_firebase.py --version N")


if __name__ == "__main__":
    main()
