"""수영장 주소키/pool_id 계산 — 이 프로젝트의 단일 진실 공급원.

normalize_pools.py 와 import_public_operations.py 가 공통으로 쓴다.
정규식을 여기서만 관리하는 이유: 한국 주소의 '번길' 처리에서 두 번 버그가 났기 때문.
"""

import hashlib
import re

# 도로명 토큰(공백 없는 한 토큰, 로/길/대로로 끝남) + 건물번호.
#   (?![\d-])    숫자를 중간에서 끊지 못하게 ('288'을 '28'로 자르는 것 방지)
#   (?!\s*번?길) 번호 뒤가 '번길'이면 그 숫자는 도로명의 일부 -> 도로명 토큰을 더 확장
#   예) '하안로288번길 12'  -> road='하안로288번길', num='12'
#       '현암로 131'        -> road='현암로',        num='131'
#       '기장해안로 268-32' -> road='기장해안로',    num='268-32'
ROAD_RE = re.compile(
    r"(?P<road>\S*?(?:대로|로|길))\s*(?P<num>\d+(?:-\d+)?)(?![\d-])(?!\s*번?길)")


def clean_address(addr: str) -> str:
    """괄호 내용과 쉼표 뒤 상세주소를 제거하고 공백을 정규화."""
    a = re.sub(r"\([^)]*\)", " ", addr or "")
    a = a.split(",")[0]
    return re.sub(r"\s+", " ", a).strip()


def road_num(addr: str):
    """주소에서 (도로명토큰, 건물번호) 추출. 도로명이 없으면 ('@지번', 정리된주소)."""
    a = clean_address(addr)
    m = ROAD_RE.search(a)
    if m:
        return (m.group("road"), m.group("num"))
    return ("@지번", a)


def address_key(region: str, city: str, addr: str) -> tuple:
    """pool_id 계산에 쓰는 주소키. 중복 제거 후 전체에서 유일함."""
    road, num = road_num(addr)
    return (region or "", city or "", road, num)


def make_pool_id(key: tuple) -> str:
    """주소키 -> 안정적 pool_id. 수영장 이름이 바뀌어도 유지된다."""
    h = hashlib.sha1("|".join(key).encode("utf-8")).hexdigest()
    return "p" + h[:10]
