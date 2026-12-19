# 환경 점검과 Phase 진행표

## 환경과 격리

Windows의 `HW-DESKTOP`에서 작업했다. 상위 Git 저장소의 HEAD는 빈 초기 커밋이었다. GitHub 저장소를 하위 `aws-fastapi-lab`에 복제했고 작업 전 `main`의 HEAD는 `e136783`, 인덱스와 작업 트리는 깨끗했다.

기존 앱은 `/health`만 제공한다. 기존 systemd 파일은 Ubuntu 사용자와 절대 경로에 의존하고 기존 Nginx 설정은 8081에서 127.0.0.1:8000으로 전달한다. Windows에서 해당 포트 및 8086의 리스너가 조회되지 않았다. `vmrun -T ws list`에는 `Ubuntu-Exam-Practice` 한 대가 표시됐다. 프로젝트 Ubuntu의 활성 사이트, 포트, 실행 상태는 아래 명령으로 확인해야 한다. Compose의 고정 이름은 `awsfastapi`, 기본 포트는 Ubuntu 루프백의 8086이며 네트워크와 볼륨에는 `awsfastapi_` 접두사가 붙는다.

프로젝트 Ubuntu의 PuTTY 세션에서 실행하는 읽기 전용 명령이다. `nginx -T`는 수신 포트만 추려 출력한다.

```bash
hostname
id -un
pwd
cd /home/hyunwoo/aws-fastapi-lab && {
  git status --short --branch
  git log -3 --oneline
  git diff --stat
  git diff --cached --stat
}
sudo ss -lntup
docker version --format '{{.Server.Version}}'
docker compose version
docker compose ls -a
docker ps --format '{{.Names}} {{.Ports}}'
docker volume ls --filter label=com.docker.compose.project=awsfastapi
docker network ls --filter label=com.docker.compose.project=awsfastapi
systemctl is-active nginx aws-fastapi-lab
ls -l /etc/nginx/sites-enabled/
sudo nginx -T 2>&1 | grep -E '^[[:space:]]*listen[[:space:]]'
```

## 일정과 완료 조건

### Phase 1 검증 기록

2026-12-19 Windows에서 Compose v5.8.1의 `config --quiet`와 서비스 목록 조회를 통과했다. Docker Hub에서 Python·Nginx·MariaDB 이미지 태그를 확인했다. Python 3.12 가상환경에서 `pip check`, `compileall`을 통과했다.

Windows 루프백에서 임시 MariaDB 11.4.14와 Uvicorn을 실행했다. `DB_HOST=127.0.0.1`과 임의의 빈 포트를 환경변수로 주입해 `deploy/init.sql`을 적용했다. `POST /records`는 201, 같은 ID의 조회는 200, 없는 ID는 404였다. DB 종료 후 `/health`는 200, `/ready`는 503이었으며 앱 로그에 `OperationalError, code=2003`이 남았다. 같은 데이터 디렉터리로 DB를 다시 띄운 뒤 `/ready`와 기존 레코드 조회가 200이었다. Compose 이미지 빌드, Nginx 경유, 컨테이너 DB 초기화와 볼륨 동작은 프로젝트 Ubuntu에서 검증한다. 복구 시간은 미측정이다.

Ubuntu에서는 사용자가 `~/aws-fastapi-phase1`에 패치를 적용하고 Compose에서 Nginx 경유 저장·조회와 장애 복구를 확인했다. DB 중지 시 `/health`는 200, `/ready`는 503이었고 재시작 후 `/ready`와 기존 레코드 조회가 200이었다. 기존 저장소의 `deploy/nginx.conf` 수정은 별도 검증 사본으로 보존했다. 실행 전 Docker 조회에서 `awsfastapi` 리소스와 8086 리스너가 없었다.

### Phase 2 검증 기록

GitHub Actions의 Ubuntu 24.04 러너에서 Compose 빌드, Nginx 경유 정상 요청, DB 중지와 readiness 검사, 복구를 실행하도록 구성했다. 잡의 저장소 권한은 읽기 전용이다.

Windows의 Uvicorn과 임시 MariaDB 11.4.14에서 같은 HTTP 테스트로 정상·장애·복구를 확인했다. 정상 검사를 DB 중지 상태에서 실행하면 기대값 200과 실제 503의 차이를 보고하고 종료 코드 1을 반환했다. 장애 검사를 DB가 살아 있는 상태에서 실행해도 기대값 503과 실제 200의 차이로 종료 코드 1을 반환했다. 워크플로는 `actionlint 1.7.12`를 통과했다.

GitHub Actions의 [첫 실행](https://github.com/chlgusdn0203/aws-fastapi-lab/actions/runs/50459216864)은 main 커밋 `a3e33ce`에서 성공했다. integration 잡은 47초가 걸렸다. 정상 상태에서 readiness 200·저장 201·조회 200, DB 중지 상태에서 liveness 200·readiness 503, 복구 후 readiness 200·저장 201·조회 200을 로그에서 확인했다. Compose 정리 단계도 성공했다.

### Phase 3 검증 기록

Windows에서 Terraform 1.17.3과 AWS provider 6.75.0으로 `terraform init -backend=false`, `fmt -check -recursive`, `validate`, `test`를 실행했다. 모의 계획 3개가 통과했다. 별도 임시 사본에서 22번 인바운드를 추가했을 때 보안 그룹 단언이 실패하는 것을 확인했다. Provider 잠금 파일에 Windows 및 Linux x86_64 해시를 확보했다.

AWS 배포 전 [ADR 002](adr-002-aws-baseline.md), [실행 및 정리 절차](aws-infrastructure.md), [서울 리전 단가와 구성별 예상 비용](finops-comparison.md)을 문서화했다. AWS 계정 대상 실제 계획, 상태 버킷 연결, apply, SSM 접속 및 제거는 후속 검증이다.

### 주차 계획

주 12시간 이상을 기준으로 2027년 1월 중순 지원을 목표로 한다. MVP에는 1~4단계와 5단계의 복원 1회, 6단계의 장애 2개, README까지 포함한다. MVP 후에는 7단계 실측을 우선한다.

| 주차 | 목표 |
| --- | --- |
| 12/19~12/25 | 프로젝트 VM 확인, Phase 0~2 종료 |
| 12/26~1/1 | Phase 3 검증, Phase 4 파이프라인 구현 |
| 1/2~1/8 | 배포 실패·롤백, 백업 복원 1회, 장애 2개로 MVP 검증 |
| 1/9~1/15 | 승인된 A/B/C 실측 우선, README·아키텍처·면접 요약 정리 |

AWS 승인 대기, 3회 반복 측정, 청구 반영 지연은 일정에 영향을 준다. 지원 시점까지 청구 대조나 운영·장애 전체 실습이 남으면 진행표에 상태를 표시하고 이어서 검증한다.

| Phase | 상태 | 예상 작업 시간 | 완료 기준 |
| --- | --- | --- | --- |
| 0 환경 분리 | 구현 완료 | 1~2시간 | Git·기존 파일 확인, Ubuntu 식별·포트·서비스 확인 후 격리 확정 |
| 1 로컬 Compose | 검증 완료 | 3~5시간 | README로 새 환경 구동, DB 저장·조회, 중지 시 503·복구 시 200, 비밀값 제외와 DB 호스트 설정 확인 |
| 2 테스트·CI | 검증 완료 | 4~6시간 | readiness·저장 테스트와 로컬 실패 감지 검증, GitHub Actions 첫 실행 통과 |
| 3 Terraform | 구현 완료 | 6~10시간 | 로컬 fmt·validate·모의 테스트 완료. AWS plan/승인/apply/SSM 접속/destroy 대기 |
| 4 CI/CD | 계획 | 6~10시간 | SHA 이미지 배포 및 readiness, 실패 감지, 롤백 실증 |
| 5 운영 | 계획 | 5~8시간 | 알림 수신, 백업 복원 및 데이터 일치, Budgets 설정 확인 |
| 6 장애 대응 | 계획 | 4~7시간 | 최소 4개 사례의 로그·원인·복구 확인과 실측 복구 시간 |
| 7 FinOps | 계획 | 10~18시간 | 승인 후 A/B/C 각각 3회 이상, 중앙값·비용·전환 기준·한계, destroy 및 청구 대조 |
| 8 마무리 | 계획 | 4~6시간 | README·그림·ADR·면접 요약, 구현 일치와 비밀·잔여 자원 확인 |
