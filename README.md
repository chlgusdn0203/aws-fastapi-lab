# FastAPI AWS 배포·운영 실습

## 1. 프로젝트 개요

작은 FastAPI 서비스를 기준으로 로컬 배포, AWS 배포 자동화, 장애 대응, 비용·성능 비교를 실습한다. 실습 데이터만 사용한다. 프로젝트 담당자가 인프라 설계, 배포, 운영 검증과 기록을 맡는다. 현재는 로컬 구성 구현 단계다.

## 2. 기술 스택과 선택 이유

- FastAPI와 Uvicorn으로 기존 앱을 확장한다. 애플리케이션 상태와 DB 의존성 상태를 분리한다.
- Docker Compose로 앱·프록시·DB의 실행 설정을 저장소에 선언한다.
- Nginx에만 호스트 포트를 연결해 요청 경로를 한 곳으로 모은다. 앱 컨테이너를 교체할 때 Docker DNS로 새 주소를 조회한다.
- MariaDB는 기존 실습 경험과 RDS 이전 경로를 고려해 선택했다. [DB 선택 기록](docs/adr-001-database.md)

## 3. 아키텍처

아래는 저장소에 구현된 로컬 구성이다. 실행 검증 현황은 [진행표](docs/progress.md)를 참고한다.

```mermaid
flowchart LR
    Client["Ubuntu 로컬 클라이언트"] -->|"127.0.0.1:8086 기본값"| Proxy
    subgraph Compose["Compose awsfastapi"]
      Proxy["Nginx :80"] -->|"frontend"| App["FastAPI :8000"]
      App -->|"backend 내부 네트워크"| DB["MariaDB :3306"]
      DB --> Volume["awsfastapi_mariadb_data"]
      Proxy --> Logs["Docker 로그"]
      App --> Logs
      DB --> Logs
    end
```

## 4. 구현 내용

| 요청 | 성공 | 기능 |
| --- | --- | --- |
| GET /health | 200 | 앱이 HTTP 요청에 응답하는지 확인하는 liveness |
| GET /ready | 200 | DB 접속과 실제 테이블 조회를 확인하는 readiness. 실패 시 503 |
| GET /version | 200 | 이미지 빌드 시 전달한 버전 |
| POST /records | 201 | `{"value":"sample"}` 저장 및 ID 반환 |
| GET /records/{id} | 200 | ID로 조회. 없는 ID는 404 |

## 5. 운영 요소

Nginx 접근·오류 로그, Uvicorn 요청 로그, MariaDB 로그는 `docker compose logs`에서 확인한다. 각 컨테이너의 로그는 파일당 10MB, 최대 3개로 회전한다. 알림과 백업 복원은 진행표에 계획으로 표시했다.

## 6. 비용·성능 비교 요약

AWS 비용과 성능은 미측정이다. 같은 리전·이미지·부하 조건으로 단일 EC2와 컨테이너 DB, 단일 EC2와 RDS, ALB와 EC2 2대 및 RDS를 비교할 예정이다.

[서울 리전 온디맨드 견적과 실측 기록](docs/finops-comparison.md)을 관리한다.

## 7. 트러블슈팅

- `/health`가 200이고 `/ready`가 503이면 `docker compose logs --tail=50 app db`로 DB 연결, 인증, 테이블 초기화를 확인한다.
- Nginx가 502를 반환하면 `docker compose ps -a`와 `docker compose logs --tail=50 nginx app`에서 앱 프로세스와 upstream 연결을 확인한다.
- 이전 systemd 환경의 사례는 [기존 실습 기록](docs/legacy-systemd.md)에 있다.

## 8. 개선 포인트

AWS 적용 전 공개 범위, 관리 접속, 운영용 DB 계정 권한, 시크릿 전달을 검증한다. 배포 실패 감지와 이미지 롤백은 CI/CD에서 검증한다. 연결마다 DB 세션을 새로 열기 때문에 고부하에서 연결 비용이 측정값에 포함된다.

## 9. 재현 방법

Docker Engine과 Compose v2가 설치된 프로젝트 Ubuntu에서 실행한다. [환경 점검과 Phase 진행표](docs/progress.md)의 읽기 전용 명령으로 호스트와 기존 서비스, 8086 점유 여부를 확인한다. 이미 `awsfastapi` 프로젝트가 보인다면 소유 폴더를 확인한 뒤 진행한다. 다음 명령은 Compose 프로젝트 이름을 고정한다.

```bash
# 처음 실행할 때만 예제에서 로컬용 비밀번호 두 개를 생성한다.
if [ ! -e .env ]; then
  app_password=$(openssl rand -hex 24) &&
  root_password=$(openssl rand -hex 24) &&
  (umask 077; sed -e "s/^DB_PASSWORD=$/DB_PASSWORD=$app_password/" \
    -e "s/^DB_ROOT_PASSWORD=$/DB_ROOT_PASSWORD=$root_password/" .env.example > .env)
  unset app_password root_password
fi

git check-ignore .env
docker compose -p awsfastapi config --quiet
docker compose -p awsfastapi up --build --wait
docker compose -p awsfastapi ps
```

8086이 점유 중이면 비어 있는 포트를 확인한 뒤 `.env`의 `APP_HOST_PORT`와 아래 URL을 바꾼다. 세 환경 변수 이름 `DB_HOST`, `DB_PORT`, `DB_NAME`은 DB 위치와 이름을 지정한다. Compose는 로컬용 DB 컨테이너를 함께 가동한다. RDS에서는 같은 앱 이미지에 RDS 주소와 앱 계정 정보를 주입하고, 관리자 세션에서 스키마를 준비한 뒤 `DB_SSL_CA`로 읽기 가능한 AWS CA 번들을 지정한다. 운영 시크릿은 런타임에 전달하며 구체적인 저장·전달 방식은 AWS 단계에서 검증한다. 로컬 볼륨 초기화 SQL과 DB 계정 생성은 빈 데이터 디렉터리에서 한 번 실행된다. 기존 DB 암호를 변경할 때는 DB 계정과 앱 설정을 함께 갱신한다.

```bash
base=http://127.0.0.1:8086
curl -fsS "$base/health"
curl -fsS "$base/ready"
curl -fsS "$base/version"
curl -fsS -H 'Content-Type: application/json' -d '{"value":"local-smoke"}' "$base/records"
# POST 응답의 id로 1을 바꾼다.
curl -fsS "$base/records/1"
```

저장 요청은 201과 ID를 반환하며 조회 결과의 값이 `local-smoke`여야 한다. DB를 멈추면 앱은 계속 응답하고 readiness만 실패해야 한다.

```bash
docker compose -p awsfastapi stop db
curl -sS -w '\nHTTP %{http_code}\n' "$base/health"  # 200
curl -sS -w '\nHTTP %{http_code}\n' "$base/ready"   # 503
docker compose -p awsfastapi logs --tail=30 app db
docker compose -p awsfastapi up -d --wait db app
curl -fsS "$base/ready"                            # 200 복구
# 위에서 저장한 ID를 다시 조회해 데이터가 유지되는지 확인한다.
curl -fsS "$base/records/1"
docker compose -p awsfastapi down                   # 데이터 볼륨 보존
```

### 자동 검사

Compose 실행 중에 `python3 tests/http_smoke.py healthy`를 실행하면 readiness와 저장·조회 결과를 검사한다. 이 검사는 실습 DB에 레코드 한 건을 쓴다. 실습 DB를 멈춘 상태에서는 `python3 tests/http_smoke.py db-down`으로 liveness 200과 readiness 503을 검사한다. 기본 주소가 다르면 `--base-url http://127.0.0.1:포트`를 지정한다.

GitHub Actions의 `Compose CI`는 PR과 `main` 푸시에서 새 Compose 환경을 빌드하고 정상·DB 장애·복구를 검사한다. 기대한 응답과 다르면 작업이 실패하고 Compose 로그를 남긴다.

### Terraform 기본 인프라

`infra/`에 서울 리전의 단일 EC2 기반 구성이 있다. [AWS 인프라 실행 절차](docs/aws-infrastructure.md)에는 네트워크와 SSM 관리 경로, 원격 상태, 로컬 검증 및 승인 후 적용·제거 절차가 있다.
