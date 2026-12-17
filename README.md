# FastAPI 배포 및 장애 복구 실습

## 환경과 구성
- VMware Ubuntu 24.04
- FastAPI / Uvicorn / Nginx / systemd
- 앱 파일: ~/aws-fastapi-lab/main.py
- 요청 흐름: Nginx 8081 → FastAPI 8000 → /health
- 기존 수업용 Nginx 80번 설정 유지

## 정상 동작 확인
- FastAPI 직접 요청: 200 OK, {"status":"ok"}
- Nginx 경유 요청: 200 OK, {"status":"ok"}
- systemd 서비스 등록 및 부팅 시 자동 실행 설정
- 재부팅 후 서비스 active와 /health 200 확인

## 장애 실습 1: 앱 서비스 중지
- 재현: aws-fastapi-lab 서비스 중지
- 증상: Nginx 경유 요청에서 502 Bad Gateway
- 근거: Nginx 오류 로그에 Connection refused와 upstream 8000 기록
- 추가 확인: ss로 8000번 LISTEN이 없는 것을 확인
- 복구: 앱 서비스 시작
- 검증: 서비스 active, Nginx 경유 /health 200

## 장애 실습 2: Nginx 전달 포트 오류
- 재현: proxy_pass의 포트를 8000에서 8001로 변경 후 reload
- 증상: 앱은 실행 중이지만 Nginx 경유 요청에서 502
- 근거: 앱은 8000번 LISTEN, Nginx 오류 로그의 upstream은 8001
- 복구: proxy_pass를 8000으로 수정하고 문법 검사 후 reload
- 검증: Nginx 경유 /health 200

## 배운 점
- nginx -t 통과가 실제 앱 연결 성공을 보장하지 않는다.
- listen은 Nginx 수신 포트, proxy_pass는 앱 전달 주소다.
- 로그의 시각과 현재 서비스 상태를 구분해야 한다.
- 오류 로그, 실제 포트, 설정을 비교해 원인을 찾는다.

※ 장애는 학습을 위해 직접 재현했으며 AWS 배포는 아직 진행하지 않았다.
