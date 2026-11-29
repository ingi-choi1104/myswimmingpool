"""
assets/data/pools.json → Firebase(Firestore) 발행 스크립트

앱은 실행할 때 Firestore의 app_config/pools_meta 문서의 version 을 확인하고,
로컬에 적용된 버전보다 크면 app_config/pools_data 의 json 을 내려받아 로컬 DB를 교체한다.
따라서 데이터를 갱신할 때마다 이 스크립트로 '더 높은 version'으로 발행하면 된다.

중요:
  - version 은 앱 번들 버전(lib/services/data_loader.dart 의 _currentVersion, 현재 20)보다 커야
    설치된 앱들이 실제로 내려받는다. (예: 17, 18 ...)

사전 준비(둘 중 하나):
  A) 서비스 계정 키 사용
     1. Firebase 콘솔 → 프로젝트 설정 → 서비스 계정 → '새 비공개 키 생성'
     2. 내려받은 JSON 경로를 --key 로 전달
  B) gcloud 애플리케이션 기본 자격증명(ADC) 사용
     1. gcloud auth application-default login
     2. --key 없이 실행

사용법:
  pip install firebase-admin
  python scripts/upload_pools_firebase.py --version 17
  python scripts/upload_pools_firebase.py --version 17 --key path/to/serviceAccount.json
"""

import argparse
import json
import os
import sys

import firebase_admin
from firebase_admin import credentials, firestore

PROJECT_ID = "myswimmingpool-8cbb7"
POOLS_JSON = os.path.join(os.path.dirname(__file__), "../assets/data/pools.json")
CONFIG_COLLECTION = "app_config"
META_DOC = "pools_meta"
DATA_DOC = "pools_data"

# 앱 번들에 내장된 버전. 발행 버전은 이 값보다 커야 한다.
BUNDLED_VERSION = 20


def main():
    parser = argparse.ArgumentParser(description="pools.json 을 Firestore 로 발행")
    parser.add_argument(
        "--version",
        type=int,
        required=True,
        help=f"발행 버전(정수). 번들 버전({BUNDLED_VERSION})보다 커야 함.",
    )
    parser.add_argument(
        "--key",
        type=str,
        default=None,
        help="서비스 계정 키 JSON 경로(생략 시 gcloud ADC 사용)",
    )
    args = parser.parse_args()

    if args.version <= BUNDLED_VERSION:
        print(
            f"[오류] --version({args.version}) 은 번들 버전({BUNDLED_VERSION})보다 커야 합니다.",
            file=sys.stderr,
        )
        sys.exit(1)

    # pools.json 읽기 (UTF-8) — 앱이 파싱하는 것과 동일한 원본을 그대로 저장
    with open(POOLS_JSON, encoding="utf-8") as f:
        raw = f.read()
    parsed = json.loads(raw)
    count = len(parsed.get("pools", []))
    size_kb = len(raw.encode("utf-8")) / 1024
    print(f"pools.json: {count}개, {size_kb:.0f} KB")

    if size_kb > 950:
        print(
            f"[경고] 데이터가 {size_kb:.0f}KB 로 Firestore 문서 1MB 한도에 근접합니다. "
            "이 경우 Firebase Storage 방식으로의 전환을 고려하세요.",
            file=sys.stderr,
        )

    # Firebase 초기화
    if args.key:
        cred = credentials.Certificate(args.key)
        firebase_admin.initialize_app(cred, {"projectId": PROJECT_ID})
    else:
        firebase_admin.initialize_app(options={"projectId": PROJECT_ID})

    db = firestore.client()

    # 1) 데이터 문서 먼저 기록 (메타보다 먼저 존재해야 함)
    db.collection(CONFIG_COLLECTION).doc(DATA_DOC).set(
        {
            "version": args.version,
            "count": count,
            "json": raw,
            "updatedAt": firestore.SERVER_TIMESTAMP,
        }
    )
    print(f"→ {CONFIG_COLLECTION}/{DATA_DOC} 기록 완료 (v{args.version})")

    # 2) 메타 문서 기록 (클라이언트는 이 version 을 보고 다운로드 여부 결정)
    db.collection(CONFIG_COLLECTION).doc(META_DOC).set(
        {
            "version": args.version,
            "count": count,
            "updatedAt": firestore.SERVER_TIMESTAMP,
        }
    )
    print(f"→ {CONFIG_COLLECTION}/{META_DOC} 기록 완료 (v{args.version})")
    print("발행 완료. 앱을 재실행하면 새 데이터를 내려받습니다.")


if __name__ == "__main__":
    main()
