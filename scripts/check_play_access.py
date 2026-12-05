"""Google Play Developer API 접근 설정이 제대로 됐는지 진단한다.

아무것도 바꾸지 않는다. 임시 edit 하나를 만들어 권한만 확인하고 즉시 삭제한다.
(edit = 초안 묶음. 커밋하지 않으면 스토어에 아무 영향이 없다.)

준비
    pip install google-api-python-client google-auth

사용
    python scripts/check_play_access.py --key "C:/Users/no21k/.secrets/play-publisher.json"

옵션
    --package  패키지명 (기본: com.dobby.myswimmingpool)
"""

import argparse
import json
import sys

SCOPE = "https://www.googleapis.com/auth/androidpublisher"
DEFAULT_PACKAGE = "com.dobby.myswimmingpool"


def fail(title, *lines):
    print(f"\n[X] {title}")
    for ln in lines:
        print(f"    {ln}")
    sys.exit(1)


def main():
    ap = argparse.ArgumentParser(description="Play Developer API 접근 진단")
    ap.add_argument("--key", required=True, help="서비스 계정 JSON 키 경로")
    ap.add_argument("--package", default=DEFAULT_PACKAGE, help="앱 패키지명")
    args = ap.parse_args()

    # 1) 라이브러리
    try:
        from google.oauth2 import service_account
        from googleapiclient.discovery import build
        from googleapiclient.errors import HttpError
    except ImportError:
        fail("필요한 라이브러리가 없습니다.",
             "다음을 실행하세요:",
             "pip install google-api-python-client google-auth")

    # 2) 키 파일 형식 확인 (비밀값은 출력하지 않는다)
    print("1) 키 파일 확인")
    try:
        with open(args.key, encoding="utf-8") as f:
            info = json.load(f)
    except FileNotFoundError:
        fail("키 파일을 찾을 수 없습니다.", f"경로: {args.key}")
    except json.JSONDecodeError as e:
        fail("키 파일이 올바른 JSON이 아닙니다.", str(e))

    if info.get("type") != "service_account":
        fail("서비스 계정 키가 아닙니다.",
             f"type = {info.get('type')!r} (기대값: 'service_account')",
             "OAuth 클라이언트 키를 내려받으신 것 같습니다.",
             "Cloud Console > IAM > 서비스 계정 > 키 탭에서 다시 발급하세요.")

    email = info.get("client_email", "(없음)")
    print(f"   OK  type=service_account")
    print(f"   OK  client_email = {email}")
    print(f"   OK  project_id   = {info.get('project_id')}")

    # 3) 인증
    print("\n2) 인증")
    try:
        creds = service_account.Credentials.from_service_account_info(info, scopes=[SCOPE])
        svc = build("androidpublisher", "v3", credentials=creds, cache_discovery=False)
        print("   OK  자격증명 생성 및 API 클라이언트 준비 완료")
    except Exception as e:
        fail("인증에 실패했습니다.", str(e),
             "키가 손상됐거나 서비스 계정이 삭제/비활성화됐을 수 있습니다.")

    # 4) 권한 확인 (임시 edit 생성 -> 삭제)
    print(f"\n3) 앱 접근 권한 확인  (package = {args.package})")
    edit_id = None
    try:
        edit = svc.edits().insert(body={}, packageName=args.package).execute()
        edit_id = edit["id"]
        print(f"   OK  임시 edit 생성됨 (id={edit_id})")
    except HttpError as e:
        body = e.content.decode("utf-8", "replace") if e.content else ""
        status = e.resp.status

        if "has not been used in project" in body or "it is disabled" in body:
            fail("Google Play Developer API가 활성화되지 않았습니다.",
                 "해결: 아래 주소에서 '사용(Enable)'을 누르세요.",
                 "https://console.developers.google.com/apis/api/androidpublisher.googleapis.com/",
                 f"(프로젝트가 {info.get('project_id')} 인지 확인)")

        if status == 401:
            fail("인증이 거부됐습니다(401).",
                 "키가 유효하지 않거나 서비스 계정이 비활성화됐습니다.",
                 "키를 새로 발급해 보세요.")

        if status == 403:
            fail("권한이 없습니다(403).",
                 "키는 정상인데 Play Console에서 이 서비스 계정에 권한이 없습니다.",
                 "해결:",
                 "  1. https://play.google.com/console/users-and-permissions 접속",
                 f"  2. '새 사용자 초대'로 {email} 초대",
                 "  3. 해당 앱에 릴리스(테스트 트랙 출시) 권한 부여",
                 "  이미 초대했다면 권한 반영까지 잠시 기다린 뒤 다시 실행해 보세요.")

        if status == 404:
            fail("앱을 찾을 수 없습니다(404).",
                 f"패키지명 '{args.package}' 로 조회했습니다.",
                 "확인할 점:",
                 "  - 패키지명이 정확한지",
                 "  - 이 앱이 해당 개발자 계정에 있는지",
                 "  - Play Console에 앱이 한 번이라도 등록(초안이라도)돼 있는지",
                 "  - 서비스 계정이 '이 앱'에 대한 권한을 받았는지")

        fail(f"예상치 못한 오류 (HTTP {status})", body[:500])
    except Exception as e:
        fail("알 수 없는 오류", repr(e))
    finally:
        if edit_id:
            try:
                svc.edits().delete(editId=edit_id, packageName=args.package).execute()
                print("   OK  임시 edit 삭제됨 (스토어에 영향 없음)")
            except Exception as e:
                print(f"   !   임시 edit 삭제 실패(무해, 7일 후 자동 만료): {e}")

    print("\n" + "=" * 56)
    print("모든 확인 통과. 업로드 자동화를 진행할 수 있습니다.")
    print("=" * 56)


if __name__ == "__main__":
    main()
